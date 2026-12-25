import AppKit
import LocalIPCKit
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockModules
import StageDockSystem
import StageDockUI

extension AppDelegate {
    func showHoverLabel(text: String, slotID: String) {
        guard let panelController = dockPanelController, !popoverController.isVisible else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        labelBubblePanel.show(
            text: text,
            anchorFrame: anchor.frame,
            edge: anchor.edge,
            appearance: panelController.config.appearance
        )
    }

    func showWindowPreview(for app: TrackedApp, slotID: String? = nil, autoDismissOnHover: Bool = false) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        let appearance = panelController.config.appearance
        let animatedWindows = appearance.windowAnimationsEnabled

        let builder = { [weak self] in
            WindowPreviewPopover(
                app: app,
                appearance: appearance,
                workspaces: panelController.config.workspaces,
                windowTracker: self?.windowTracker ?? WindowTracker(),
                thumbnailService: self?.thumbnailService ?? WindowThumbnailService(),
                lockManager: self?.lockManager ?? WindowLockManager(),
                onFocusWindow: { [weak self] win in
                    self?.popoverController.close()
                    WindowActionsService.focusWindow(pid: win.pid, windowID: win.id)
                },
                onMinimizeWindow: { [weak self] win in
                    WindowActionsService.minimizeWindow(pid: win.pid, windowID: win.id)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 150_000_000)
                        await self?.windowTracker.refreshNow()
                    }
                },
                onCloseWindow: { [weak self] win in
                    WindowActionsService.closeWindow(pid: win.pid, windowID: win.id)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 150_000_000)
                        await self?.windowTracker.refreshNow()
                    }
                },
                onTileWindow: { win, action in
                    WindowActionsService.tileWindow(
                        pid: win.pid,
                        windowID: win.id,
                        displayUUID: win.displayUUID,
                        action: action,
                        animated: animatedWindows
                    )
                },
                onStashToWorkspace: { [weak self] bundleId, workspaceId in
                    self?.addAppToWorkspace(bundleId: bundleId, workspaceId: workspaceId)
                },
                onRequestScreenRecording: { [weak self] in
                    self?.openScreenRecordingSettings()
                },
                onRequestAccessibility: { [weak self] in
                    self?.openAccessibilitySettings()
                },
                onSizeInvalidated: { [weak self] in
                    self?.popoverController.refitToContent()
                }
            )
        }

        if autoDismissOnHover {
            popoverController.show(
                anchorID: "preview-\(app.id)",
                dockFrame: anchor.frame,
                edge: anchor.edge,
                autoDismissOnHoverLeave: true,
                content: builder
            )
        } else {
            popoverController.toggle(
                anchorID: "preview-\(app.id)",
                dockFrame: anchor.frame,
                edge: anchor.edge,
                autoDismissOnHoverLeave: false,
                content: builder
            )
        }
    }

    func showAppFolder(_ folder: AppFolderConfig, slotID: String? = nil) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        let appearance = panelController.config.appearance
        popoverController.toggle(
            anchorID: "appfolder-\(folder.id)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            AppFolderPopoverView(folder: folder, appearance: appearance) { [weak self] bundleId in
                self?.popoverController.close()
                WindowActionsService.activateOrLaunch(bundleId: bundleId)
            }
        }
    }

    func showDiskFolder(_ folder: DiskFolderConfig, slotID: String? = nil) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        let appearance = panelController.config.appearance
        popoverController.toggle(
            anchorID: "diskfolder-\(folder.id)",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            DiskFolderPopoverView(folder: folder, appearance: appearance) { [weak self] newMode in
                self?.updateDiskFolderMode(id: folder.id, mode: newMode)
            }
        }
    }

    func showShelfPopover(slotID: String? = nil) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        let appearance = panelController.config.appearance
        popoverController.toggle(
            anchorID: "shelf",
            dockFrame: anchor.frame,
            edge: anchor.edge
        ) {
            ShelfPopoverView(service: shelfService, appearance: appearance)
        }
    }

    func showShelfPopoverAtPoint(_ point: NSPoint) {
        guard let panelController = dockPanelController else { return }
        let appearance = panelController.config.appearance
        let screenFrame = NSScreen.screens.first(where: { $0.frame.contains(point) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let clampedX = min(max(screenFrame.minX + 40, point.x), screenFrame.maxX - 40)
        let clampedY = min(max(screenFrame.minY + 40, point.y), screenFrame.maxY - 40)
        let anchorRect = NSRect(x: clampedX - 10, y: clampedY - 10, width: 20, height: 20)
        popoverController.show(
            anchorID: "shelf-shake",
            dockFrame: anchorRect,
            edge: .bottom
        ) {
            ShelfPopoverView(service: shelfService, appearance: appearance)
        }
    }

    func showModulePopover(moduleId: String, slotID: String? = nil) {
        if let record = dockPanelController?.config.installedModules.first(where: { $0.id == moduleId }),
           record.kind == .companion
        {
            deliverCompanionAnchor(moduleId: moduleId, slotID: slotID ?? "module-\(moduleId)")
            return
        }
        if let model = moduleHost.modulePopovers[moduleId] {
            presentModulePopover(moduleId: moduleId, model: model, slotID: slotID, useToggle: true)
            return
        }
        deliverCompanionAnchor(moduleId: moduleId, slotID: slotID ?? "module-\(moduleId)")
        let l10n = AppLocalization.shared
        let fallbackModel = DeclarativePopoverModel(
            title: moduleId,
            sections: [
                PopoverSection(rows: [
                    .statusPill(label: l10n.t(.moduleActive), colorHex: "#22C55E"),
                    .text(l10n.t(.noActiveModuleView))
                ])
            ]
        )
        presentModulePopover(moduleId: moduleId, model: fallbackModel, slotID: slotID, useToggle: true)
    }

    func deliverCompanionAnchor(moduleId: String, slotID: String) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID)
        let payload = AnchorHandshakePayload(
            moduleId: moduleId,
            anchorRect: IPCRect(cgRect: anchor.frame),
            displayUUID: anchor.displayUUID,
            edge: anchor.edge.rawValue
        )
        moduleHost.sendCompanionAnchor(payload)
    }

    func presentModulePopover(moduleId: String, model: DeclarativePopoverModel, slotID: String? = nil, useToggle: Bool = false) {
        guard let panelController = dockPanelController else { return }
        let anchor = panelController.anchorForSlot(slotID: slotID ?? "module-\(moduleId)")
        let appearance = panelController.config.appearance
        if useToggle {
            popoverController.toggle(
                anchorID: "module-\(moduleId)",
                dockFrame: anchor.frame,
                edge: anchor.edge
            ) {
                DeclarativePopoverView(moduleId: moduleId, model: model, appearance: appearance, moduleHost: moduleHost)
            }
        } else {
            popoverController.show(
                anchorID: "module-\(moduleId)",
                dockFrame: anchor.frame,
                edge: anchor.edge
            ) {
                DeclarativePopoverView(moduleId: moduleId, model: model, appearance: appearance, moduleHost: moduleHost)
            }
        }
    }

    func openCustomIconEditor(for slot: ResolvedDockSlot) {
        guard let panelController = dockPanelController else { return }
        switch slot {
        case let .app(bundleId, name, _, _, bundleURL, _, _, _, _, _, _, _):
            let current = panelController.config.customAppIcons[bundleId] ?? CustomIconSpec()
            let controller = CustomIconEditorWindowController(
                title: "Icon: \(name)",
                defaultBundleId: bundleId,
                defaultFilePath: bundleURL?.path,
                initialSpec: current
            ) { [weak self] updated in
                guard let self, let panel = self.dockPanelController else { return }
                var cfg = panel.config
                if updated.kind == .default {
                    cfg.customAppIcons.removeValue(forKey: bundleId)
                } else {
                    cfg.customAppIcons[bundleId] = updated
                }
                panel.updateConfig(cfg)
                self.settingsViewModel?.config = cfg
            }
            self.iconEditorWindowController = controller
            controller.showAndFocus()

        case let .appFolder(folder, _):
            let current = folder.customIcon ?? CustomIconSpec(
                kind: folder.customImagePath != nil ? .image : .phosphor,
                glyphName: folder.glyphName,
                colorHex: folder.colorHex,
                imageFileName: folder.customImagePath
            )
            let controller = CustomIconEditorWindowController(
                title: "Folder Icon: \(folder.name)",
                initialSpec: current
            ) { [weak self] updated in
                guard let self, let panel = self.dockPanelController else { return }
                var cfg = panel.config
                if let idx = cfg.appFolders.firstIndex(where: { $0.id == folder.id }) {
                    cfg.appFolders[idx].customIcon = (updated.kind == .default) ? nil : updated
                    cfg.appFolders[idx].glyphName = updated.glyphName ?? cfg.appFolders[idx].glyphName
                    cfg.appFolders[idx].colorHex = updated.colorHex ?? cfg.appFolders[idx].colorHex
                    cfg.appFolders[idx].customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
                    panel.updateConfig(cfg)
                    self.settingsViewModel?.config = cfg
                }
            }
            self.iconEditorWindowController = controller
            controller.showAndFocus()

        case let .diskFolder(folder, _):
            let current = folder.customIcon ?? CustomIconSpec(
                kind: folder.customImagePath != nil ? .image : .default,
                glyphName: folder.glyphName,
                colorHex: folder.colorHex,
                imageFileName: folder.customImagePath
            )
            let controller = CustomIconEditorWindowController(
                title: "Folder Icon: \(folder.name)",
                defaultFilePath: folder.directoryPath,
                initialSpec: current
            ) { [weak self] updated in
                guard let self, let panel = self.dockPanelController else { return }
                var cfg = panel.config
                if let idx = cfg.diskFolders.firstIndex(where: { $0.id == folder.id }) {
                    cfg.diskFolders[idx].customIcon = (updated.kind == .default) ? nil : updated
                    cfg.diskFolders[idx].glyphName = updated.glyphName ?? cfg.diskFolders[idx].glyphName
                    cfg.diskFolders[idx].colorHex = updated.colorHex ?? cfg.diskFolders[idx].colorHex
                    cfg.diskFolders[idx].customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
                    panel.updateConfig(cfg)
                    self.settingsViewModel?.config = cfg
                }
            }
            self.iconEditorWindowController = controller
            controller.showAndFocus()

        case let .workspace(ws, _):
            let current = ws.customIcon ?? CustomIconSpec(
                kind: ws.customImagePath != nil ? .image : (ws.customIconName != nil ? .phosphor : .default),
                glyphName: ws.customIconName ?? "squares-four",
                colorHex: ws.colorHex,
                imageFileName: ws.customImagePath
            )
            let controller = CustomIconEditorWindowController(
                title: "Workspace Icon: \(ws.name)",
                initialSpec: current
            ) { [weak self] updated in
                guard let self, let panel = self.dockPanelController else { return }
                var cfg = panel.config
                if let idx = cfg.workspaces.firstIndex(where: { $0.id == ws.id }) {
                    cfg.workspaces[idx].customIcon = (updated.kind == .default) ? nil : updated
                    cfg.workspaces[idx].customIconName = (updated.kind == .phosphor) ? updated.glyphName : nil
                    cfg.workspaces[idx].colorHex = updated.colorHex ?? cfg.workspaces[idx].colorHex
                    cfg.workspaces[idx].customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
                    panel.updateConfig(cfg)
                    self.settingsViewModel?.config = cfg
                }
            }
            self.iconEditorWindowController = controller
            controller.showAndFocus()

        default:
            break
        }
    }

    @objc func openSettings() {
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
                    self?.applyConfigToServices(updated, syncMinimizeEffect: true)
                    self?.windowGuardService.refitSoon()
                    self?.settingsWindowController?.clampWindowClearOfDock()
                },
                onOpenOnboarding: { [weak self] in
                    self?.openOnboarding()
                }
            )
            self.settingsViewModel = vm
            let controller = SettingsWindowController(
                viewModel: vm,
                reservedAreasProvider: { [weak self] in
                    self?.dockPanelController?.reservedAreas() ?? []
                }
            )
            controller.onWindowStateChanged = { [weak self] isOpen, isActive in
                self?.dockPanelController?.setSettingsWindowState(isOpen: isOpen, isActive: isActive)
            }
            self.settingsWindowController = controller
        } else {
            settingsViewModel?.config = panelController.config
        }
        settingsWindowController?.showAndFocus()
        dockPanelController?.setSettingsWindowState(isOpen: true, isActive: true)
    }

    @objc func openOnboarding() {
        let snapshot = SystemDockImporter.readCurrentSystemDock()
        let currentLanguage = dockPanelController?.config.language ?? AppLocalization.shared.language
        let controller = OnboardingWindowController(
            snapshot: snapshot,
            currentLanguage: currentLanguage,
            existingConfig: dockPanelController?.config,
            currentHideNativeDock: nativeDockController.isNativeDockHidden
        ) { [weak self] result in
            guard let self else { return }
            self.dockPanelController?.updateConfig(result.config)
            try? self.configStore.save(result.config)
            self.applyConfigToServices(result.config, syncMinimizeEffect: false)
            self.settingsViewModel?.config = result.config

            if result.hideNativeDock != self.nativeDockController.isNativeDockHidden {
                if result.hideNativeDock {
                    self.nativeDockController.hideNativeDock()
                } else {
                    self.nativeDockController.restoreNativeDock()
                }
            }
            self.settingsViewModel?.refreshNativeDockState()

            do {
                if result.launchAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {}
            self.settingsViewModel?.launchAtLogin = (SMAppService.mainApp.status == .enabled)
            self.windowGuardService.refitSoon()

            if result.openSettingsAfter {
                self.openSettings()
            }
        }
        self.onboardingWindowController = controller
        controller.showAndFocus()
    }

    func togglePin(bundleId: String) {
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
        settingsViewModel?.config = cfg
    }

    func createNewZone() {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        let newZone = DockZone(id: "zone-\(UUID().uuidString.prefix(6))", name: AppLocalization.shared.t(.newZone), pinned: true, islandBackground: true, items: [])
        cfg.blocks.append(.zone(newZone))
        controller.updateConfig(cfg)
        settingsViewModel?.config = cfg
    }

    func pinExternalApp(bundleId: String, beforeBundleId: String?, zoneID: String?) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        let itemRef = DockItemRef.app(bundleId: bundleId)

        // Remove from any existing pinned zone first so moving or re-pinning avoids duplicates.
        for i in cfg.blocks.indices {
            if case var .zone(zone) = cfg.blocks[i], zone.pinned {
                if let idx = zone.items.firstIndex(of: itemRef) {
                    zone.items.remove(at: idx)
                    cfg.blocks[i] = .zone(zone)
                }
            }
        }

        let targetZoneIdx: Int? = {
            if let zoneID,
               let match = cfg.blocks.firstIndex(where: {
                   if case let .zone(z) = $0 { return z.id == zoneID && z.pinned }
                   return false
               })
            {
                return match
            }
            return cfg.blocks.firstIndex(where: {
                if case let .zone(z) = $0 { return z.pinned }
                return false
            })
        }()

        if let targetZoneIdx, case var .zone(zone) = cfg.blocks[targetZoneIdx] {
            if let beforeBundleId,
               let insertIdx = zone.items.firstIndex(of: .app(bundleId: beforeBundleId))
            {
                zone.items.insert(itemRef, at: insertIdx)
            } else {
                zone.items.append(itemRef)
            }
            cfg.blocks[targetZoneIdx] = .zone(zone)
        }

        controller.updateConfig(cfg)
        settingsViewModel?.config = cfg
    }

    func reorderPinnedItem(_ dragged: DockItemRef, before target: DockItemRef, inZoneID targetZoneID: String) {
        guard dragged != target, let controller = dockPanelController else { return }
        var cfg = controller.config
        var extracted = false

        for i in cfg.blocks.indices {
            if case var .zone(zone) = cfg.blocks[i], let idx = zone.items.firstIndex(of: dragged) {
                zone.items.remove(at: idx)
                cfg.blocks[i] = .zone(zone)
                extracted = true
                break
            }
        }
        guard extracted else { return }

        if let zoneIdx = cfg.blocks.firstIndex(where: {
            if case let .zone(z) = $0 { return z.id == targetZoneID }
            return false
        }), case var .zone(targetZone) = cfg.blocks[zoneIdx] {
            if let insertIdx = targetZone.items.firstIndex(of: target) {
                targetZone.items.insert(dragged, at: insertIdx)
            } else {
                targetZone.items.append(dragged)
            }
            cfg.blocks[zoneIdx] = .zone(targetZone)
            controller.updateConfig(cfg)
            settingsViewModel?.config = cfg
        }
    }

    func addAppToWorkspace(bundleId: String, workspaceId: String?) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if cfg.workspaces.isEmpty {
            cfg.workspaces.append(WorkspaceDefinition(id: "ws-1", name: "\(AppLocalization.shared.t(.zoneWorkspaces)) 1", appBundleIds: [bundleId]))
        } else {
            let idx = cfg.workspaces.firstIndex(where: { $0.id == workspaceId }) ?? 0
            if !cfg.workspaces[idx].appBundleIds.contains(bundleId) {
                cfg.workspaces[idx].appBundleIds.append(bundleId)
            }
        }
        controller.updateConfig(cfg)
        settingsViewModel?.config = cfg
    }

    func addAppToFolder(bundleId: String, folderId: String) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if let idx = cfg.appFolders.firstIndex(where: { $0.id == folderId }),
           !cfg.appFolders[idx].appBundleIds.contains(bundleId)
        {
            cfg.appFolders[idx].appBundleIds.append(bundleId)
            controller.updateConfig(cfg)
            settingsViewModel?.config = cfg
        }
    }

    func updateDiskFolderMode(id: String, mode: FolderDisplayMode) {
        guard let controller = dockPanelController else { return }
        var cfg = controller.config
        if let idx = cfg.diskFolders.firstIndex(where: { $0.id == id }) {
            cfg.diskFolders[idx].displayMode = mode
            controller.updateConfig(cfg)
            settingsViewModel?.config = cfg
        }
    }
}
