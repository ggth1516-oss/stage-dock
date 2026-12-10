import AppKit
import KeyboardShortcuts
import LocalIPCKit
import MacSystemKit
import PhosphorSwift
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI

public extension KeyboardShortcuts.Name {
    static let windowSwitcher = Self("windowSwitcher", default: .init(.tab, modifiers: [.option]))
    static let commandPalette = Self("commandPalette", default: .init(.space, modifiers: [.option]))
}

private final class OverlayPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Manages global keyboard shortcuts (`Option+Tab` Window Switcher & `Option+Space` Command Palette).
@MainActor
public final class GlobalOverlayController {
    private let panel = OverlayPanel()
    private let windowTracker: WindowTracker
    private let shelfService: ShelfClipboardService
    private let moduleHost: ModuleHostService
    private let configProvider: () -> StageDockConfig
    private let onActivateWorkspace: (WorkspaceDefinition) -> Void

    public init(
        windowTracker: WindowTracker,
        shelfService: ShelfClipboardService,
        moduleHost: ModuleHostService,
        configProvider: @escaping () -> StageDockConfig,
        onActivateWorkspace: @escaping (WorkspaceDefinition) -> Void
    ) {
        self.windowTracker = windowTracker
        self.shelfService = shelfService
        self.moduleHost = moduleHost
        self.configProvider = configProvider
        self.onActivateWorkspace = onActivateWorkspace
    }

    public func registerHotKeys() {
        KeyboardShortcuts.onKeyDown(for: .windowSwitcher) { [weak self] in
            Task { @MainActor in
                self?.toggleWindowSwitcher()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .commandPalette) { [weak self] in
            Task { @MainActor in
                self?.toggleCommandPalette()
            }
        }
    }

    public func toggleWindowSwitcher() {
        if panel.isVisible {
            panel.orderOut(nil)
            return
        }
        let view = WindowSwitcherOverlayView(
            windows: windowTracker.windows,
            apps: windowTracker.runningApps,
            onSelect: { [weak self] window in
                self?.panel.orderOut(nil)
                WindowActionsService.activateOrLaunch(bundleId: window.bundleIdentifier)
            },
            onDismiss: { [weak self] in
                self?.panel.orderOut(nil)
            }
        )
        presentCentered(view)
    }

    public func toggleCommandPalette() {
        if panel.isVisible {
            panel.orderOut(nil)
            return
        }
        let installedApps = AppScanner.scanInstalledApps()
        let view = CommandPaletteOverlayView(
            windows: windowTracker.windows,
            installedApps: installedApps,
            workspaces: configProvider().workspaces,
            clipboardEntries: shelfService.clipboardHistory,
            moduleItems: moduleHost.allSpotlightItems,
            onDismiss: { [weak self] in
                self?.panel.orderOut(nil)
            },
            onSelectWindow: { [weak self] win in
                self?.panel.orderOut(nil)
                WindowActionsService.activateOrLaunch(bundleId: win.bundleIdentifier)
            },
            onSelectApp: { [weak self] app in
                self?.panel.orderOut(nil)
                WindowActionsService.activateOrLaunch(bundleId: app.bundleIdentifier)
            },
            onSelectWorkspace: { [weak self] ws in
                self?.panel.orderOut(nil)
                self?.onActivateWorkspace(ws)
            },
            onSelectClipboard: { [weak self] entry in
                self?.panel.orderOut(nil)
                self?.shelfService.copyEntryToPasteboard(entry)
            },
            onSelectSpotlightItem: { [weak self] item in
                self?.panel.orderOut(nil)
                self?.moduleHost.triggerActionButton(moduleId: item.moduleId, actionId: item.actionCommand)
            }
        )
        presentCentered(view)
    }

    private func presentCentered<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        panel.contentView = hosting
        let size = hosting.fittingSize
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2 + 60)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }
}

private struct WindowSwitcherOverlayView: View {
    let windows: [TrackedWindow]
    let apps: [TrackedApp]
    let onSelect: (TrackedWindow) -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Ph.browsers.regular.frame(width: 16, height: 16)
                Text("Przełącznik okien")
                    .font(.headline)
                Spacer()
                Button("Esc") { onDismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }

