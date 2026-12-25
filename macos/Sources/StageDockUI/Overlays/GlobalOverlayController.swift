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
    static let appGrid = Self("appGrid")
    static let toggleShelf = Self("toggleShelf")
    static let toggleNativeDock = Self("toggleNativeDock")
    static let toggleStageDock = Self("toggleStageDock")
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

@MainActor
private final class OverlaySelectionModel: ObservableObject {
    @Published var selectedIndex: Int = 0
    var commandPaletteItemCount: Int = 0
}

private final class OverlayMonitorStorage: @unchecked Sendable {
    var globalMouseMonitor: Any?
    var localMouseMonitor: Any?
    var localKeyMonitor: Any?
    var localFlagsMonitor: Any?

    func teardown() {
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
    }

    deinit {
        teardown()
    }
}

/// Manages global keyboard shortcuts (`Option+Tab` Window Switcher, `Option+Space` Command Palette,
/// App Launcher Grid, Shelf/Dock toggles) with full keyboard navigation and click-outside dismissal.
@MainActor
public final class GlobalOverlayController {
    private enum OverlayMode {
        case none
        case windowSwitcher([TrackedWindow])
        case commandPalette
        case appGrid
    }

    private let panel = OverlayPanel()
    private let monitors = OverlayMonitorStorage()
    private let selectionModel = OverlaySelectionModel()
    private var activeMode: OverlayMode = .none

    private let windowTracker: WindowTracker
    private let thumbnailService: WindowThumbnailService
    private let shelfService: ShelfClipboardService
    private let moduleHost: ModuleHostService
    private let configProvider: () -> StageDockConfig
    private let onActivateWorkspace: (WorkspaceDefinition) -> Void
    private let onPinApp: (String) -> Void
    private let onOpenSettings: () -> Void
    private let onOpenShelf: () -> Void
    private let onToggleNativeDock: () -> Void
    private let onToggleStageDock: () -> Void
    private let onEmptyTrash: () -> Void

    private var cachedInstalledApps: [DiscoveredApp] = []

    public init(
        windowTracker: WindowTracker,
        thumbnailService: WindowThumbnailService = WindowThumbnailService(),
        shelfService: ShelfClipboardService,
        moduleHost: ModuleHostService,
        configProvider: @escaping () -> StageDockConfig,
        onActivateWorkspace: @escaping (WorkspaceDefinition) -> Void,
        onPinApp: @escaping (String) -> Void = { _ in },
        onOpenSettings: @escaping () -> Void = {},
        onOpenShelf: @escaping () -> Void = {},
        onToggleNativeDock: @escaping () -> Void = {},
        onToggleStageDock: @escaping () -> Void = {},
        onEmptyTrash: @escaping () -> Void = {}
    ) {
        self.windowTracker = windowTracker
        self.thumbnailService = thumbnailService
        self.shelfService = shelfService
        self.moduleHost = moduleHost
        self.configProvider = configProvider
        self.onActivateWorkspace = onActivateWorkspace
        self.onPinApp = onPinApp
        self.onOpenSettings = onOpenSettings
        self.onOpenShelf = onOpenShelf
        self.onToggleNativeDock = onToggleNativeDock
        self.onToggleStageDock = onToggleStageDock
        self.onEmptyTrash = onEmptyTrash
    }

