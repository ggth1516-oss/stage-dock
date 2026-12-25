import AppKit
import LocalIPCKit
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockModules
import StageDockSystem
import StageDockUI
import SwiftUI

@main
enum StageDockApplication {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let configStore: ConfigStore
    let windowTracker = WindowTracker()
    let nativeDockController = NativeDockController()
    let windowGuardService = WindowGuardService()
    let thumbnailService = WindowThumbnailService()
    let lockManager = WindowLockManager()
    let shelfService: ShelfClipboardService
    let moduleHost = ModuleHostService()
    let moduleRegistry = ModuleRegistryService()
    let badgeMonitor = DockBadgeMonitor()
    let trashMonitor = TrashMonitor()
    let dragShakeMonitor = DragShakeMonitor()
    let popoverController = PopoverPanelController()
    let labelBubblePanel = DockLabelBubblePanel()

    var dockPanelController: DockPanelController?
    var overlayController: GlobalOverlayController?
    var settingsWindowController: SettingsWindowController?
    var settingsViewModel: SettingsViewModel?
    var onboardingWindowController: OnboardingWindowController?
    var iconEditorWindowController: CustomIconEditorWindowController?
    var statusItem: NSStatusItem?
    private var lastQuitShortcutAt: Date?
    private var lastSyncedMinimizeEffect: WindowMinimizeEffect?

