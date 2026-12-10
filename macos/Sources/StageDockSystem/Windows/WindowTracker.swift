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

/// Two-tier (`AXObserver` + off-main-actor `CGWindowList`) window and running-app tracker.
@MainActor
public final class WindowTracker: ObservableObject {
    @Published public private(set) var runningApps: [TrackedApp] = []
    @Published public private(set) var windows: [TrackedWindow] = []
    @Published public private(set) var focusedBundleId: String?
    @Published public private(set) var fullScreenDisplayUUIDs: Set<String> = []

    private var observers: [pid_t: AXObserver] = [:]
    private var workspaceTokens: [NSObjectProtocol] = []
    private var pollTask: Task<Void, Never>?
    private var isStarted = false

    public init() {}

    deinit {
        pollTask?.cancel()
    }

    public func start() {
        guard !isStarted else { return }
        isStarted = true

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

        // Off-main-actor CGWindowList snapshot
        let cgEntries: [CGRawWindowEntry] = await Task.detached(priority: .utility) {
            Self.snapshotCGWindows()
        }.value

        let axByPID = collectAXWindowStates(for: regularApps)

        var groupedByPID: [pid_t: [TrackedWindow]] = [:]
        var allTrackedWindows: [TrackedWindow] = []
        var fullScreenDisplays: Set<String> = []

        let appsByPID = Dictionary(uniqueKeysWithValues: regularApps.map { ($0.processIdentifier, $0) })

        for entry in cgEntries {
            guard let app = appsByPID[entry.pid],
                  let bundleId = app.bundleIdentifier
            else {
                continue
            }
            let displayUUID = Self.displayUUID(for: entry.frame, displayBounds: displayBounds)
            let axState = axByPID[entry.pid]?[entry.windowID]
            let isFullScreen = axState?.isFullScreen ?? Self.isLikelyFullScreen(frame: entry.frame, displayBounds: displayBounds)
            if isFullScreen, !displayUUID.isEmpty {
                fullScreenDisplays.insert(displayUUID)
            }

            let tracked = TrackedWindow(
                id: entry.windowID,
                pid: entry.pid,
                bundleIdentifier: bundleId,
                title: axState?.title ?? entry.title,
                frame: entry.frame,
                displayUUID: displayUUID,
                isMinimized: axState?.isMinimized ?? false,
                isFullScreen: isFullScreen
            )
            groupedByPID[entry.pid, default: []].append(tracked)
            allTrackedWindows.append(tracked)
        }

        // Include minimized AX windows that CGWindowList on-screen-only omits
        for (pid, states) in axByPID {
            guard let app = appsByPID[pid], let bundleId = app.bundleIdentifier else { continue }
            let existingIDs = Set((groupedByPID[pid] ?? []).map(\.id))
            for (winID, state) in states where state.isMinimized && !existingIDs.contains(winID) {
                let displayUUID = displayBounds.first?.0 ?? ""
                let tracked = TrackedWindow(
                    id: winID,
                    pid: pid,
                    bundleIdentifier: bundleId,
                    title: state.title,
                    frame: .zero,
                    displayUUID: displayUUID,
                    isMinimized: true,
                    isFullScreen: false
                )
                groupedByPID[pid, default: []].append(tracked)
                allTrackedWindows.append(tracked)
            }
        }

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
        if self.runningApps != newRunningApps {
            self.runningApps = newRunningApps
        }
    }

    // MARK: - Private Helpers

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

    private struct AXWindowState {
        let title: String
        let isMinimized: Bool
        let isFullScreen: Bool
    }

    private func collectAXWindowStates(for apps: [NSRunningApplication]) -> [pid_t: [CGWindowID: AXWindowState]] {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else {
            return [:]
        }

        var result: [pid_t: [CGWindowID: AXWindowState]] = [:]
        for app in apps {
            let pid = app.processIdentifier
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
                guard let winID = WindowIDResolver.windowID(for: win) else { continue }
                let title = Self.copyString(win, attribute: kAXTitleAttribute as CFString) ?? ""
                let minimized = Self.copyBool(win, attribute: kAXMinimizedAttribute as CFString)
                let fullScreen = Self.copyBool(win, attribute: "AXFullScreen" as CFString)
                perApp[winID] = AXWindowState(title: title, isMinimized: minimized, isFullScreen: fullScreen)
            }
            result[pid] = perApp
        }
        return result
    }

    private static func copyString(_ element: AXUIElement, attribute: CFString) -> String? {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else { return nil }
        return ref as? String
    }

    private static func copyBool(_ element: AXUIElement, attribute: CFString) -> Bool {
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &ref) == .success else { return false }
        return (ref as? NSNumber)?.boolValue ?? false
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

    // MARK: - AXObserver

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
