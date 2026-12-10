import AppKit
import LocalIPCKit
import MacSystemKit
import StageDockCore
import StageDockModules
import StageDockSystem
import StageDockUI
import SwiftUI

@main
struct StageDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            StageDockRootView()
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let configStore = ConfigStore()
    private let windowTracker = WindowTracker()
    private let nativeDockController = NativeDockController()
    private let windowGuardService = WindowGuardService()
    private let thumbnailService = WindowThumbnailService()
    private let lockManager = WindowLockManager()
    private let shelfService = ShelfClipboardService()
    private let moduleHost = ModuleHostService()
    private let moduleRegistry = ModuleRegistryService()
    private let popoverController = PopoverPanelController()

    private var dockPanelController: DockPanelController?
    private var overlayController: GlobalOverlayController?
    private var settingsWindowController: SettingsWindowController?
    private var settingsViewModel: SettingsViewModel?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let actions = DockBarActions(
            onActivateApp: { bundleId in
                WindowActionsService.activateOrLaunch(bundleId: bundleId)
            },
            onMinimizeApp: { pid in
                WindowActionsService.minimizeApp(pid: pid)
            },
            onQuitApp: { pid in
                WindowActionsService.quitApp(pid: pid)
            },
            onTogglePin: { [weak self] bundleId in
                self?.togglePin(bundleId: bundleId)
            },
            onCreateZone: { [weak self] in
                self?.createNewZone()
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuitStageDock: {
                NSApp.terminate(nil)
            },
            onLaunchpad: {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Launchpad.app"))
            },
            onSpotlight: { [weak self] in
                self?.overlayController?.toggleCommandPalette()
            },
            onShowWindowPreview: { [weak self] app in
                self?.showWindowPreview(for: app)
            },
            onActivateWorkspace: { [weak self] ws in
                guard let self, let panel = self.dockPanelController else { return }
                WorkspaceService.activate(ws, groupFocus: panel.config.workspacePillConfig.groupFocusEnabled)
            },
            onAddAppToWorkspace: { [weak self] bundleId in
                self?.addAppToFirstWorkspace(bundleId: bundleId)
            },
            onOpenAppFolder: { [weak self] folder in
                self?.showAppFolder(folder)
            },
            onOpenDiskFolder: { [weak self] folder in
                self?.showDiskFolder(folder)
            },
            onAddAppToFolder: { [weak self] bundleId, folderId in
                self?.addAppToFolder(bundleId: bundleId, folderId: folderId)
            },
            onOpenShelf: { [weak self] in
                self?.showShelfPopover()
            },
            onDropFilesToShelf: { [weak self] urls in
                self?.shelfService.addShelfURLs(urls)
            },
            onTrashFiles: { urls in
                for url in urls {
                    try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
                }
            },
            onEmptyTrash: {
                let script = "tell application \"Finder\" to empty the trash"
                Task.detached {
                    _ = try? await AppleEventRunner.run(script, language: .appleScript, timeoutSeconds: 10)
                }
            },
            onOpenModule: { [weak self] moduleId in
                self?.showModulePopover(moduleId: moduleId)
            }
        )

        let panelController = DockPanelController(
            configStore: configStore,
            windowTracker: windowTracker,
            shelfService: shelfService,
            moduleHost: moduleHost,
            actions: actions
        )
        self.dockPanelController = panelController

        let overlay = GlobalOverlayController(
            windowTracker: windowTracker,
            shelfService: shelfService,
            moduleHost: moduleHost,
            configProvider: { [weak panelController] in
                panelController?.config ?? .default()
            },
            onActivateWorkspace: { [weak panelController] ws in
                let groupFocus = panelController?.config.workspacePillConfig.groupFocusEnabled ?? true
                WorkspaceService.activate(ws, groupFocus: groupFocus)
            }
        )
        overlay.registerHotKeys()
        self.overlayController = overlay

        windowGuardService.reservedAreasProvider = { [weak panelController] in
            panelController?.reservedAreas() ?? []
        }

        moduleHost.onPresentPopover = { [weak self] moduleId, model in
            self?.presentModulePopover(moduleId: moduleId, model: model)
        }

        windowTracker.start()
        shelfService.maxClipboardItems = panelController.config.shelfClipboardConfig.clipboardHistoryLimit
        shelfService.maxShelfItems = panelController.config.shelfClipboardConfig.shelfMaxItems
        shelfService.startClipboardMonitor()

        panelController.start()
        windowGuardService.start()
        setupStatusItem()

        Task {
            try? await moduleHost.start()
            for record in panelController.config.installedModules where record.enabled {
                moduleRegistry.launchModule(record, socketPath: moduleHost.socketPath)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        lockManager.stopAll()
        shelfService.stopClipboardMonitor()
        moduleRegistry.terminateAll()
        windowGuardService.stop()
        dockPanelController?.stop()
        windowTracker.stop()
        Task {
            await moduleHost.stop()
        }
    }

    // MARK: - Popovers

    private func showWindowPreview(for app: TrackedApp) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.primaryAnchor()
        popoverController.toggle(
            anchorID: "preview-\(app.id)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            WindowPreviewPopover(
                app: app,
                thumbnailService: thumbnailService,
                lockManager: lockManager,
                onFocusWindow: { [weak self] win in
                    self?.popoverController.close()
                    WindowActionsService.activateOrLaunch(bundleId: win.bundleIdentifier)
                },
                onMinimizeWindow: { win in
                    WindowActionsService.minimizeApp(pid: win.pid)
                },
                onCloseWindow: { win in
                    WindowActionsService.quitApp(pid: win.pid)
                },
                onTileWindow: { win, action in
                    WindowActionsService.tileFocusedWindow(pid: win.pid, action: action)
                },
                onStashToWorkspace: { [weak self] bundleId in
                    self?.addAppToFirstWorkspace(bundleId: bundleId)
                }
            )
        }
    }

    private func showAppFolder(_ folder: AppFolderConfig) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.primaryAnchor()
        popoverController.toggle(
            anchorID: "appfolder-\(folder.id)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            AppFolderPopoverView(folder: folder) { [weak self] bundleId in
                self?.popoverController.close()
                WindowActionsService.activateOrLaunch(bundleId: bundleId)
            }
        }
    }

    private func showDiskFolder(_ folder: DiskFolderConfig) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.primaryAnchor()
        popoverController.toggle(
            anchorID: "diskfolder-\(folder.id)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            DiskFolderPopoverView(folder: folder) { [weak self] newMode in
                self?.updateDiskFolderMode(id: folder.id, mode: newMode)
            }
        }
    }

    private func showShelfPopover() {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.primaryAnchor()
        popoverController.toggle(
            anchorID: "shelf",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            ShelfPopoverView(service: shelfService)
        }
    }

    private func showModulePopover(moduleId: String) {
        let model = moduleHost.modulePopovers[moduleId] ?? DeclarativePopoverModel(
            title: moduleId,
            sections: [
                PopoverSection(rows: [
                    .statusPill(label: "Active", colorHex: "#22C55E"),
                    .text("Brak aktywnego widoku z modułu.")
                ])
            ]
        )
        presentModulePopover(moduleId: moduleId, model: model)
    }

    private func presentModulePopover(moduleId: String, model: DeclarativePopoverModel) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.primaryAnchor()
        popoverController.show(
            anchorID: "module-\(moduleId)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            DeclarativePopoverView(moduleId: moduleId, model: model, moduleHost: moduleHost)
        }
    }

    // MARK: - Settings & Menu Bar Status Item

    @objc private func openSettings() {
        guard let panelController = dockPanelController else { return }
        if settingsWindowController == nil {
            let vm = SettingsViewModel(
                config: panelController.config,
                moduleHost: moduleHost,
                moduleRegistry: moduleRegistry,
                shelfService: shelfService,
                nativeDockController: nativeDockController,
                onConfigChanged: { [weak self] updated in
                    self?.dockPanelController?.updateConfig(updated)
                    self?.shelfService.maxClipboardItems = updated.shelfClipboardConfig.clipboardHistoryLimit
                    self?.shelfService.maxShelfItems = updated.shelfClipboardConfig.shelfMaxItems
                    self?.windowGuardService.refitSoon()
                }
            )
            self.settingsViewModel = vm
            self.settingsWindowController = SettingsWindowController(viewModel: vm)
        } else {
            settingsViewModel?.config = panelController.config
        }
        settingsWindowController?.showAndFocus()
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "dock.rectangle", accessibilityDescription: "StageDock")
        }
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        self.statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let isHidden = dockPanelController?.isDockHidden ?? false
        let toggleDock = NSMenuItem(
            title: isHidden ? "Show StageDock" : "Hide StageDock",
            action: #selector(toggleStageDockVisibility),
            keyEquivalent: ""
        )
        toggleDock.target = self
        menu.addItem(toggleDock)

        let nativeHidden = nativeDockController.isNativeDockHidden
        let nativeDockItem = NSMenuItem(
            title: nativeHidden ? "Restore Native macOS Dock" : "Hide Native macOS Dock",
            action: #selector(toggleNativeDock),
            keyEquivalent: ""
        )
        nativeDockItem.target = self
        menu.addItem(nativeDockItem)

        let settingsItem = NSMenuItem(
            title: "Ustawienia StageDock...",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        let srGranted = PermissionChecker.isScreenRecordingGranted()

        let axItem = NSMenuItem(
            title: "Accessibility: \(axGranted ? "Granted" : "Required (Click to Open)")",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        )
        axItem.target = self
        menu.addItem(axItem)

        let srItem = NSMenuItem(
            title: "Screen Recording: \(srGranted ? "Granted" : "Optional (Click to Open)")",
            action: #selector(openScreenRecordingSettings),
            keyEquivalent: ""
        )
        srItem.target = self
        menu.addItem(srItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit StageDock", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func toggleStageDockVisibility() {
        guard let controller = dockPanelController else { return }
        controller.setDockHidden(!controller.isDockHidden)
        windowGuardService.refitSoon()
    }

    @objc private func toggleNativeDock() {
        if nativeDockController.isNativeDockHidden {
            nativeDockController.restoreNativeDock()
        } else {
            nativeDockController.hideNativeDock()
        }
    }

    @objc private func openAccessibilitySettings() {
        _ = PermissionChecker.isAccessibilityTrusted(prompt: true)
        PermissionChecker.openPrivacySettings(.accessibility)
    }

    @objc private func openScreenRecordingSettings() {
        _ = PermissionChecker.requestScreenRecording()
        PermissionChecker.openPrivacySettings(.screenRecording)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    // MARK: - Config Mutations

    private func togglePin(bundleId: String) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        var removed = false
        for i in cfg.blocks.indices {
            if case var .zone(zone) = cfg.blocks[i], zone.pinned {
                if let idx = zone.items.firstIndex(of: .app(bundleId: bundleId)) {
                    zone.items.remove(at: idx)
                    cfg.blocks[i] = .zone(zone)
                    removed = true
                    break
                }
            }
        }
        if !removed {
            if let firstZoneIdx = cfg.blocks.firstIndex(where: {
                if case let .zone(z) = $0 { return z.pinned }
                return false
            }), case var .zone(zone) = cfg.blocks[firstZoneIdx] {
                zone.items.append(.app(bundleId: bundleId))
                cfg.blocks[firstZoneIdx] = .zone(zone)
            }
        }
        controller.updateConfig(cfg)
    }

    private func createNewZone() {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        let newZone = DockZone(
            id: "zone-\(UUID().uuidString.prefix(6))",
            name: "New Zone",
            pinned: true,
            islandBackground: true,
            items: []
        )
        cfg.blocks.append(.zone(newZone))
        controller.updateConfig(cfg)
    }

    private func addAppToFirstWorkspace(bundleId: String) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if cfg.workspaces.isEmpty {
            cfg.workspaces.append(WorkspaceDefinition(id: "ws-1", name: "Widok 1", appBundleIds: [bundleId]))
        } else if !cfg.workspaces[0].appBundleIds.contains(bundleId) {
            cfg.workspaces[0].appBundleIds.append(bundleId)
        }
        controller.updateConfig(cfg)
    }

    private func addAppToFolder(bundleId: String, folderId: String) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if let idx = cfg.appFolders.firstIndex(where: { $0.id == folderId }),
           !cfg.appFolders[idx].appBundleIds.contains(bundleId)
        {
            cfg.appFolders[idx].appBundleIds.append(bundleId)
            controller.updateConfig(cfg)
        }
    }

    private func updateDiskFolderMode(id: String, mode: FolderDisplayMode) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if let idx = cfg.diskFolders.firstIndex(where: { $0.id == id }) {
            cfg.diskFolders[idx].displayMode = mode
            controller.updateConfig(cfg)
        }
    }
}
