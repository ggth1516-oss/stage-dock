@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Foundation
import MacSystemKit
import StageDockCore

/// Activates Shared Workspaces: tiles windows with `WorkspaceEngine`, performs Group Focus, and handles Solo mode.
@MainActor
public enum WorkspaceService {
    public static func activate(
        _ workspace: WorkspaceDefinition,
        groupFocus: Bool,
        on screen: NSScreen? = NSScreen.main ?? NSScreen.screens.first
    ) {
        guard let screen else { return }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let savedCGRects = workspace.savedFrames.mapValues { $0.cgRect }
        let targetFrames = WorkspaceEngine.computeFrames(
            for: workspace.appBundleIds,
            in: screen.visibleFrame,
            mode: workspace.layoutMode,
            savedFrames: savedCGRects
        )

        let workspaceSet = Set(workspace.appBundleIds)

        if workspace.soloMode {
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app != .current {
                if let bundleId = app.bundleIdentifier, !workspaceSet.contains(bundleId) {
                    app.hide()
                }
            }
        }

        for bundleId in workspace.appBundleIds {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                running.unhide()
                if groupFocus {
                    running.activate(options: [])
                }
                if let targetAppKit = targetFrames[bundleId],
                   PermissionChecker.isAccessibilityTrusted(prompt: false)
                {
                    applyFrame(targetAppKit, toPID: running.processIdentifier, primaryHeight: primaryHeight)
                }
            } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = groupFocus
                NSWorkspace.shared.openApplication(at: url, configuration: config)
            }
        }
    }

    public static func focusGroup(for workspace: WorkspaceDefinition) {
        for bundleId in workspace.appBundleIds {
            guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first else {
                continue
            }
            app.unhide()
            app.activate(options: [.activateAllWindows])
        }
    }

    private static func applyFrame(_ appKitRect: CGRect, toPID pid: pid_t, primaryHeight: CGFloat) {
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement],
              let targetWindow = windows.first
        else { return }

        WindowIDResolver.applyMessagingTimeout(0.5, to: targetWindow)
        let axRect = DisplayGeometry.axRect(fromAppKit: appKitRect, primaryScreenHeight: primaryHeight)
        DisplayGeometry.setWindowFrameSafe(targetWindow, frame: axRect)
    }
}
