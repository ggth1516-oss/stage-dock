import AppKit
import MacSystemKit
import StageDockCore
import StageDockSystem
import SwiftUI

public struct WindowPreviewPopover: View {
    public let app: TrackedApp
    public let appearance: DockAppearanceConfig
    public let workspaces: [WorkspaceDefinition]
    @ObservedObject public var windowTracker: WindowTracker
    public let thumbnailService: WindowThumbnailService
    @ObservedObject public var lockManager: WindowLockManager
    public let onFocusWindow: (TrackedWindow) -> Void
    public let onMinimizeWindow: (TrackedWindow) -> Void
    public let onCloseWindow: (TrackedWindow) -> Void
    public let onTileWindow: (TrackedWindow, WindowTileAction) -> Void
    public let onStashToWorkspace: (String, String?) -> Void
    public let onRequestScreenRecording: () -> Void
    public let onRequestAccessibility: () -> Void
    public let onSizeInvalidated: () -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var thumbnails: [CGWindowID: NSImage] = [:]
    @State private var stashedFeedback: String?
    @State private var feedbackTask: Task<Void, Never>?

    public init(
        app: TrackedApp,
        appearance: DockAppearanceConfig = DockAppearanceConfig(),
        workspaces: [WorkspaceDefinition] = [],
        windowTracker: WindowTracker,
        thumbnailService: WindowThumbnailService,
        lockManager: WindowLockManager,
        onFocusWindow: @escaping (TrackedWindow) -> Void,
        onMinimizeWindow: @escaping (TrackedWindow) -> Void,
        onCloseWindow: @escaping (TrackedWindow) -> Void,
        onTileWindow: @escaping (TrackedWindow, WindowTileAction) -> Void,
        onStashToWorkspace: @escaping (String, String?) -> Void,
        onRequestScreenRecording: @escaping () -> Void = {},
        onRequestAccessibility: @escaping () -> Void = {},
        onSizeInvalidated: @escaping () -> Void = {}
    ) {
        self.app = app
        self.appearance = appearance
        self.workspaces = workspaces
        self.windowTracker = windowTracker
        self.thumbnailService = thumbnailService
        self.lockManager = lockManager
        self.onFocusWindow = onFocusWindow
        self.onMinimizeWindow = onMinimizeWindow
        self.onCloseWindow = onCloseWindow
        self.onTileWindow = onTileWindow
        self.onStashToWorkspace = onStashToWorkspace
        self.onRequestScreenRecording = onRequestScreenRecording
        self.onRequestAccessibility = onRequestAccessibility
        self.onSizeInvalidated = onSizeInvalidated
    }

    private var liveApp: TrackedApp {
        windowTracker.runningApps.first(where: { $0.id == app.id })
            ?? TrackedApp(id: app.id, pid: app.pid, name: app.name, bundleURL: app.bundleURL, isActive: false, isHidden: false, windows: [])
    }

    public static func previewSize(
        for windowFrame: CGRect,
        image: NSImage?,
        minWidth: CGFloat = 190,
        minHeight: CGFloat = 114,
        maxWidth: CGFloat = 320,
        maxHeight: CGFloat = 230
    ) -> CGSize {
        let rawSize: CGSize = {
            if let image {
                if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
                    return CGSize(width: CGFloat(rep.pixelsWide), height: CGFloat(rep.pixelsHigh))
                }
                if image.size.width > 1, image.size.height > 1 { return image.size }
            }
            if windowFrame.width > 10, windowFrame.height > 10 { return windowFrame.size }
            return CGSize(width: 240, height: 150)
        }()

