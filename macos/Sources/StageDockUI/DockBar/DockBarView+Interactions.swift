import AppKit
import StageDockCore
import StageDockSystem
import SwiftUI
import UniformTypeIdentifiers

extension DockBarView {
    @ViewBuilder
    func slotContextMenu(_ slot: ResolvedDockSlot) -> some View {
        let optionHeld = NSEvent.modifierFlags.contains(.option)

        switch slot {
        case let .app(bundleId, _, _, _, bundleURL, isRunning, _, _, pid, isPinned, _, _):
            Button(l10n.t(.openOrRestore)) {
                let hasWindows = !(runningApps.first(where: { $0.id == bundleId })?.windows.isEmpty ?? true)
                actions.onActivateApp(bundleId, hasWindows)
            }
            if let url = bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                Button(l10n.t(.showInFinder)) { actions.onShowInFinder(url) }
            }
            if isRunning {
                if let app = runningApps.first(where: { $0.id == bundleId }) {
                    Button(l10n.t(.previewWindowsEllipsis)) { actions.onShowWindowPreview(app, slot.id) }
                    if !app.windows.isEmpty, let toggleDefaultLock = actions.onToggleDefaultLock {
                        Button(l10n.t(.lockUnlockWindow)) {
                            toggleDefaultLock(app, displayConfig.defaultLockMode)
                        }
                    }
                }
                if let pid {
                    Button(l10n.t(.minimize)) { actions.onMinimizeApp(pid) }
                    Button(optionHeld ? l10n.t(.forceQuitApp) : l10n.t(.quitApp)) {
                        actions.onQuitApp(pid, optionHeld)
                    }
                }
            }
            Divider()
            Button(l10n.t(.editIconEllipsis)) { actions.onEditCustomIcon(slot) }
            Button(isPinned ? l10n.t(.removeFromDock) : l10n.t(.pinUnpin)) { actions.onTogglePin(bundleId) }

            if config.workspaces.count <= 1 {
                Button(l10n.t(.addToWorkspace)) {
                    actions.onAddAppToWorkspace(bundleId, config.workspaces.first?.id)
                }
            } else {
                Menu(l10n.t(.addToWorkspace)) {
                    ForEach(config.workspaces) { ws in
                        Button(ws.name) {
                            actions.onAddAppToWorkspace(bundleId, ws.id)
                        }
                    }
                }
            }

        case .appFolder:
            Button(l10n.t(.editIconEllipsis)) { actions.onEditCustomIcon(slot) }

        case let .diskFolder(folder, _):
            Button(l10n.t(.showInFinder)) { actions.onShowInFinder(URL(fileURLWithPath: folder.directoryPath)) }
            Button(l10n.t(.editIconEllipsis)) { actions.onEditCustomIcon(slot) }

        case .systemSettings:
            Button(l10n.t(.openSettings)) { actions.onOpenSettings() }

        case .trash:
            Button(l10n.t(.emptyTrash)) { actions.onEmptyTrash() }

        default:
            EmptyView()
        }
        Divider()
        Button(l10n.t(.newZone)) { actions.onCreateZone() }
        Button(l10n.t(.stageDockSettingsEllipsis)) { actions.onOpenSettings() }
        Button(l10n.t(.quitStageDock)) { actions.onQuitStageDock() }
    }

    func handleTap(_ slot: ResolvedDockSlot) {
        switch slot {
        case let .app(bundleId, _, windowID, _, _, isRunning, isActive, _, pid, _, _, _):
            if let windowID, let pid {
                actions.onActivateWindow(pid, windowID)
            } else if isActive && config.appearance.clickToMinimize, let pid {
                WindowActionsService.hideApp(pid: pid)
            } else if isRunning, let app = runningApps.first(where: { $0.id == bundleId }), app.windows.count > 1 {
                actions.onShowWindowPreview(app, slot.id)
            } else {
                let hasWindows = !(runningApps.first(where: { $0.id == bundleId })?.windows.isEmpty ?? true)
                actions.onActivateApp(bundleId, hasWindows)
            }
        case .systemLaunchpad: actions.onLaunchpad()
        case .systemSpotlight: actions.onSpotlight()
        case .systemSettings: actions.onOpenSettings()
        case let .workspace(ws, _): actions.onActivateWorkspace(ws)
        case let .appFolder(folder, _): actions.onOpenAppFolder(folder, slot.id)
        case let .diskFolder(folder, _): actions.onOpenDiskFolder(folder, slot.id)
        case .shelf: actions.onOpenShelf(slot.id)
        case .trash:
            if let trashURL = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(trashURL)
            }
        case let .module(tile, _): actions.onOpenModule(tile.moduleId, slot.id)
        }
    }

    func handleHoverIntent(for slot: ResolvedDockSlot, hovering: Bool) -> Task<Void, Never>? {
        guard hovering else { return nil }
        switch slot {
        case let .app(bundleId, _, _, _, _, isRunning, _, _, _, _, _, _) where isRunning:
            if config.appearance.showWindowPreviewOnHover,
               let app = runningApps.first(where: { $0.id == bundleId }),
               !app.windows.isEmpty
            {
                let delayNs = UInt64(min(600, max(80, config.appearance.windowPreviewDelayMs))) * 1_000_000
                return Task { @MainActor in
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard !Task.isCancelled else { return }
                    if let hoverHandler = actions.onHoverWindowPreview {
                        hoverHandler(app, slot.id)
                    } else {
                        actions.onShowWindowPreview(app, slot.id)
                    }
                }
            }
            guard config.appearance.showHoverLabels else { return nil }
            let title = Self.slotLabel(slot)
            return Task { @MainActor in
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled else { return }
                actions.onShowHoverLabel(title, slot.id)
            }
        case let .diskFolder(folder, _) where config.shelfClipboardConfig.openFoldersOnHover:
            let delayNs = UInt64(max(60, config.shelfClipboardConfig.hoverIntentDelayMs)) * 1_000_000
            return Task { @MainActor in
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                actions.onOpenDiskFolder(folder, slot.id)
            }
        case let .appFolder(folder, _) where config.shelfClipboardConfig.openFoldersOnHover:
            let delayNs = UInt64(max(60, config.shelfClipboardConfig.hoverIntentDelayMs)) * 1_000_000
            return Task { @MainActor in
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                actions.onOpenAppFolder(folder, slot.id)
            }
        default:
            guard config.appearance.showHoverLabels else { return nil }
            let title = Self.slotLabel(slot)
            return Task { @MainActor in
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled else { return }
                actions.onShowHoverLabel(title, slot.id)
            }
        }
    }

    func handleSlotDrop(slot: ResolvedDockSlot, providers: [NSItemProvider]) -> Bool {
        // 1. Internal reorder / AppFolder drop payloads
        let textProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.text.identifier) }
        if !textProviders.isEmpty {
            for provider in textProviders {
                provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                    let payload: String? = {
                        if let s = item as? String { return s }
                        if let d = item as? Data { return String(data: d, encoding: .utf8) }
                        return nil
                    }()
                    guard let payload else { return }

                    if case let .appFolder(folder, _) = slot,
                       let bundleId = Self.extractDraggedBundleId(from: payload)
                    {
                        Task { @MainActor in actions.onAddAppToFolder(bundleId, folder.id) }
                        return
                    }

                    if let zoneID = slot.zoneID,
                       let targetRef = slot.itemRef,
                       let draggedRef = Self.extractDraggedItemRef(from: payload),
                       draggedRef != targetRef
                    {
                        Task { @MainActor in
                            actions.onReorderPinnedItem(draggedRef, targetRef, zoneID)
                        }
                    } else if let draggedBundleId = Self.extractDraggedBundleId(from: payload) {
                        let targetBundle: String? = {
                            if case let .app(bid, _, _, _, _, _, _, _, _, isPinned, _, _) = slot, isPinned {
                                return bid
                            }
                            return nil
                        }()
                        let zoneID = slot.zoneID
                        Task { @MainActor in
                            actions.onPinExternalApp(draggedBundleId, targetBundle, zoneID)
                        }
                    }
                }
            }
            return true
        }

        // 2. External fileURL drops (Finder apps to pin, files onto app to open, files onto Shelf or Trash)
        switch slot {
        case let .app(bundleId, _, _, _, _, _, _, _, _, isPinned, _, zoneID):
            let targetSlotBundle = isPinned ? bundleId : nil
            loadFileURLs(from: providers) { urls in
                var regularFiles: [URL] = []
                for url in urls {
                    if url.pathExtension.lowercased() == "app",
                       let droppedBundle = Bundle(url: url)?.bundleIdentifier
                    {
                        actions.onPinExternalApp(droppedBundle, targetSlotBundle, zoneID)
                    } else {
                        regularFiles.append(url)
                    }
                }
                if !regularFiles.isEmpty {
                    actions.onOpenFilesWithApp(regularFiles, bundleId)
                }
            }
            return true

        case let .appFolder(folder, _):
            loadFileURLs(from: providers) { urls in
                for url in urls where url.pathExtension.lowercased() == "app" {
                    if let bid = Bundle(url: url)?.bundleIdentifier {
                        actions.onAddAppToFolder(bid, folder.id)
                    }
                }
            }
            return true

        case .shelf:
            loadFileURLs(from: providers) { urls in actions.onDropFilesToShelf(urls) }
            return true

        case .trash:
            loadFileURLs(from: providers) { urls in actions.onTrashFiles(urls) }
            return true

        default:
            return false
        }
    }

    private nonisolated static func extractDraggedBundleId(from payload: String) -> String? {
        if payload.hasPrefix("app:") {
            let body = payload.dropFirst(4)
            return body.split(separator: "|", maxSplits: 1).first.map(String.init)
        }
        return nil
    }

    private nonisolated static func extractDraggedItemRef(from payload: String) -> DockItemRef? {
        let jsonPart: String?
        if let range = payload.range(of: "|ref:") {
            jsonPart = String(payload[range.upperBound...])
        } else if payload.hasPrefix("ref:") {
            jsonPart = String(payload.dropFirst(4))
        } else {
            jsonPart = nil
        }
        guard let jsonPart, let data = jsonPart.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(DockItemRef.self, from: data)
    }

    private func loadFileURLs(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
        let matching = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !matching.isEmpty else { return }
        let collector = URLDropCollector()
        let group = DispatchGroup()
        for provider in matching {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                guard let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                collector.append(url)
            }
        }
        group.notify(queue: .main) {
            let collected = collector.snapshot()
            guard !collected.isEmpty else { return }
            Task { @MainActor in completion(collected) }
        }
    }
}

private final class URLDropCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    func append(_ url: URL) { lock.withLock { urls.append(url) } }
    func snapshot() -> [URL] { lock.withLock { urls } }
}
