@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Combine
import Foundation
import MacSystemKit
import StageDockCore

public struct LockedWindowEntry: Sendable, Equatable, Identifiable {
    public var id: CGWindowID { windowID }
    public let windowID: CGWindowID
    public let pid: pid_t
    public let mode: WindowLockMode
    public let lockedAXFrame: CGRect?

    public init(windowID: CGWindowID, pid: pid_t, mode: WindowLockMode, lockedAXFrame: CGRect?) {
        self.windowID = windowID
        self.pid = pid
        self.mode = mode
        self.lockedAXFrame = lockedAXFrame
    }
}

/// Manages 3-mode window locking (`lockPosition`, `softPin`, `livePiP`).
/// Runs AX enforcement off `@MainActor` so unresponsive apps never stall the UI.
@MainActor
public final class WindowLockManager: ObservableObject {
    @Published public private(set) var lockedWindows: [CGWindowID: LockedWindowEntry] = [:]

    private var timer: Timer?
    private var observersByPID: [pid_t: AXObserver] = [:]
    private var terminationObserver: NSObjectProtocol?
    private let pipController = LivePiPController()

    public init() {}

    public func lockMode(for windowID: CGWindowID) -> WindowLockMode? {
        lockedWindows[windowID]?.mode
    }

    public func toggleLock(_ mode: WindowLockMode, window: TrackedWindow) {
        if lockedWindows[window.id]?.mode == mode {
            unlock(windowID: window.id)
            return
        }

        switch mode {
        case .lockPosition:
            pipController.close(windowID: window.id)
            if window.frame.width >= 20, window.frame.height >= 20 {
                lockedWindows[window.id] = LockedWindowEntry(
                    windowID: window.id,
                    pid: window.pid,
                    mode: .lockPosition,
                    lockedAXFrame: window.frame
                )
                syncObserversAndTimer()
            } else {
                let winID = window.id
                let pid = window.pid
                Task.detached(priority: .userInitiated) { [weak self] in
                    guard let axWin = Self.findAXWindow(windowID: winID, pid: pid),
                          let frame = Self.copyAXFrame(axWin),
                          frame.width >= 20, frame.height >= 20
                    else { return }
                    await MainActor.run { [weak self] in
                        self?.lockedWindows[winID] = LockedWindowEntry(
                            windowID: winID,
                            pid: pid,
                            mode: .lockPosition,
                            lockedAXFrame: frame
                        )
                        self?.syncObserversAndTimer()
                    }
                }
            }

        case .softPin:
            pipController.close(windowID: window.id)
            lockedWindows[window.id] = LockedWindowEntry(
                windowID: window.id,
                pid: window.pid,
                mode: .softPin,
                lockedAXFrame: nil
            )
            raiseWindow(windowID: window.id, pid: window.pid)
            syncObserversAndTimer()

        case .livePiP:
            lockedWindows[window.id] = LockedWindowEntry(
                windowID: window.id,
                pid: window.pid,
                mode: .livePiP,
                lockedAXFrame: nil
            )
            syncObserversAndTimer()
            pipController.open(windowID: window.id, title: window.title) { [weak self] closedID in
                Task { @MainActor in
                    self?.lockedWindows.removeValue(forKey: closedID)
                    self?.syncObserversAndTimer()
                }
            }
        }
    }

    public func unlock(windowID: CGWindowID) {
        let existing = lockedWindows.removeValue(forKey: windowID)
        if existing?.mode == .livePiP {
            pipController.close(windowID: windowID)
        }
        syncObserversAndTimer()
    }