    public func registerHotKeys() {
        KeyboardShortcuts.onKeyDown(for: .windowSwitcher) { [weak self] in
            Task { @MainActor in
                self?.handleWindowSwitcherShortcut()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .commandPalette) { [weak self] in
            Task { @MainActor in
                self?.toggleCommandPalette()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .appGrid) { [weak self] in
            Task { @MainActor in
                self?.toggleAppGrid()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .toggleShelf) { [weak self] in
            Task { @MainActor in
                self?.onOpenShelf()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .toggleNativeDock) { [weak self] in
            Task { @MainActor in
                self?.onToggleNativeDock()
            }
        }
        KeyboardShortcuts.onKeyDown(for: .toggleStageDock) { [weak self] in
            Task { @MainActor in
                self?.onToggleStageDock()
            }
        }
    }

    private func handleWindowSwitcherShortcut() {
        if case let .windowSwitcher(wins) = activeMode, panel.isVisible, !wins.isEmpty {
            selectionModel.selectedIndex = (selectionModel.selectedIndex + 1) % wins.count
            return
        }
        toggleWindowSwitcher()
    }

    public func dismiss() {
        activeMode = .none
        monitors.teardown()
        panel.orderOut(nil)
    }

    public func toggleWindowSwitcher() {
        if case .windowSwitcher = activeMode, panel.isVisible {
            dismiss()
            return
        }
        let wins = windowTracker.windows
        selectionModel.selectedIndex = wins.count > 1 ? 1 : 0
        activeMode = .windowSwitcher(wins)

        let view = WindowSwitcherOverlayView(
            windows: wins,
            apps: windowTracker.runningApps,
            thumbnailService: thumbnailService,
            selectionModel: selectionModel,
            onSelect: { [weak self] window in
                self?.dismiss()
                WindowActionsService.focusWindow(pid: window.pid, windowID: window.id)
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )
        presentCentered(view)
        installOverlayMonitors()
    }

    public func toggleCommandPalette() {
        if case .commandPalette = activeMode, panel.isVisible {
            dismiss()
            return
        }
        selectionModel.selectedIndex = 0
        activeMode = .commandPalette

        presentCentered(makeCommandPaletteView(apps: cachedInstalledApps))
        installOverlayMonitors()
        refreshInstalledAppsAsync { [weak self] scanned in
            guard let self, case .commandPalette = self.activeMode, self.panel.isVisible,
                  let hosting = self.panel.contentView as? NSHostingView<CommandPaletteOverlayView>
            else { return }
            hosting.rootView = self.makeCommandPaletteView(apps: scanned)
            self.refitCenteredPanel()
        }
    }

    private func makeCommandPaletteView(apps: [DiscoveredApp]) -> CommandPaletteOverlayView {
        CommandPaletteOverlayView(
            windows: windowTracker.windows,
            installedApps: apps,
            workspaces: configProvider().workspaces,
            diskFolders: configProvider().diskFolders,
            clipboardEntries: shelfService.clipboardHistory,
            moduleItems: moduleHost.allSpotlightItems,
            selectionModel: selectionModel,
            onDismiss: { [weak self] in self?.dismiss() },
            onSelectWindow: { [weak self] win in
                self?.dismiss()
                WindowActionsService.focusWindow(pid: win.pid, windowID: win.id)
            },
            onSelectApp: { [weak self] app in
                self?.dismiss()
                WindowActionsService.activateOrLaunch(bundleId: app.bundleIdentifier)
            },
            onSelectWorkspace: { [weak self] ws in
                self?.dismiss()
                self?.onActivateWorkspace(ws)
            },
            onSelectDiskFolder: { [weak self] folder in
                self?.dismiss()
                NSWorkspace.shared.open(URL(fileURLWithPath: folder.directoryPath))
            },
            onSelectClipboard: { [weak self] entry in
                self?.dismiss()
                self?.shelfService.copyEntryToPasteboard(entry)
            },
            onSelectSpotlightItem: { [weak self] item in
                self?.dismiss()
                self?.moduleHost.triggerActionButton(moduleId: item.moduleId, actionId: item.actionCommand)
            },
            onExecuteQuickAction: { [weak self] action in
                self?.dismiss()
                switch action {
                case .openSettings: self?.onOpenSettings()
                case .openShelf: self?.onOpenShelf()
                case .toggleNativeDock: self?.onToggleNativeDock()
                case .emptyTrash: self?.onEmptyTrash()
                }
            }
        )
    }

    public func toggleAppGrid() {
        if case .appGrid = activeMode, panel.isVisible {
            dismiss()
            return
        }
        activeMode = .appGrid

        presentCentered(makeAppGridView(apps: cachedInstalledApps))
        installOverlayMonitors()
        refreshInstalledAppsAsync { [weak self] scanned in
            guard let self, case .appGrid = self.activeMode, self.panel.isVisible,
                  let hosting = self.panel.contentView as? NSHostingView<AppLauncherGridOverlayView>
            else { return }
            hosting.rootView = self.makeAppGridView(apps: scanned)
            self.refitCenteredPanel()
        }
    }

    private func makeAppGridView(apps: [DiscoveredApp]) -> AppLauncherGridOverlayView {
        AppLauncherGridOverlayView(
            installedApps: apps,
            pinnedBundleIds: pinnedBundleIDs(),
            onLaunchApp: { [weak self] app in
                self?.dismiss()
                WindowActionsService.activateOrLaunch(bundleId: app.bundleIdentifier)
            },
            onPinToggle: { [weak self] bundleId in
                guard let self else { return }
                self.onPinApp(bundleId)
                if case .appGrid = self.activeMode, self.panel.isVisible,
                   let hosting = self.panel.contentView as? NSHostingView<AppLauncherGridOverlayView>
                {
                    hosting.rootView = self.makeAppGridView(apps: self.cachedInstalledApps)
                }
            },
            onShowInFinder: { [weak self] url in
                self?.dismiss()
                NSWorkspace.shared.activateFileViewerSelecting([url])
            },
            onDismiss: { [weak self] in
                self?.dismiss()
            }
        )
    }

    private func pinnedBundleIDs() -> Set<String> {
        Set(configProvider().blocks.flatMap { block -> [String] in
            guard case let .zone(z) = block else { return [] }
            return z.items.compactMap { item in
                if case let .app(bid) = item { return bid }
                return nil
            }
        })
    }

    private func refreshInstalledAppsAsync(onLoaded: @escaping @MainActor ([DiscoveredApp]) -> Void) {
        Task.detached(priority: .userInitiated) { [weak self] in
            let scanned = AppScanner.scanInstalledApps()
            await MainActor.run { [weak self] in
                self?.cachedInstalledApps = scanned
                onLoaded(scanned)
            }
        }
    }

    private func presentCentered<V: View>(_ view: V) {
        let hosting = NSHostingView(rootView: view)
        panel.contentView = hosting
        refitCenteredPanel()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    private func refitCenteredPanel() {
        guard let hosting = panel.contentView else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        guard size.width > 1, size.height > 1 else { return }
        let mouse = NSEvent.mouseLocation
        let screen = (NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2 + 40)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    private func installOverlayMonitors() {
        monitors.teardown()

        monitors.globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible else { return }
                if !self.panel.frame.contains(NSEvent.mouseLocation) {
                    self.dismiss()
                }
            }
        }

        monitors.localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.window !== self.panel && !self.panel.frame.contains(NSEvent.mouseLocation) {
                self.dismiss()
            }
            return event
        }

        monitors.localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged]) { [weak self] event in
            guard let self, self.panel.isVisible, case let .windowSwitcher(wins) = self.activeMode else {
                return event
            }
            let expectedModifiers = KeyboardShortcuts.getShortcut(for: .windowSwitcher)?.modifiers ?? [.option]
            let relevantMask: NSEvent.ModifierFlags = expectedModifiers.intersection([.command, .option, .control, .shift])
            guard !relevantMask.isEmpty else { return event }
            if event.modifierFlags.intersection(relevantMask) != relevantMask, !wins.isEmpty {
                let idx = min(max(0, self.selectionModel.selectedIndex), wins.count - 1)
                let chosen = wins[idx]
                self.dismiss()
                WindowActionsService.focusWindow(pid: chosen.pid, windowID: chosen.id)
            }
            return event
        }

        monitors.localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.keyCode == 53 { // Escape
                self.dismiss()
                return nil
            }
            if case .commandPalette = self.activeMode {
                let count = self.selectionModel.commandPaletteItemCount
                if count > 0 {
                    switch event.keyCode {
                    case 125: // Down Arrow
                        self.selectionModel.selectedIndex = (self.selectionModel.selectedIndex + 1) % count
                        return nil
                    case 126: // Up Arrow
                        self.selectionModel.selectedIndex = (self.selectionModel.selectedIndex - 1 + count) % count
                        return nil
                    default:
                        break
                    }
                }
            }
            if case let .windowSwitcher(wins) = self.activeMode, !wins.isEmpty {
                switch event.keyCode {
                case 48: // Tab
                    let step = event.modifierFlags.contains(.shift) ? -1 : 1
                    self.selectionModel.selectedIndex = (self.selectionModel.selectedIndex + step + wins.count) % wins.count
                    return nil
                case 125: // Down Arrow
                    self.selectionModel.selectedIndex = (self.selectionModel.selectedIndex + 1) % wins.count
                    return nil
                case 126: // Up Arrow
                    self.selectionModel.selectedIndex = (self.selectionModel.selectedIndex - 1 + wins.count) % wins.count
                    return nil
                case 36, 76: // Return / Enter
                    let idx = min(max(0, self.selectionModel.selectedIndex), wins.count - 1)
                    let chosen = wins[idx]
                    self.dismiss()
                    WindowActionsService.focusWindow(pid: chosen.pid, windowID: chosen.id)
                    return nil
                default:
                    break
                }
            }
            return event
        }
    }
}

private struct WindowSwitcherOverlayView: View {
    let windows: [TrackedWindow]
    let apps: [TrackedApp]
    let thumbnailService: WindowThumbnailService
    @ObservedObject var selectionModel: OverlaySelectionModel
    let onSelect: (TrackedWindow) -> Void
    let onDismiss: () -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var thumbnails: [CGWindowID: NSImage] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Ph.browsers.regular.frame(width: 16, height: 16)
                Text(l10n.t(.windowSwitcherTitle))
                    .font(.headline)
                Spacer()
                Text(l10n.t(.keyboardHintNav))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Button("Esc") { onDismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }

