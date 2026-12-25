@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Foundation
import LocalIPCKit
import MacSystemKit
import StageDockCore

/// Activates Shared Workspaces: tiles windows with `WorkspaceEngine`, performs Group Focus,
/// handles Solo mode, and snapshots normalized `0.0...1.0` window frames.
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

        let axTrusted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        var frameOps: [(pid: pid_t, axRect: CGRect)] = []
        var pendingLaunchOps: [(bundleId: String, axRect: CGRect)] = []

        for bundleId in workspace.appBundleIds {
            if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                running.unhide()
                if groupFocus {
                    running.activate(options: [])
                }
                if let targetAppKit = targetFrames[bundleId], axTrusted {
                    let axRect = DisplayGeometry.axRect(fromAppKit: targetAppKit, primaryScreenHeight: primaryHeight)
                    frameOps.append((running.processIdentifier, axRect))
                }
            } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                let config = NSWorkspace.OpenConfiguration()
                config.activates = groupFocus
                NSWorkspace.shared.openApplication(at: url, configuration: config)
                if let targetAppKit = targetFrames[bundleId], axTrusted {
                    let axRect = DisplayGeometry.axRect(fromAppKit: targetAppKit, primaryScreenHeight: primaryHeight)
                    pendingLaunchOps.append((bundleId, axRect))
                }
            }
        }

        if !frameOps.isEmpty {
            Task.detached(priority: .userInitiated) {
                for op in frameOps {
                    applyAXFrameOffMain(op.axRect, toPID: op.pid)
                }
            }
        }

        if !pendingLaunchOps.isEmpty {
            Task.detached(priority: .utility) {
                for op in pendingLaunchOps {
                    for _ in 0..<10 {
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        if let pid = await MainActor.run(body: {
                            NSRunningApplication.runningApplications(withBundleIdentifier: op.bundleId).first?.processIdentifier
                        }) {
                            if applyAXFrameOffMainIfWindowExists(op.axRect, toPID: pid) {
                                break
                            }
                        }
                    }
                }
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

    /// Captures normalized `0.0...1.0` rects relative to `screen.visibleFrame` for running apps in `bundleIds`.
    public static func captureCurrentFrames(for bundleIds: [String], on screen: NSScreen? = NSScreen.main ?? NSScreen.screens.first) async -> [String: IPCRect] {
        guard PermissionChecker.isAccessibilityTrusted(prompt: false),
              let screen
        else { return [:] }
        let visible = screen.visibleFrame
        guard visible.width > 10, visible.height > 10 else { return [:] }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height

        var targets: [(bundleId: String, pid: pid_t)] = []
        for bundleId in bundleIds {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
                targets.append((bundleId, app.processIdentifier))
            }
        }
        guard !targets.isEmpty else { return [:] }

        return await Task.detached(priority: .userInitiated) {
            var captured: [String: IPCRect] = [:]
            for item in targets {
                guard let axRect = readFrontWindowAXFrameOffMain(pid: item.pid) else { continue }
                let appKit = DisplayGeometry.appKitRect(fromAX: axRect, primaryScreenHeight: primaryHeight)
                let normX = max(0.0, min(0.95, (appKit.minX - visible.minX) / visible.width))
                let normY = max(0.0, min(0.95, (appKit.minY - visible.minY) / visible.height))
                let normW = max(0.1, min(1.0 - normX, appKit.width / visible.width))
                let normH = max(0.1, min(1.0 - normY, appKit.height / visible.height))
                captured[item.bundleId] = IPCRect(x: normX, y: normY, width: normW, height: normH)
            }
            return captured
        }.value
    }

    private nonisolated static func applyAXFrameOffMain(_ axRect: CGRect, toPID pid: pid_t) {
        _ = applyAXFrameOffMainIfWindowExists(axRect, toPID: pid)
    }

    @discardableResult
    private nonisolated static func applyAXFrameOffMainIfWindowExists(_ axRect: CGRect, toPID pid: pid_t) -> Bool {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return false }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement],
              let targetWindow = windows.first
        else { return false }

        WindowIDResolver.applyMessagingTimeout(0.5, to: targetWindow)
        DisplayGeometry.setWindowFrameSafe(targetWindow, frame: axRect)
        return true
    }

    private nonisolated static func readFrontWindowAXFrameOffMain(pid: pid_t) -> CGRect? {
        guard pid != ProcessInfo.processInfo.processIdentifier else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement],
              let targetWindow = windows.first
        else { return nil }

        WindowIDResolver.applyMessagingTimeout(0.5, to: targetWindow)
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(targetWindow, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(targetWindow, kAXSizeAttribute as CFString, &sizeRef) == .success,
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
