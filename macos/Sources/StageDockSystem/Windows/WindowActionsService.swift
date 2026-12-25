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

/// Executes window focus, minimize, hide, quit, launch, and exact-window tiling actions.
@MainActor
public enum WindowActionsService {
    public static func activateOrLaunch(
        bundleId: String,
        hasVisibleWindows: Bool? = nil,
        allowHideIfActive: Bool = true
    ) {
        if let existing = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
            if existing.isActive {
                if allowHideIfActive {
                    existing.hide()
                }
            } else {
                existing.unhide()
                existing.activate(options: [.activateAllWindows])
                unminimizeFirstWindowIfNeeded(pid: existing.processIdentifier)
                if hasVisibleWindows == false, let appURL = existing.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = true
                    NSWorkspace.shared.openApplication(at: appURL, configuration: config)
                }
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
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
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
    }

    public static func focusWindow(pid: pid_t, windowID: CGWindowID) {
        if let app = NSRunningApplication(processIdentifier: pid) {
            app.unhide()
            app.activate(options: [.activateAllWindows])
        }
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
            guard let axWin = findAXWindow(pid: pid, windowID: windowID) else { return }
            WindowIDResolver.applyMessagingTimeout(0.5, to: axWin)
            _ = AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            _ = AXUIElementPerformAction(axWin, kAXRaiseAction as CFString)
        }
    }

    public static func minimizeWindow(pid: pid_t, windowID: CGWindowID) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
            if let axWin = findAXWindow(pid: pid, windowID: windowID) {
                WindowIDResolver.applyMessagingTimeout(0.5, to: axWin)
                _ = AXUIElementSetAttributeValue(axWin, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            }
        }
    }

    /// Closes a single window via its Accessibility close button (`kAXCloseButtonAttribute` + `kAXPressAction`).
    public static func closeWindow(pid: pid_t, windowID: CGWindowID) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
            guard let axWin = findAXWindow(pid: pid, windowID: windowID) else { return }
            WindowIDResolver.applyMessagingTimeout(0.5, to: axWin)
            var closeBtnRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(axWin, kAXCloseButtonAttribute as CFString, &closeBtnRef) == .success,
                  let closeBtnRef,
                  CFGetTypeID(closeBtnRef) == AXUIElementGetTypeID()
            else { return }
            let closeButton = unsafeDowncast(closeBtnRef, to: AXUIElement.self)
            WindowIDResolver.applyMessagingTimeout(0.5, to: closeButton)
            _ = AXUIElementPerformAction(closeButton, kAXPressAction as CFString)
        }
    }

    public static func hideApp(pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.hide()
    }

    public static func quitApp(pid: pid_t) {
        NSRunningApplication(processIdentifier: pid)?.terminate()
    }

    /// Tiles or moves the exact `windowID` on its actual display (`displayUUID`) using `Size -> Position -> Size`
    /// with temporary `AXEnhancedUserInterface` disable for Chromium/Electron apps.
    public static func tileWindow(
        pid: pid_t,
        windowID: CGWindowID,
        displayUUID: String,
        action: WindowTileAction,
        animated: Bool = true
    ) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let primaryHeight = screens.first?.frame.height ?? 0

        let currentScreen: NSScreen = screens.first(where: { screen in
            let sid = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            return DisplayGeometry.persistentDisplayUUID(for: sid) == displayUUID
        }) ?? NSScreen.main ?? screens[0]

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
            targetAppKit = screens[(idx + 1) % screens.count].visibleFrame
        }

        let axTarget = DisplayGeometry.axRect(fromAppKit: targetAppKit, primaryScreenHeight: primaryHeight)

        Task.detached(priority: .userInitiated) {
            let targetElement: AXUIElement?
            if windowID != 0, let exact = findAXWindow(pid: pid, windowID: windowID) {
                targetElement = exact
            } else {
                let appElement = AXUIElementCreateApplication(pid)
                WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
                var focusedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedRef) == .success,
                   let focusedRef,
                   CFGetTypeID(focusedRef) == AXUIElementGetTypeID()
                {
                    targetElement = unsafeDowncast(focusedRef, to: AXUIElement.self)
                } else {
                    targetElement = nil
                }
            }
            guard let window = targetElement else { return }
            WindowIDResolver.applyMessagingTimeout(0.5, to: window)
            _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            if animated, let startFrame = currentAXFrame(of: window), startFrame != axTarget {
                let steps = 5
                for step in 1..<steps {
                    let progress = Double(step) / Double(steps)
                    let eased = 1.0 - pow(1.0 - progress, 3.0)
                    let frame = CGRect(
                        x: startFrame.minX + (axTarget.minX - startFrame.minX) * eased,
                        y: startFrame.minY + (axTarget.minY - startFrame.minY) * eased,
                        width: startFrame.width + (axTarget.width - startFrame.width) * eased,
                        height: startFrame.height + (axTarget.height - startFrame.height) * eased
                    )
                    DisplayGeometry.setWindowFrameSafe(window, frame: frame)
                    try? await Task.sleep(nanoseconds: 16_000_000)
                }
            }
            DisplayGeometry.setWindowFrameSafe(window, frame: axTarget)
            _ = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
    }

    public static func syncSystemMinimizeEffect(_ effect: String) {
        Task.detached(priority: .utility) {
            let domain = "com.apple.dock" as CFString
            CFPreferencesAppSynchronize(domain)
            let current = CFPreferencesCopyAppValue("mineffect" as CFString, domain) as? String ?? "genie"
            guard current != effect else { return }
            CFPreferencesSetAppValue("mineffect" as CFString, effect as CFString, domain)
            CFPreferencesAppSynchronize(domain)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            proc.arguments = ["Dock"]
            try? proc.run()
            proc.waitUntilExit()
        }
    }

    private nonisolated static func currentAXFrame(of window: AXUIElement) -> CGRect? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeRef) == .success,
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

    public static func tileFocusedWindow(pid: pid_t, action: WindowTileAction) {
        tileWindow(pid: pid, windowID: 0, displayUUID: "", action: action)
    }

    private nonisolated static func findAXWindow(pid: pid_t, windowID: CGWindowID) -> AXUIElement? {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var windowsRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &windowsRef) == .success,
              let windows = windowsRef as? [AXUIElement]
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

    private static func unminimizeFirstWindowIfNeeded(pid: pid_t) {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        Task.detached(priority: .userInitiated) {
            guard pid != ProcessInfo.processInfo.processIdentifier else { return }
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
}
