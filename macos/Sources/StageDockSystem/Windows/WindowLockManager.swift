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
@MainActor
public final class WindowLockManager: ObservableObject {
    @Published public private(set) var lockedWindows: [CGWindowID: LockedWindowEntry] = [:]

    private var timer: Timer?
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
            lockedWindows[window.id] = LockedWindowEntry(
                windowID: window.id,
                pid: window.pid,
                mode: .lockPosition,
                lockedAXFrame: window.frame
            )
            ensureTimerRunning()

        case .softPin:
            pipController.close(windowID: window.id)
            lockedWindows[window.id] = LockedWindowEntry(
                windowID: window.id,
                pid: window.pid,
                mode: .softPin,
                lockedAXFrame: nil
            )
            raiseWindow(windowID: window.id, pid: window.pid)
            ensureTimerRunning()

        case .livePiP:
            lockedWindows[window.id] = LockedWindowEntry(
                windowID: window.id,
                pid: window.pid,
                mode: .livePiP,
                lockedAXFrame: nil
            )
            pipController.open(windowID: window.id, title: window.title) { [weak self] closedID in
                Task { @MainActor in
                    self?.lockedWindows.removeValue(forKey: closedID)
                }
            }
        }
    }

    public func unlock(windowID: CGWindowID) {
        let existing = lockedWindows.removeValue(forKey: windowID)
        if existing?.mode == .livePiP {
            pipController.close(windowID: windowID)
        }
        if !lockedWindows.values.contains(where: { $0.mode == .lockPosition || $0.mode == .softPin }) {
            timer?.invalidate()
            timer = nil
        }
    }

    public func stopAll() {
        timer?.invalidate()
        timer = nil
        pipController.closeAll()
        lockedWindows.removeAll()
    }

    private func ensureTimerRunning() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.enforceLocks()
            }
        }
    }

    private func enforceLocks() {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        for entry in lockedWindows.values {
            switch entry.mode {
            case .lockPosition:
                guard let lockedFrame = entry.lockedAXFrame,
                      let axWin = findAXWindow(windowID: entry.windowID, pid: entry.pid),
                      let current = copyAXFrame(axWin)
                else { continue }
                if abs(current.origin.x - lockedFrame.origin.x) > 2 ||
                    abs(current.origin.y - lockedFrame.origin.y) > 2 ||
                    abs(current.width - lockedFrame.width) > 2 ||
                    abs(current.height - lockedFrame.height) > 2
                {
                    DisplayGeometry.setWindowFrameSafe(axWin, frame: lockedFrame)
                }

            case .softPin:
                // Keep soft-pinned windows raised on demand without disabling SIP.
                if let axWin = findAXWindow(windowID: entry.windowID, pid: entry.pid) {
                    _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
                }

            case .livePiP:
                break
            }
        }
    }

    private func raiseWindow(windowID: CGWindowID, pid: pid_t) {
        if let axWin = findAXWindow(windowID: windowID, pid: pid) {
            _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }
    }

    private func findAXWindow(windowID: CGWindowID, pid: pid_t) -> AXUIElement? {
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement]
        else { return nil }
        for win in windows {
            if WindowIDResolver.windowID(for: win) == windowID {
                return win
            }
        }
        return nil
    }

    private func copyAXFrame(_ element: AXUIElement) -> CGRect? {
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