            if windows.isEmpty {
                Text(l10n.t(.noOpenWindows))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 12)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(Array(windows.enumerated()), id: \.element.id) { idx, win in
                                let app = apps.first(where: { $0.id == win.bundleIdentifier })
                                let isSelected = idx == selectionModel.selectedIndex
                                let thumb = thumbnails[win.id] ?? thumbnailService.cachedOrLastKnown(for: win.id)

                                Button {
                                    onSelect(win)
                                } label: {
                                    HStack(spacing: 10) {
                                        if let thumb {
                                            Image(nsImage: thumb)
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                                .frame(width: 48, height: 32)
                                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                        } else {
                                            let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                                            if let url = app?.bundleURL,
                                               let cg = IconPipeline.shared.cgImage(forBundleId: app?.id, bundleURL: url, pointSize: 28, displayScale: scale)
                                            {
                                                TrilinearIconView(cgImage: cg, displayScale: scale)
                                                    .frame(width: 28, height: 28)
                                            } else {
                                                Ph.appWindow.regular.frame(width: 24, height: 24)
                                            }
                                        }
                                        VStack(alignment: .leading, spacing: 2) {
                                            let friendlyAppName = app?.name
                                                ?? NSRunningApplication(processIdentifier: win.pid)?.localizedName
                                                ?? l10n.t(.sectionOpenWindows)
                                            Text(win.title.isEmpty ? friendlyAppName : win.title)
                                                .font(.callout.weight(.medium))
                                                .lineLimit(1)
                                            Text(friendlyAppName)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                    }
                                    .padding(8)
                                    .background(
                                        isSelected ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.06),
                                        in: RoundedRectangle(cornerRadius: 8)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .strokeBorder(isSelected ? Color.accentColor.opacity(0.85) : Color.clear, lineWidth: 1.2)
                                    )
                                }
                                .buttonStyle(.plain)
                                .id(win.id)
                            }
                        }
                    }
                    .frame(maxHeight: 340)
                    .onChange(of: selectionModel.selectedIndex) { newIdx in
                        if windows.indices.contains(newIdx) {
                            withAnimation(.easeInOut(duration: 0.1)) {
                                proxy.scrollTo(windows[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 480)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        )
        .task {
            let session = await thumbnailService.makeCaptureSession()
            for win in windows.prefix(10) {
                let scale = WindowThumbnailService.displayScale(for: win.displayUUID)
                if let img = await thumbnailService.captureThumbnail(windowID: win.id, isMinimized: win.isMinimized, displayScale: scale, maxBounds: CGSize(width: 120, height: 80), session: session) {
                    thumbnails[win.id] = img
                }
            }
        }
    }
}

private enum PaletteQuickAction: String, CaseIterable {
    case openSettings
    case openShelf
    case toggleNativeDock
    case emptyTrash
}

private struct PaletteEntry: Identifiable {
    let id: String
    let section: String
    let title: String
    let subtitle: String
    let execute: () -> Void
}

private struct CommandPaletteOverlayView: View {
    let windows: [TrackedWindow]
    let installedApps: [DiscoveredApp]
    let workspaces: [WorkspaceDefinition]
    let diskFolders: [DiskFolderConfig]
    let clipboardEntries: [ClipboardEntry]
    let moduleItems: [SpotlightItem]
    @ObservedObject var selectionModel: OverlaySelectionModel
    let onDismiss: () -> Void
    let onSelectWindow: (TrackedWindow) -> Void
    let onSelectApp: (DiscoveredApp) -> Void
    let onSelectWorkspace: (WorkspaceDefinition) -> Void
    let onSelectDiskFolder: (DiskFolderConfig) -> Void
    let onSelectClipboard: (ClipboardEntry) -> Void
    let onSelectSpotlightItem: (SpotlightItem) -> Void
    let onExecuteQuickAction: (PaletteQuickAction) -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var entries: [PaletteEntry] {
        var list: [PaletteEntry] = []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        for ws in workspaces where trimmed.isEmpty || ws.name.localizedCaseInsensitiveContains(trimmed) {
            list.append(PaletteEntry(
                id: "ws-\(ws.id)",
                section: l10n.t(.sectionWorkspaces),
                title: ws.name,
                subtitle: "\(ws.appBundleIds.count) apps",
                execute: { onSelectWorkspace(ws) }
            ))
        }

        for item in moduleItems where trimmed.isEmpty || item.title.localizedCaseInsensitiveContains(trimmed) {
            list.append(PaletteEntry(
                id: "mod-\(item.id)",
                section: l10n.t(.sectionModules),
                title: item.title,
                subtitle: item.subtitle ?? item.moduleId,
                execute: { onSelectSpotlightItem(item) }
            ))
        }

        for win in windows where trimmed.isEmpty
            || win.title.localizedCaseInsensitiveContains(trimmed)
            || win.bundleIdentifier.localizedCaseInsensitiveContains(trimmed)
        {
            let appName = NSRunningApplication(processIdentifier: win.pid)?.localizedName ?? l10n.t(.sectionOpenWindows)
            list.append(PaletteEntry(
                id: "win-\(win.id)",
                section: l10n.t(.sectionOpenWindows),
                title: win.title.isEmpty ? appName : win.title,
                subtitle: appName,
                execute: { onSelectWindow(win) }
            ))
            if list.filter({ $0.section == l10n.t(.sectionOpenWindows) }).count >= 6 { break }
        }

        for app in installedApps where trimmed.isEmpty || app.name.localizedCaseInsensitiveContains(trimmed) {
            let folder = app.path.deletingLastPathComponent().lastPathComponent
            list.append(PaletteEntry(
                id: "app-\(app.id)",
                section: l10n.t(.sectionApps),
                title: app.name,
                subtitle: folder.isEmpty ? l10n.t(.sectionApps) : folder,
                execute: { onSelectApp(app) }
            ))
            if list.filter({ $0.section == l10n.t(.sectionApps) }).count >= 8 { break }
        }

        for folder in diskFolders where trimmed.isEmpty || folder.name.localizedCaseInsensitiveContains(trimmed) {
            list.append(PaletteEntry(
                id: "df-\(folder.id)",
                section: l10n.t(.sectionDiskFolders),
                title: folder.name,
                subtitle: folder.directoryPath,
                execute: { onSelectDiskFolder(folder) }
            ))
        }

        for entry in clipboardEntries where trimmed.isEmpty || entry.previewText.localizedCaseInsensitiveContains(trimmed) {
            let sourceApp = entry.sourceBundleId.flatMap {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.deletingPathExtension().lastPathComponent
            }
            list.append(PaletteEntry(
                id: "clip-\(entry.id.uuidString)",
                section: l10n.t(.sectionClipboard),
                title: entry.previewText,
                subtitle: sourceApp ?? l10n.t(.clipboardTitle),
                execute: { onSelectClipboard(entry) }
            ))
            if list.filter({ $0.section == l10n.t(.sectionClipboard) }).count >= 5 { break }
        }

        let quickActions: [(PaletteQuickAction, String)] = [
            (.openSettings, l10n.t(.openSettings)),
            (.openShelf, l10n.t(.shortcutToggleShelf)),
            (.toggleNativeDock, l10n.t(.shortcutToggleNativeDock)),
            (.emptyTrash, l10n.t(.emptyTrash))
        ]
        for (qa, label) in quickActions where trimmed.isEmpty || label.localizedCaseInsensitiveContains(trimmed) {
            list.append(PaletteEntry(
                id: "qa-\(qa.rawValue)",
                section: l10n.t(.sectionQuickActions),
                title: label,
                subtitle: "StageDock",
                execute: { onExecuteQuickAction(qa) }
            ))
        }

        return list
    }

    var body: some View {
        let items = entries
        let _ = (selectionModel.commandPaletteItemCount = items.count)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Ph.magnifyingGlass.regular.frame(width: 16, height: 16).foregroundStyle(.secondary)
                TextField(l10n.t(.commandPalettePlaceholder), text: $query)
                    .textFieldStyle(.plain)
                    .font(.body)
                    .focused($searchFocused)
                    .onSubmit {
                        let idx = min(max(0, selectionModel.selectedIndex), max(0, items.count - 1))
                        if items.indices.contains(idx) {
                            items[idx].execute()
                        }
                    }
                Button("Esc") { onDismiss() }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
            .padding(10)
            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, entry in
                            if idx == 0 || items[idx - 1].section != entry.section {
                                Text(entry.section)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.top, idx == 0 ? 0 : 4)
                            }
                            let isSelected = idx == selectionModel.selectedIndex
                            Button(action: entry.execute) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.title).font(.callout).lineLimit(1)
                                        Text(entry.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .padding(7)
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.24) : Color.primary.opacity(0.05),
                                    in: RoundedRectangle(cornerRadius: 8)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(isSelected ? Color.accentColor.opacity(0.85) : Color.clear, lineWidth: 1.1)
                                )
                            }
                            .buttonStyle(.plain)
                            .id(entry.id)
                        }
                    }
                }
                .frame(maxHeight: 340)
                .onChange(of: query) { _ in
                    selectionModel.selectedIndex = 0
                }
                .onChange(of: selectionModel.selectedIndex) { newIdx in
                    if items.indices.contains(newIdx) {
                        proxy.scrollTo(items[newIdx].id, anchor: .center)
                    }
                }
            }

            Text(l10n.t(.keyboardHintNav))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 540)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
        )
        .onAppear {
            searchFocused = true
        }
        .onMoveCommand { direction in
            guard !items.isEmpty else { return }
            switch direction {
            case .down:
                selectionModel.selectedIndex = (selectionModel.selectedIndex + 1) % items.count
            case .up:
                selectionModel.selectedIndex = (selectionModel.selectedIndex - 1 + items.count) % items.count
            default:
                break
            }
        }
    }
}