    override init() {
        let store = ConfigStore()
        let initialConfig = store.loadOrDefault()
        self.configStore = store
        self.shelfService = ShelfClipboardService(
            persistClipboardHistory: initialConfig.shelfClipboardConfig.persistClipboardHistory
        )
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        let actions = DockBarActions(
            onActivateApp: { [weak self] bundleId, hasVisibleWindows in
                let allowHide = self?.dockPanelController?.config.appearance.clickToMinimize ?? true
                WindowActionsService.activateOrLaunch(
                    bundleId: bundleId,
                    hasVisibleWindows: hasVisibleWindows,
                    allowHideIfActive: allowHide
                )
            },
            onActivateWindow: { pid, windowID in
                WindowActionsService.focusWindow(pid: pid, windowID: windowID)
            },
            onMinimizeApp: { pid in
                WindowActionsService.minimizeApp(pid: pid)
            },
            onQuitApp: { pid, force in
                if force {
                    NSRunningApplication(processIdentifier: pid)?.forceTerminate()
                } else {
                    WindowActionsService.quitApp(pid: pid)
                }
            },
            onTogglePin: { [weak self] bundleId in
                self?.togglePin(bundleId: bundleId)
            },
            onPinExternalApp: { [weak self] bundleId, beforeBundleId, zoneID in
                self?.pinExternalApp(bundleId: bundleId, beforeBundleId: beforeBundleId, zoneID: zoneID)
            },
            onReorderPinnedItem: { [weak self] dragged, target, zoneID in
                self?.reorderPinnedItem(dragged, before: target, inZoneID: zoneID)
            },
            onCreateZone: { [weak self] in
                self?.createNewZone()
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onQuitStageDock: { [weak self] in
                self?.performQuit(fromShortcut: false)
            },
            onLaunchpad: { [weak self] in
                self?.openConfiguredLaunchpad()
            },
            onSpotlight: { [weak self] in
                self?.openConfiguredSpotlight()
            },
            onShowWindowPreview: { [weak self] app, slotID in
                self?.labelBubblePanel.hide()
                self?.showWindowPreview(for: app, slotID: slotID, autoDismissOnHover: false)
            },
            onHoverWindowPreview: { [weak self] app, slotID in
                self?.labelBubblePanel.hide()
                self?.showWindowPreview(for: app, slotID: slotID, autoDismissOnHover: true)
            },
            onHoverSlotChanged: { [weak self] _, hovering in
                self?.popoverController.setSourceSlotHovered(hovering)
            },
            onShowHoverLabel: { [weak self] text, slotID in
                self?.showHoverLabel(text: text, slotID: slotID)
            },
            onHideHoverLabel: { [weak self] in
                self?.labelBubblePanel.hide()
            },
            onActivateWorkspace: { [weak self] ws in
                guard let self, let panel = self.dockPanelController else { return }
                panel.setActiveWorkspace(ws.id)
                WorkspaceService.activate(ws, groupFocus: panel.config.workspacePillConfig.groupFocusEnabled)
            },
            onAddAppToWorkspace: { [weak self] bundleId, workspaceId in
                self?.addAppToWorkspace(bundleId: bundleId, workspaceId: workspaceId)
            },
            onOpenAppFolder: { [weak self] folder, slotID in
                self?.labelBubblePanel.hide()
                self?.showAppFolder(folder, slotID: slotID)
            },
            onOpenDiskFolder: { [weak self] folder, slotID in
                self?.labelBubblePanel.hide()
                self?.showDiskFolder(folder, slotID: slotID)
            },
            onAddAppToFolder: { [weak self] bundleId, folderId in
                self?.addAppToFolder(bundleId: bundleId, folderId: folderId)
            },
            onOpenShelf: { [weak self] slotID in
                self?.labelBubblePanel.hide()
                self?.showShelfPopover(slotID: slotID)
            },
            onDropFilesToShelf: { [weak self] urls in
                self?.shelfService.addShelfURLs(urls)
            },
            onOpenFilesWithApp: { urls, bundleId in
                guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return }
                NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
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
            onOpenModule: { [weak self] moduleId, slotID in
                self?.labelBubblePanel.hide()
                self?.showModulePopover(moduleId: moduleId, slotID: slotID)
            },
            onEditCustomIcon: { [weak self] slot in
                self?.openCustomIconEditor(for: slot)
            },
            onShowInFinder: { url in
                NSWorkspace.shared.activateFileViewerSelecting([url])
            },
            onToggleDefaultLock: { [weak self] app, mode in
                guard let win = app.windows.first else { return }
                self?.lockManager.toggleLock(mode, window: win)
            }
        )

        let panelController = DockPanelController(
            configStore: configStore,
            windowTracker: windowTracker,
            shelfService: shelfService,
            moduleHost: moduleHost,
            badgeMonitor: badgeMonitor,
            trashMonitor: trashMonitor,
            actions: actions
        )
        panelController.isPopoverOpenProvider = { [weak self] in
            self?.popoverController.isVisible ?? false
        }
        self.dockPanelController = panelController
        AppLocalization.shared.language = panelController.config.language

        let overlay = GlobalOverlayController(
            windowTracker: windowTracker,
            thumbnailService: thumbnailService,
            shelfService: shelfService,
            moduleHost: moduleHost,
            configProvider: { [weak panelController] in
                panelController?.config ?? .default()
            },
            onActivateWorkspace: { [weak panelController] ws in
                panelController?.setActiveWorkspace(ws.id)
                let groupFocus = panelController?.config.workspacePillConfig.groupFocusEnabled ?? true
                WorkspaceService.activate(ws, groupFocus: groupFocus)
            },
            onPinApp: { [weak self] bundleId in
                self?.togglePin(bundleId: bundleId)
            },
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onOpenShelf: { [weak self] in
                self?.showShelfPopover()
            },
            onToggleNativeDock: { [weak self] in
                self?.toggleNativeDock()
            },
            onToggleStageDock: { [weak self] in
                self?.toggleStageDockVisibility()
            },
            onEmptyTrash: {
                let script = "tell application \"Finder\" to empty the trash"
                Task.detached {
                    _ = try? await AppleEventRunner.run(script, language: .appleScript, timeoutSeconds: 10)
                }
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
        moduleHost.onOpenCompanion = { [weak self] moduleId in
            self?.deliverCompanionAnchor(moduleId: moduleId, slotID: "module-\(moduleId)")
        }

        dragShakeMonitor.onShakeSummon = { [weak self] point in
            self?.showShelfPopoverAtPoint(point)
        }

        windowTracker.start()
        lastSyncedMinimizeEffect = panelController.config.appearance.minimizeEffect
        applyConfigToServices(panelController.config, syncMinimizeEffect: false)

        panelController.start()
        windowGuardService.start()
        setupStatusItem()

        if !panelController.config.hasCompletedOnboarding || CommandLine.arguments.contains("--onboarding") {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                self?.openOnboarding()
            }
        }

        Task {
            do {
                try await moduleHost.start()
                for record in panelController.config.installedModules where record.enabled {
                    moduleRegistry.launchModule(record, socketPath: moduleHost.socketPath)
                }
            } catch {
                // Socket unavailable; skip launching out-of-process modules against a closed socket.
            }
        }
    }

    func applyConfigToServices(_ config: StageDockConfig, syncMinimizeEffect: Bool) {
        badgeMonitor.setEnabled(config.showAppBadges)
        dragShakeMonitor.setEnabled(config.shelfClipboardConfig.shakeToSummonShelf)
        shelfService.maxClipboardItems = config.shelfClipboardConfig.clipboardHistoryLimit
        shelfService.maxShelfItems = config.shelfClipboardConfig.shelfMaxItems
        shelfService.captureScreenshotsToClipboard = config.shelfClipboardConfig.captureScreenshotsToClipboard
        shelfService.persistClipboardHistory = config.shelfClipboardConfig.persistClipboardHistory
        shelfService.setMonitoringEnabled(config.shelfClipboardConfig.clipboardMonitorEnabled)
        if syncMinimizeEffect && lastSyncedMinimizeEffect != config.appearance.minimizeEffect {
            lastSyncedMinimizeEffect = config.appearance.minimizeEffect
            WindowActionsService.syncSystemMinimizeEffect(config.appearance.minimizeEffect.rawValue)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        labelBubblePanel.hide()
        lockManager.stopAll()
        shelfService.stopClipboardMonitor()
        dragShakeMonitor.stop()
        trashMonitor.stop()
        badgeMonitor.stop()
        moduleRegistry.terminateAll()
        windowGuardService.stop()
        dockPanelController?.stop()
        windowTracker.stop()
        let socketPath = moduleHost.socketPath
        Task {
            await moduleHost.stop()
        }
        try? FileManager.default.removeItem(atPath: socketPath)
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()

        let settingsItem = NSMenuItem(
            title: AppLocalization.shared.t(.stageDockSettingsEllipsis),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: AppLocalization.shared.t(.quitStageDock),
            action: #selector(quitFromShortcutOrMenu),
            keyEquivalent: "q"
        )
        quitItem.target = self
        appMenu.addItem(quitItem)
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func openConfiguredLaunchpad() {
        let mode = dockPanelController?.config.launchpadMode ?? .stageDockGrid
        if mode == .systemApps {
            let candidates = [
                "/System/Applications/Apps.app",
                "/System/Applications/Launchpad.app"
            ]
            for path in candidates where FileManager.default.fileExists(atPath: path) {
                NSWorkspace.shared.open(URL(fileURLWithPath: path))
                return
            }
        }
        overlayController?.toggleAppGrid()
    }

    private func openConfiguredSpotlight() {
        let mode = dockPanelController?.config.spotlightMode ?? .stageDockCommandPalette
        if mode == .systemSpotlight {
            let spotlightURL = URL(fileURLWithPath: "/System/Library/CoreServices/Spotlight.app")
            if FileManager.default.fileExists(atPath: spotlightURL.path) {
                NSWorkspace.shared.open(spotlightURL)
                return
            }
        }
        overlayController?.toggleCommandPalette()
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
        let l10n = AppLocalization.shared

        let isHidden = dockPanelController?.isDockHidden ?? false
        let toggleDock = NSMenuItem(
            title: l10n.t(isHidden ? .showStageDock : .hideStageDock),
            action: #selector(toggleStageDockVisibility),
            keyEquivalent: ""
        )
        toggleDock.target = self
        menu.addItem(toggleDock)

        let nativeHidden = nativeDockController.isNativeDockHidden
        let nativeDockItem = NSMenuItem(
            title: l10n.t(nativeHidden ? .restoreNativeDock : .hideNativeDock),
            action: #selector(toggleNativeDock),
            keyEquivalent: ""
        )
        nativeDockItem.target = self
        menu.addItem(nativeDockItem)

        let settingsItem = NSMenuItem(
            title: l10n.t(.stageDockSettingsEllipsis),
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        let onboardingItem = NSMenuItem(
            title: l10n.t(.setupWizardEllipsis),
            action: #selector(openOnboarding),
            keyEquivalent: ""
        )
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        menu.addItem(.separator())

        let axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        let srGranted = PermissionChecker.isScreenRecordingGranted()

        let axItem = NSMenuItem(
            title: "\(l10n.t(.accessibilityLabel)): \(l10n.t(axGranted ? .statusGranted : .statusRequiredClick))",
            action: #selector(openAccessibilitySettings),
            keyEquivalent: ""
        )
        axItem.target = self
        menu.addItem(axItem)

        let srItem = NSMenuItem(
            title: "\(l10n.t(.screenRecordingLabel)): \(l10n.t(srGranted ? .statusGranted : .statusOptionalClick))",
            action: #selector(openScreenRecordingSettings),
            keyEquivalent: ""
        )
        srItem.target = self
        menu.addItem(srItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: l10n.t(.quitStageDock), action: #selector(quitApp), keyEquivalent: "")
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
        settingsViewModel?.refreshNativeDockState()
    }

    @objc func openAccessibilitySettings() {
        _ = PermissionChecker.isAccessibilityTrusted(prompt: true)
        PermissionChecker.openPrivacySettings(.accessibility)
    }

    @objc func openScreenRecordingSettings() {
        _ = PermissionChecker.requestScreenRecording()
        PermissionChecker.openPrivacySettings(.screenRecording)
    }

    @objc private func quitFromShortcutOrMenu() {
        let fromShortcut = (NSApp.currentEvent?.type == .keyDown)
        performQuit(fromShortcut: fromShortcut)
    }

    @objc private func quitApp() {
        performQuit(fromShortcut: false)
    }

    private func performQuit(fromShortcut: Bool) {
        let protect = dockPanelController?.config.protectQuitShortcut ?? true
        if fromShortcut && protect {
            let now = Date()
            if let last = lastQuitShortcutAt, now.timeIntervalSince(last) < 1.5 {
                NSApp.terminate(nil)
            } else {
                lastQuitShortcutAt = now
                NSSound.beep()
            }
            return
        }
        NSApp.terminate(nil)
    }
}