    public func stopAll() {
        timer?.invalidate()
        timer = nil
        if let terminationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver)
            self.terminationObserver = nil
        }
        removeAllObservers()
        pipController.closeAll()
        lockedWindows.removeAll()
    }

    private func syncObserversAndTimer() {
        if !lockedWindows.isEmpty && terminationObserver == nil {
            terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                let deadPID = app.processIdentifier
                Task { @MainActor [weak self] in
                    self?.cleanupTerminatedPID(deadPID)
                }
            }
        } else if lockedWindows.isEmpty, let terminationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver)
            self.terminationObserver = nil
        }
        let lockPositionPIDs = Set(
            lockedWindows.values
                .filter { $0.mode == .lockPosition }
                .map(\.pid)
        )

        for pid in observersByPID.keys where !lockPositionPIDs.contains(pid) {
            if let observer = observersByPID.removeValue(forKey: pid) {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            }
        }

        var missingObserverForLockPosition = false
        if PermissionChecker.isAccessibilityTrusted(prompt: false) {
            let refcon = Unmanaged.passUnretained(self).toOpaque()
            for pid in lockPositionPIDs where observersByPID[pid] == nil {
                var created: AXObserver?
                guard AXObserverCreate(pid, windowLockObserverCallback, &created) == .success,
                      let observer = created
                else {
                    missingObserverForLockPosition = true
                    continue
                }
                let appElement = AXUIElementCreateApplication(pid)
                WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
                AXObserverAddNotification(observer, appElement, kAXMovedNotification as CFString, refcon)
                AXObserverAddNotification(observer, appElement, kAXResizedNotification as CFString, refcon)
                CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
                observersByPID[pid] = observer
            }
        } else if !lockPositionPIDs.isEmpty {
            missingObserverForLockPosition = true
        }

        let needsSoftPinTimer = lockedWindows.values.contains { $0.mode == .softPin } || missingObserverForLockPosition
        if needsSoftPinTimer && timer == nil {
            let scheduled = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.enforceLocks()
                }
            }
            scheduled.tolerance = 0.2
            timer = scheduled
        } else if !needsSoftPinTimer && timer != nil {
            timer?.invalidate()
            timer = nil
        }
    }

    private func cleanupTerminatedPID(_ pid: pid_t) {
        let doomedIDs = lockedWindows.values.filter { $0.pid == pid }.map(\.windowID)
        guard !doomedIDs.isEmpty else { return }
        for id in doomedIDs {
            if lockedWindows.removeValue(forKey: id)?.mode == .livePiP {
                pipController.close(windowID: id)
            }
        }
        syncObserversAndTimer()
    }

    private func removeDeadWindows(_ deadIDs: [CGWindowID]) {
        guard !deadIDs.isEmpty else { return }
        for id in deadIDs {
            lockedWindows.removeValue(forKey: id)
        }
        syncObserversAndTimer()
    }

    private func removeAllObservers() {
        for observer in observersByPID.values {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observersByPID.removeAll()
    }

    fileprivate func enforcePositionLocks(for pid: pid_t? = nil) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        let entries = lockedWindows.values.filter { entry in
            entry.mode == .lockPosition && (pid == nil || entry.pid == pid)
        }
        guard !entries.isEmpty else { return }
        Task.detached(priority: .utility) { [weak self] in
            let deadIDs = Self.applyPositionLocksOffMain(entries)
            if !deadIDs.isEmpty {
                await MainActor.run { [weak self] in
                    self?.removeDeadWindows(deadIDs)
                }
            }
        }
    }

    private func enforceLocks() {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        let entries = Array(lockedWindows.values)
        guard !entries.isEmpty else { return }
        Task.detached(priority: .utility) { [weak self] in
            var deadIDs: [CGWindowID] = []
            for entry in entries {
                switch entry.mode {
                case .lockPosition:
                    deadIDs.append(contentsOf: Self.applyPositionLocksOffMain([entry]))
                case .softPin:
                    if let axWin = Self.findAXWindow(windowID: entry.windowID, pid: entry.pid) {
                        _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
                    } else if !Self.windowExistsInCG(entry.windowID) {
                        deadIDs.append(entry.windowID)
                    }
                case .livePiP:
                    break
                }
            }
            if !deadIDs.isEmpty {
                await MainActor.run { [weak self] in
                    self?.removeDeadWindows(deadIDs)
                }
            }
        }
    }

    private func raiseWindow(windowID: CGWindowID, pid: pid_t) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
            if let axWin = Self.findAXWindow(windowID: windowID, pid: pid) {
                _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
            }
        }
    }

    private nonisolated static func applyPositionLocksOffMain(_ entries: [LockedWindowEntry]) -> [CGWindowID] {
        var deadIDs: [CGWindowID] = []
        for entry in entries {
            guard let lockedFrame = entry.lockedAXFrame else { continue }
            guard let axWin = findAXWindow(windowID: entry.windowID, pid: entry.pid),
                  let current = copyAXFrame(axWin)
            else {
                if !windowExistsInCG(entry.windowID) {
                    deadIDs.append(entry.windowID)
                }
                continue
            }
            if abs(current.origin.x - lockedFrame.origin.x) > 2 ||
                abs(current.origin.y - lockedFrame.origin.y) > 2 ||
                abs(current.width - lockedFrame.width) > 2 ||
                abs(current.height - lockedFrame.height) > 2
            {
                DisplayGeometry.setWindowFrameSafe(axWin, frame: lockedFrame)
            }
        }
        return deadIDs
    }

    private nonisolated static func windowExistsInCG(_ windowID: CGWindowID) -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return true
        }
        return list.contains { ($0[kCGWindowNumber as String] as? CGWindowID) == windowID }
    }

    private nonisolated static func findAXWindow(windowID: CGWindowID, pid: pid_t) -> AXUIElement? {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement]
        else { return nil }
        for win in windows {
            WindowIDResolver.applyMessagingTimeout(0.5, to: win)
            var roleRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(win, kAXRoleAttribute as CFString, &roleRef) == .success,
                  (roleRef as? String) == (kAXWindowRole as String)
            else { continue }
            if WindowIDResolver.windowID(for: win) == windowID {
                return win
            }
        }
        return nil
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
        let posVal = unsafeDowncast(posRef, to: AXValue.self)
        let sizeVal = unsafeDowncast(sizeRef, to: AXValue.self)
        guard AXValueGetValue(posVal, .cgPoint, &pos),
              AXValueGetValue(sizeVal, .cgSize, &size)
        else { return nil }
        return CGRect(origin: pos, size: size)
    }
}

private func windowLockObserverCallback(
    _ observer: AXObserver,
    _ element: AXUIElement,
    _ notification: CFString,
    _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    let manager = Unmanaged<WindowLockManager>.fromOpaque(refcon).takeUnretainedValue()
    var pid: pid_t = 0
    _ = AXUIElementGetPid(element, &pid)
    let resolvedPID: pid_t? = pid > 0 ? pid : nil
    MainActor.assumeIsolated {
        manager.enforcePositionLocks(for: resolvedPID)
    }
}
