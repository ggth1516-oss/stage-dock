@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Combine
import Foundation
import MacSystemKit

private struct CGRawWindowEntry: Sendable {
    let windowID: CGWindowID
    let pid: pid_t
    let title: String
    let frame: CGRect
}

private struct AXWindowState: Sendable {
    let title: String
    let isMinimized: Bool
    let isFullScreen: Bool
    let frame: CGRect?
}

/// Two-tier (`AXObserver` + off-main-actor `CGWindowList` & `AXUIElement`) window and running-app tracker.
/// Includes `2.0s` Accessibility trust-polling recovery when granted after launch.
@MainActor
public final class WindowTracker: ObservableObject {
    @Published public private(set) var runningApps: [TrackedApp] = []
    @Published public private(set) var windows: [TrackedWindow] = []
    @Published public private(set) var focusedBundleId: String?
    @Published public private(set) var fullScreenDisplayUUIDs: Set<String> = []
    @Published public private(set) var visibleAppKitWindowFramesByDisplayUUID: [String: [CGRect]] = [:]

    private var lastKnownDisplayByWindowID: [CGWindowID: String] = [:]

    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private var pollTask: Task<Void, Never>?
    private var trustPollTimer: Timer?
    private var isStarted = false

    public init() {}

    deinit {
        pollTask?.cancel()
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

        WindowIDResolver.applyMessagingTimeout(1.0, to: AXUIElementCreateSystemWide())

        let center = NSWorkspace.shared.notificationCenter
        let names: [NSNotification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification
        ]
        for name in names {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.syncObservers()
                    await self?.refreshNow()
                }
            }
            workspaceTokens.append(token)
        }

        syncObservers()
        ensureTrustRecoveryTimerIfNeeded()

        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshNow()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    public func stop() {
        guard isStarted else { return }
        isStarted = false
        pollTask?.cancel()
        pollTask = nil
        trustPollTimer?.invalidate()
        trustPollTimer = nil

        let center = NSWorkspace.shared.notificationCenter
        for token in workspaceTokens {
            center.removeObserver(token)
        }
        workspaceTokens.removeAll()

        for observer in observers.values {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observers.removeAll()
    }

    public func refreshNow() async {
        let regularApps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier
        }
        let activePID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let newFocused = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if focusedBundleId != newFocused {
            focusedBundleId = newFocused
        }

        let displayBounds = NSScreen.screens.map { screen -> (String, CGRect) in
            let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let uuid = DisplayGeometry.persistentDisplayUUID(for: screenID)
            let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
            let axBounds = DisplayGeometry.axRect(fromAppKit: screen.frame, primaryScreenHeight: primaryHeight)
            return (uuid, axBounds)
        }

        let targetPIDs = regularApps.map(\.processIdentifier)
        let axTrusted = PermissionChecker.isAccessibilityTrusted(prompt: false)

        // Off-main-actor CGWindowList + external-PID AX window snapshot
        let (cgEntries, axByPID): ([CGRawWindowEntry], [pid_t: [CGWindowID: AXWindowState]]) = await Task.detached(priority: .utility) {
            let cg = Self.snapshotCGWindows()
            let ax = axTrusted ? Self.collectAXWindowStatesOffMain(forPIDs: targetPIDs) : [:]
            return (cg, ax)
        }.value

        var groupedByPID: [pid_t: [TrackedWindow]] = [:]
        var allTrackedWindows: [TrackedWindow] = []
        var fullScreenDisplays: Set<String> = []
        var visibleFramesByDisplay: [String: [CGRect]] = [:]
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0

        let appsByPID = Dictionary(uniqueKeysWithValues: regularApps.map { ($0.processIdentifier, $0) })

        for entry in cgEntries {
            guard let app = appsByPID[entry.pid],
                  let bundleId = app.bundleIdentifier
            else {
                continue
            }
            let displayUUID = Self.displayUUID(for: entry.frame, displayBounds: displayBounds)
            if !displayUUID.isEmpty {
                lastKnownDisplayByWindowID[entry.windowID] = displayUUID
            }
            let axState = axByPID[entry.pid]?[entry.windowID]
            let isMinimized = axState?.isMinimized ?? false
            let isFullScreen = axState?.isFullScreen ?? Self.isLikelyFullScreen(frame: entry.frame, displayBounds: displayBounds)
            if isFullScreen, !displayUUID.isEmpty {
                fullScreenDisplays.insert(displayUUID)
            }
            if !isMinimized && !isFullScreen && !app.isHidden && !displayUUID.isEmpty {
                let appKitFrame = DisplayGeometry.appKitRect(fromAX: entry.frame, primaryScreenHeight: primaryHeight)
                visibleFramesByDisplay[displayUUID, default: []].append(appKitFrame)
            }

            let tracked = TrackedWindow(
                id: entry.windowID,
                pid: entry.pid,
                bundleIdentifier: bundleId,
                title: axState?.title ?? entry.title,
                frame: entry.frame,
                displayUUID: displayUUID,
                isMinimized: isMinimized,
                isFullScreen: isFullScreen
            )
            groupedByPID[entry.pid, default: []].append(tracked)
            allTrackedWindows.append(tracked)
        }

        // Include minimized AX windows that CGWindowList on-screen-only omits, keeping their actual displayUUID
        for (pid, states) in axByPID {
            guard let app = appsByPID[pid], let bundleId = app.bundleIdentifier else { continue }
            let existingIDs = Set((groupedByPID[pid] ?? []).map(\.id))
            for (winID, state) in states where state.isMinimized && !existingIDs.contains(winID) {
                let resolvedDisplayUUID: String = {
                    if let cached = lastKnownDisplayByWindowID[winID], !cached.isEmpty {
                        return cached
                    }
                    if let frame = state.frame, frame.width > 10 {
                        let resolved = Self.displayUUID(for: frame, displayBounds: displayBounds)
                        if !resolved.isEmpty { return resolved }
                    }
                    return displayBounds.first?.0 ?? ""
                }()
                let tracked = TrackedWindow(
                    id: winID,
                    pid: pid,
                    bundleIdentifier: bundleId,
                    title: state.title,
                    frame: state.frame ?? .zero,
                    displayUUID: resolvedDisplayUUID,
                    isMinimized: true,
                    isFullScreen: false
                )
                groupedByPID[pid, default: []].append(tracked)
                allTrackedWindows.append(tracked)
            }
        }

        let activeWindowIDs = Set(allTrackedWindows.map(\.id))
        lastKnownDisplayByWindowID = lastKnownDisplayByWindowID.filter { activeWindowIDs.contains($0.key) }

        let newRunningApps: [TrackedApp] = regularApps.compactMap { app in
            guard let bundleId = app.bundleIdentifier else { return nil }
            return TrackedApp(
                id: bundleId,
                pid: app.processIdentifier,
                name: app.localizedName ?? bundleId,
                bundleURL: app.bundleURL,
                isActive: app.processIdentifier == activePID,
                isHidden: app.isHidden,
                windows: groupedByPID[app.processIdentifier] ?? []
            )
        }

        if self.windows != allTrackedWindows {
            self.windows = allTrackedWindows
        }
        if self.fullScreenDisplayUUIDs != fullScreenDisplays {
            self.fullScreenDisplayUUIDs = fullScreenDisplays
        }
        if self.visibleAppKitWindowFramesByDisplayUUID != visibleFramesByDisplay {
            self.visibleAppKitWindowFramesByDisplayUUID = visibleFramesByDisplay
        }
        if self.runningApps != newRunningApps {
            self.runningApps = newRunningApps
        }
    }

    // MARK: - Private Off-Main Helpers

    private nonisolated static func snapshotCGWindows() -> [CGRawWindowEntry] {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }

        var entries: [CGRawWindowEntry] = []
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int,
                  layer == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let windowID = info[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDict = info[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: boundsDict as CFDictionary),
                  frame.width >= 40,
                  frame.height >= 40
            else {
                continue
            }
            let title = info[kCGWindowName as String] as? String ?? ""
            entries.append(CGRawWindowEntry(windowID: windowID, pid: pid, title: title, frame: frame))
        }
        return entries
    }

    private nonisolated static func collectAXWindowStatesOffMain(forPIDs pids: [pid_t]) -> [pid_t: [CGWindowID: AXWindowState]] {
        let selfPID = ProcessInfo.processInfo.processIdentifier
        var result: [pid_t: [CGWindowID: AXWindowState]] = [:]
        for pid in pids where pid != selfPID {
            let appElement = AXUIElementCreateApplication(pid)
            WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)

            var windowsRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
                  let axWindows = windowsRef as? [AXUIElement]
            else {
                continue
            }

            var perApp: [CGWindowID: AXWindowState] = [:]
            for win in axWindows {
                WindowIDResolver.applyMessagingTimeout(0.5, to: win)
                // Validate role before calling _AXUIElementGetWindow
                guard copyString(win, attribute: kAXRoleAttribute as CFString) == (kAXWindowRole as String),
                      let winID = WindowIDResolver.windowID(for: win)
                else { continue }
                let title = copyString(win, attribute: kAXTitleAttribute as CFString) ?? ""
                let minimized = copyBool(win, attribute: kAXMinimizedAttribute as CFString)
                let fullScreen = copyBool(win, attribute: "AXFullScreen" as CFString)
                let frame = minimized ? copyAXFrame(win) : nil
                perApp[winID] = AXWindowState(title: title, isMinimized: minimized, isFullScreen: fullScreen, frame: frame)
            }
            result[pid] = perApp
        }
        return result
    }

    private nonisolated static func copyString(_ element: AXUIElement, attribute: CFString) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else { return nil }
        return ref as? String
    }

    private nonisolated static func copyBool(_ element: AXUIElement, attribute: CFString) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else { return false }
        return (ref as? NSNumber)?.boolValue ?? false
    }

    private nonisolated static func copyAXFrame(_ element: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posRef, let sizeRef,
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID()
        else { return nil }
        var pos = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(posRef, to: AXValue.self), .cgPoint, &pos),
              AXValueGetValue(unsafeDowncast(sizeRef, to: AXValue.self), .cgSize, &size)
        else { return nil }
        return CGRect(origin: pos, size: size)
    }

    private static func displayUUID(for frame: CGRect, displayBounds: [(String, CGRect)]) -> String {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        if let match = displayBounds.first(where: { $0.1.contains(center) }) {
            return match.0
        }
        var bestUUID = displayBounds.first?.0 ?? ""
        var bestArea: CGFloat = 0
        for (uuid, bounds) in displayBounds {
            let intersection = bounds.intersection(frame)
            if !intersection.isNull {
                let area = intersection.width * intersection.height
                if area > bestArea {
                    bestArea = area
                    bestUUID = uuid
                }
            }
        }
        return bestUUID
    }

    private static func isLikelyFullScreen(frame: CGRect, displayBounds: [(String, CGRect)]) -> Bool {
        displayBounds.contains { _, bounds in
            abs(frame.width - bounds.width) <= 2 && abs(frame.height - bounds.height) <= 2
        }
    }

    // MARK: - AXObserver & 2.0s Trust Recovery

    private func ensureTrustRecoveryTimerIfNeeded() {
        guard !PermissionChecker.isAccessibilityTrusted(prompt: false), trustPollTimer == nil else {
            return
        }
        let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isStarted else { return }
                if PermissionChecker.isAccessibilityTrusted(prompt: false) {
                    self.trustPollTimer?.invalidate()
                    self.trustPollTimer = nil
                    self.syncObservers()
                    await self.refreshNow()
                }
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        trustPollTimer = timer
    }

    private func syncObservers() {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }

        let activePIDs = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
                .map(\.processIdentifier)
        )

        for pid in observers.keys where !activePIDs.contains(pid) {
            if let observer = observers.removeValue(forKey: pid) {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            }
        }

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for pid in activePIDs where observers[pid] == nil {
            var created: AXObserver?
            guard AXObserverCreate(pid, axObserverCallback, &created) == .success, let observer = created else {
                continue
            }
            let appElement = AXUIElementCreateApplication(pid)
            WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
            AXObserverAddNotification(observer, appElement, kAXWindowCreatedNotification as CFString, refcon)
            AXObserverAddNotification(observer, appElement, kAXFocusedWindowChangedNotification as CFString, refcon)
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            observers[pid] = observer
        }
    }

    fileprivate func handleAXEvent() {
        Task { @MainActor [weak self] in
            await self?.refreshNow()
        }
    }
}

private func axObserverCallback(
    _ observer: AXObserver,
    _ element: AXUIElement,
    _ notification: CFString,
    _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    let tracker = Unmanaged<WindowTracker>.fromOpaque(refcon).takeUnretainedValue()
    MainActor.assumeIsolated {
        tracker.handleAXEvent()
    }
}
