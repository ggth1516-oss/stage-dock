import AppKit
import PhosphorSwift
import StageDockCore
import StageDockSystem
import SwiftUI

public struct WindowPreviewPopover: View {
    public let app: TrackedApp
    public let thumbnailService: WindowThumbnailService
    public let lockManager: WindowLockManager
    public let onFocusWindow: (TrackedWindow) -> Void
    public let onMinimizeWindow: (TrackedWindow) -> Void
    public let onCloseWindow: (TrackedWindow) -> Void
    public let onTileWindow: (TrackedWindow, WindowTileAction) -> Void
    public let onStashToWorkspace: (String) -> Void

    @State private var thumbnails: [CGWindowID: NSImage] = [:]

    public init(
        app: TrackedApp,
        thumbnailService: WindowThumbnailService,
        lockManager: WindowLockManager,
        onFocusWindow: @escaping (TrackedWindow) -> Void,
        onMinimizeWindow: @escaping (TrackedWindow) -> Void,
        onCloseWindow: @escaping (TrackedWindow) -> Void,
        onTileWindow: @escaping (TrackedWindow, WindowTileAction) -> Void,
        onStashToWorkspace: @escaping (String) -> Void
    ) {
        self.app = app
        self.thumbnailService = thumbnailService
        self.lockManager = lockManager
        self.onFocusWindow = onFocusWindow
        self.onMinimizeWindow = onMinimizeWindow
        self.onCloseWindow = onCloseWindow
        self.onTileWindow = onTileWindow
        self.onStashToWorkspace = onStashToWorkspace
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if app.windows.isEmpty {
                HStack(spacing: 8) {
                    if let url = app.bundleURL {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable()
                            .frame(width: 24, height: 24)
                    }
                    Text(app.name)
                        .font(.headline)
                    Spacer()
                    Text("Brak otwartych okien")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(width: 280)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(app.windows) { window in
                            windowCard(window)
                        }
                    }
                }
                .frame(maxWidth: 680)
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .task(id: app.windows.map(\.id)) {
            for win in app.windows {
                if let img = await thumbnailService.captureThumbnail(
                    windowID: win.id,
                    isMinimized: win.isMinimized
                ) {
                    thumbnails[win.id] = img
                }
            }
        }
    }

    @ViewBuilder
    private func windowCard(_ window: TrackedWindow) -> some View {
        let activeLock = lockManager.lockMode(for: window.id)

        VStack(alignment: .leading, spacing: 8) {
            // Top Bar: Icon + Title, clickable Display badge, Minimize, Close
            HStack(spacing: 6) {
                if let url = app.bundleURL {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                        .resizable()
                        .frame(width: 16, height: 16)
                }
                Text(window.title.isEmpty ? app.name : window.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    onTileWindow(window, .moveToNextDisplay)
                } label: {
                    Text(String(window.displayUUID.prefix(4)))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.2), in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Przenieś na kolejny monitor")

                Button {
                    onMinimizeWindow(window)
                } label: {
                    Ph.minus.regular
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
                .help("Minimalizuj")

                Button {
                    onCloseWindow(window)
                } label: {
                    Ph.x.regular
                        .frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
                .help("Zamknij")
            }

            // Preview image
            Button {
                onFocusWindow(window)
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.black.opacity(0.25))
                    if let img = thumbnails[window.id] ?? thumbnailService.cachedOrLastKnown(for: window.id) {
                        Image(nsImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    } else {
                        VStack(spacing: 4) {
                            Ph.appWindow.regular
                                .frame(width: 28, height: 28)
                                .foregroundStyle(.secondary)
                            Text(window.isMinimized ? "Zminimalizowane" : "Podgląd niedostępny")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 240, height: 148)
            }
            .buttonStyle(.plain)

            // Bottom Action Bar: Left | Right | Max | Stash
            HStack(spacing: 4) {
                tileButton("Lewo", icon: Ph.squareSplitHorizontal.regular) {
                    onTileWindow(window, .leftHalf)
                }
                tileButton("Prawo", icon: Ph.columns.regular) {
                    onTileWindow(window, .rightHalf)
                }
                tileButton("Max", icon: Ph.arrowsOut.regular) {
                    onTileWindow(window, .maximize)
                }
                tileButton("Ukryj", icon: Ph.eyeSlash.regular) {
                    onMinimizeWindow(window)
                }
            }

            // Lock Modes + +Widok
            HStack(spacing: 4) {
                lockButton("Lock", mode: .lockPosition, active: activeLock == .lockPosition, window: window)
                lockButton("Soft-Pin", mode: .softPin, active: activeLock == .softPin, window: window)
                lockButton("Live PiP", mode: .livePiP, active: activeLock == .livePiP, window: window)
                Button("+Widok") {
                    onStashToWorkspace(app.id)
                }
                .font(.caption2.weight(.medium))
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
        }
        .padding(8)
        .frame(width: 256)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func tileButton<Icon: View>(_ title: String, icon: Icon, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                icon.frame(width: 11, height: 11)
                Text(title).font(.caption2)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func lockButton(_ title: String, mode: WindowLockMode, active: Bool, window: TrackedWindow) -> some View {
        Button {
            lockManager.toggleLock(mode, window: window)
        } label: {
            Text(title)
                .font(.caption2.weight(active ? .bold : .regular))
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(
                    (active ? Color.accentColor : Color.secondary.opacity(0.14)),
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}