        let scaleDown = min(maxWidth / rawSize.width, maxHeight / rawSize.height)
        var w = round(rawSize.width * scaleDown)
        var h = round(rawSize.height * scaleDown)
        if w < minWidth && h < minHeight {
            let scaleUp = min(minWidth / max(1, w), minHeight / max(1, h))
            w = min(maxWidth, round(w * scaleUp))
            h = min(maxHeight, round(h * scaleUp))
        }
        return CGSize(width: min(maxWidth, max(minWidth, w)), height: min(maxHeight, max(minHeight, h)))
    }

    public var body: some View {
        let currentApp = liveApp
        let axTrusted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        let srGranted = thumbnailService.isScreenRecordingGranted

        VStack(alignment: .center, spacing: 8) {
            if !axTrusted {
                permissionNoticeBanner(
                    text: l10n.t(.axMissingBanner),
                    buttonTitle: l10n.t(.grantNow),
                    action: onRequestAccessibility
                )
            } else if !srGranted && !currentApp.windows.isEmpty {
                permissionNoticeBanner(
                    text: l10n.t(.previewMissingSRBanner),
                    buttonTitle: l10n.t(.grantNow),
                    action: onRequestScreenRecording
                )
            }

            if let stashedFeedback {
                Text(stashedFeedback)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }

            if currentApp.windows.isEmpty {
                VStack(spacing: 4) {
                    Text(currentApp.name)
                        .font(.callout.weight(.semibold))
                    Text(l10n.t(.noOpenWindows))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
                .frame(width: 220)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(currentApp.windows) { window in
                            WindowPreviewCard(
                                window: window,
                                appName: currentApp.name,
                                appBundleId: currentApp.id,
                                workspaces: workspaces,
                                previewImage: thumbnails[window.id] ?? thumbnailService.cachedOrLastKnown(for: window.id),
                                activeLock: lockManager.lockMode(for: window.id),
                                axTrusted: axTrusted,
                                onFocusWindow: { onFocusWindow(window) },
                                onMinimizeWindow: { onMinimizeWindow(window) },
                                onCloseWindow: { onCloseWindow(window) },
                                onTileWindow: { action in onTileWindow(window, action) },
                                onToggleLock: { mode in lockManager.toggleLock(mode, window: window) },
                                onStashToWorkspace: { wsID in
                                    onStashToWorkspace(currentApp.id, wsID)
                                    let wsName = workspaces.first(where: { $0.id == wsID })?.name
                                        ?? workspaces.first?.name
                                        ?? l10n.t(.sectionWorkspaces)
                                    feedbackTask?.cancel()
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        stashedFeedback = l10n.tf(.addedToWorkspaceFeedback, wsName)
                                    }
                                    feedbackTask = Task { @MainActor in
                                        try? await Task.sleep(nanoseconds: 1_800_000_000)
                                        guard !Task.isCancelled else { return }
                                        withAnimation { stashedFeedback = nil }
                                    }
                                }
                            )
                        }
                    }
                }
                .frame(maxWidth: 960)
            }
        }
        .padding(10)
        .stageDockPopoverSurface(appearance: appearance)
        .onChange(of: currentApp.windows.map(\.id)) { _ in
            Task { @MainActor in onSizeInvalidated() }
        }
        .task(id: currentApp.windows.map(\.id)) {
            let session = await thumbnailService.makeCaptureSession()
            for win in currentApp.windows {
                let winScale = WindowThumbnailService.displayScale(for: win.displayUUID)
                if let img = await thumbnailService.captureThumbnail(windowID: win.id, isMinimized: win.isMinimized, displayScale: winScale, session: session) {
                    thumbnails[win.id] = img
                }
            }
            onSizeInvalidated()
        }
    }

    @ViewBuilder
    private func permissionNoticeBanner(text: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundStyle(.orange)
                .font(.caption)
            Text(text)
                .font(.caption2)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: 460)
        .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct WindowPreviewCard: View {
    let window: TrackedWindow
    let appName: String
    let appBundleId: String
    let workspaces: [WorkspaceDefinition]
    let previewImage: NSImage?
    let activeLock: WindowLockMode?
    let axTrusted: Bool
    let onFocusWindow: () -> Void
    let onMinimizeWindow: () -> Void
    let onCloseWindow: () -> Void
    let onTileWindow: (WindowTileAction) -> Void
    let onToggleLock: (WindowLockMode) -> Void
    let onStashToWorkspace: (String?) -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var isThumbnailHovered = false
    @State private var isMinimizeHovered = false
    @State private var isCloseHovered = false
    @State private var hoveredActionLabel: String?

    var body: some View {
        let targetPreview = WindowPreviewPopover.previewSize(for: window.frame, image: previewImage)
        let cardWidth = max(230, targetPreview.width) + 14

        VStack(spacing: 8) {
            ZStack {
                Text(window.title.isEmpty ? appName : window.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 58)

                HStack {
                    if let badge = compactDisplayBadge(for: window.displayUUID) {
                        Button {
                            onTileWindow(.moveToNextDisplay)
                        } label: {
                            Text(badge)
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(!axTrusted)
                        .help(l10n.t(.moveToNextDisplay))
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Button(action: onMinimizeWindow) {
                            Image(systemName: "minus")
                                .font(.system(size: 10, weight: .bold))
                                .frame(width: 20, height: 20)
                                .background(isMinimizeHovered ? Color.primary.opacity(0.16) : Color.clear, in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!axTrusted)
                        .opacity(axTrusted ? 1 : 0.45)
                        .onHover { isMinimizeHovered = $0 }
                        .help(l10n.t(.minimize))

                        Button(action: onCloseWindow) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(isCloseHovered ? .white : .primary)
                                .frame(width: 20, height: 20)
                                .background(isCloseHovered ? Color.red.opacity(0.85) : Color.clear, in: Circle())
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!axTrusted)
                        .opacity(axTrusted ? 1 : 0.45)
                        .onHover { isCloseHovered = $0 }
                        .help(l10n.t(.closeWindow))
                    }
                }
            }

            Button(action: onFocusWindow) {
                Group {
                    if let previewImage {
                        Image(nsImage: previewImage)
                            .resizable()
                            .interpolation(.high)
                            .antialiased(true)
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: targetPreview.width, maxHeight: targetPreview.height)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    } else {
                        VStack(spacing: 5) {
                            Image(systemName: window.isMinimized ? "arrow.down.right.and.arrow.up.left" : "macwindow")
                                .font(.system(size: 24))
                                .foregroundStyle(.secondary)
                            Text(window.isMinimized ? l10n.t(.minimizedLabel) : l10n.t(.previewUnavailable))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(width: targetPreview.width, height: targetPreview.height)
                        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isThumbnailHovered ? Color.accentColor.opacity(0.85) : Color.primary.opacity(0.10), lineWidth: isThumbnailHovered ? 1.5 : 0.75)
                )
                .scaleEffect(isThumbnailHovered ? 1.02 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.8), value: isThumbnailHovered)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .onHover { isThumbnailHovered = $0 }

            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    PreviewIconButton(systemImage: "rectangle.lefthalf.inset.filled", tooltip: l10n.t(.tileLeft), isDisabled: !axTrusted, hoveredLabel: $hoveredActionLabel) {
                        onTileWindow(.leftHalf)
                    }
                    PreviewIconButton(systemImage: "rectangle.righthalf.inset.filled", tooltip: l10n.t(.tileRight), isDisabled: !axTrusted, hoveredLabel: $hoveredActionLabel) {
                        onTileWindow(.rightHalf)
                    }
                    PreviewIconButton(systemImage: "arrow.up.left.and.arrow.down.right", tooltip: l10n.t(.tileMaximize), isDisabled: !axTrusted, hoveredLabel: $hoveredActionLabel) {
                        onTileWindow(.maximize)
                    }

                    Divider().frame(height: 14)

                    PreviewIconButton(systemImage: "pin", tooltip: l10n.t(.lockPosition), isActive: activeLock == .lockPosition, isDisabled: !axTrusted, hoveredLabel: $hoveredActionLabel) {
                        onToggleLock(.lockPosition)
                    }
                    PreviewIconButton(systemImage: "square.stack.3d.up", tooltip: l10n.t(.softPinTop), isActive: activeLock == .softPin, isDisabled: !axTrusted, hoveredLabel: $hoveredActionLabel) {
                        onToggleLock(.softPin)
                    }
                    PreviewIconButton(systemImage: "pip", tooltip: l10n.t(.livePiP), isActive: activeLock == .livePiP, hoveredLabel: $hoveredActionLabel) {
                        onToggleLock(.livePiP)
                    }

                    if workspaces.count <= 1 {
                        PreviewIconButton(systemImage: "plus.square.on.square", tooltip: l10n.t(.addToWorkspaceAction), hoveredLabel: $hoveredActionLabel) {
                            onStashToWorkspace(workspaces.first?.id)
                        }
                    } else {
                        Menu {
                            ForEach(workspaces) { ws in
                                Button(ws.name) {
                                    onStashToWorkspace(ws.id)
                                }
                            }
                        } label: {
                            Image(systemName: "plus.square.on.square")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 26, height: 24)
                                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .help(l10n.t(.addToWorkspaceAction))
                    }
                }

                if let hoveredActionLabel {
                    Text(hoveredActionLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.14), value: hoveredActionLabel)
        }
        .padding(8)
        .frame(width: cardWidth)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }

    private func compactDisplayBadge(for uuid: String) -> String? {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return nil }
        for (idx, screen) in screens.enumerated() {
            let sid = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            if DisplayGeometry.persistentDisplayUUID(for: sid) == uuid {
                if idx == 0 {
                    return l10n.t(.mainDisplayBadge)
                }
                return l10n.tf(.displayNumberBadge, idx + 1)
            }
        }
        return nil
    }
}

private struct PreviewIconButton: View {
    let systemImage: String
    let tooltip: String
    var isActive: Bool = false
    var isDisabled: Bool = false
    @Binding var hoveredLabel: String?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isActive ? .white : .primary)
                .frame(width: 26, height: 24)
                .background(
                    isActive
                        ? Color.accentColor
                        : (isHovered ? Color.primary.opacity(0.16) : Color.primary.opacity(0.07)),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .scaleEffect(isHovered && !isDisabled ? 1.07 : 1.0)
                .animation(.easeOut(duration: 0.12), value: isHovered)
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.42 : 1.0)
        .help(tooltip)
        .onHover { hovering in
            isHovered = hovering
            if hovering {
                hoveredLabel = tooltip
            } else if hoveredLabel == tooltip {
                hoveredLabel = nil
            }
        }
    }
}
