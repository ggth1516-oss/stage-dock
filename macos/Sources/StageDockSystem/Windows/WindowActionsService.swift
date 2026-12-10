import AppKit
@preconcurrency import ApplicationServices
import Foundation
import MacSystemKit

public enum WindowTileAction: String, Sendable, CaseIterable {
    case leftHalf
    case rightHalf
    case maximize
    case moveToNextDisplay
}

/// Executes window focus, minimize, hide, quit, launch, and tiling actions.
@MainActor
public enum WindowActionsService {
    public static func activateOrLaunch(bundleId: String) {
        if let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
            if existing.isActive {
                existing.hide()
            } else {
                existing.unhide()
                existing.activate(options: [.activateAllWindows])
                unminimizeFirstWindowIfNeeded(pid: existing.processIdentifier)
            }
            return
        }

        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else {
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config)
    }

    public static func minimizeApp(pid: pid_t) {
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement]
        else { return }
        for win in windows {
            WindowIDResolver.applyMessagingTimeout(0.5, to: win)
            _ = AXUIElementSetAttributeValue(win, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        }
    }

    public static func hideApp(pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.hide()
    }

    public static func quitApp(pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.terminate()
    }

    public static func tileFocusedWindow(pid: pid_t, action: WindowTileAction) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
              let focusedRef,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID()
        else { return }

        let window = unsafeDowncast(focusedRef, to: AXUIElement.self)
        WindowIDResolver.applyMessagingTimeout(0.5, to: window)

        let screens = NSScreen.screens
        guard let currentScreen = NSScreen.main ?? screens.first else { return }
        let primaryHeight = screens.first?.frame.height ?? currentScreen.frame.height
        let visible = currentScreen.visibleFrame

        let targetAppKit: CGRect
        switch action {
        case .leftHalf:
            targetAppKit = CGRect(x: visible.minX, y: visible.minY, width: floor(visible.width / 2), height: visible.height)
        case .rightHalf:
            let half = floor(visible.width / 2)
            targetAppKit = CGRect(x: visible.minX + half, y: visible.minY, width: visible.width - half, height: visible.height)
        case .maximize:
            targetAppKit = visible
        case .moveToNextDisplay:
            guard screens.count > 1,
                  let idx = screens.firstIndex(of: currentScreen)
            else { return }
            let nextScreen = screens[(idx + 1) % screens.count]
            targetAppKit = nextScreen.visibleFrame
        }

        let axTarget = DisplayGeometry.axRect(fromAppKit: targetAppKit, primaryScreenHeight: primaryHeight)
        DisplayGeometry.setWindowFrameSafe(window, frame: axTarget)
    }

    private static func unminimizeFirstWindowIfNeeded(pid: pid_t) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement],
              let first = windows.first
        else { return }
        WindowIDResolver.applyMessagingTimeout(0.5, to: first)
        _ = AXUIElementSetAttributeValue(first, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        _ = AXUIElementPerformAction(first, kAXRaiseAction as CFString)
    }
}