            if windows.isEmpty {
                Text("Brak otwartych okien")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(windows) { win in
                            let app = apps.first(where: { $0.id == win.bundleIdentifier })
                            Button {
                                onSelect(win)
                            } label: {
                                HStack(spacing: 10) {
                                    if let url = app?.bundleURL {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                            .resizable()
                                            .frame(width: 24, height: 24)
                                    } else {
                                        Ph.appWindow.regular.frame(width: 22, height: 22)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(win.title.isEmpty ? (app?.name ?? win.bundleIdentifier) : win.title)
                                            .font(.callout.weight(.medium))
                                            .lineLimit(1)
                                        Text(app?.name ?? win.bundleIdentifier)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(8)
                                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .padding(14)
        .frame(width: 440)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        )
        .onExitCommand(perform: onDismiss)
    }
}

private struct CommandPaletteOverlayView: View {
    let windows: [TrackedWindow]
    let installedApps: [DiscoveredApp]
    let workspaces: [WorkspaceDefinition]
    let clipboardEntries: [ClipboardEntry]
    let moduleItems: [SpotlightItem]
    let onDismiss: () -> Void
    let onSelectWindow: (TrackedWindow) -> Void
    let onSelectApp: (DiscoveredApp) -> Void
    let onSelectWorkspace: (WorkspaceDefinition) -> Void
    let onSelectClipboard: (ClipboardEntry) -> Void
    let onSelectSpotlightItem: (SpotlightItem) -> Void

    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Ph.magnifyingGlass.regular.frame(width: 16, height: 16).foregroundStyle(.secondary)
                TextField("Szukaj aplikacji, okien, widoków, schowka i modułów...", text: $query)
                    .textFieldStyle(.plain)
                    .font(.body)
                Button("Esc") { onDismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            .padding(10)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    let matchingWS = workspaces.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
                    if !matchingWS.isEmpty {
                        sectionHeader("Wspólne Widoki")
                        ForEach(matchingWS) { ws in
                            paletteRow(title: ws.name, subtitle: "Workspace (\(ws.appBundleIds.count) aplikacji)") {
                                onSelectWorkspace(ws)
                            }
                        }
                    }

                    let matchingMod = moduleItems.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
                    if !matchingMod.isEmpty {
                        sectionHeader("Moduły")
                        ForEach(matchingMod, id: \.id) { item in
                            paletteRow(title: item.title, subtitle: item.subtitle ?? item.moduleId) {
                                onSelectSpotlightItem(item)
                            }
                        }
                    }

                    let matchingWin = windows.filter {
                        query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.bundleIdentifier.localizedCaseInsensitiveContains(query)
                    }.prefix(6)
                    if !matchingWin.isEmpty {
                        sectionHeader("Otwarte okna")
                        ForEach(Array(matchingWin)) { win in
                            paletteRow(title: win.title.isEmpty ? win.bundleIdentifier : win.title, subtitle: win.bundleIdentifier) {
                                onSelectWindow(win)
                            }
                        }
                    }

                    let matchingApps = installedApps.filter {
                        query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
                    }.prefix(8)
                    if !matchingApps.isEmpty {
                        sectionHeader("Aplikacje")
                        ForEach(Array(matchingApps)) { app in
                            paletteRow(title: app.name, subtitle: app.bundleIdentifier) {
                                onSelectApp(app)
                            }
                        }
                    }

                    let matchingClip = clipboardEntries.filter {
                        query.isEmpty || $0.previewText.localizedCaseInsensitiveContains(query)
                    }.prefix(5)
                    if !matchingClip.isEmpty {
                        sectionHeader("Schowek")
                        ForEach(Array(matchingClip)) { entry in
                            paletteRow(title: entry.previewText, subtitle: entry.sourceBundleId ?? "Clipboard") {
                                onSelectClipboard(entry)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
        }
        .padding(14)
        .frame(width: 520)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        )
        .onExitCommand(perform: onDismiss)
    }

    @ViewBuilder
    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.top, 4)
    }

    @ViewBuilder
    private func paletteRow(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout).lineLimit(1)
                    Text(subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
            }
            .padding(7)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }
}
