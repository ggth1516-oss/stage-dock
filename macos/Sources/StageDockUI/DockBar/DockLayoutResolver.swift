import AppKit
import LocalIPCKit
import StageDockCore
import StageDockModules
import StageDockSystem

public enum DockLayoutResolver {
    static func innerMagnificationHeadroom(config: StageDockConfig, iconSize: Double) -> CGFloat {
        guard config.appearance.magnificationEnabled else { return 6 }
        return max(20, ceil(CGFloat(iconSize * config.appearance.magnificationIntensity)) + 10)
    }

    static func sideMagnificationHeadroom(config: StageDockConfig, iconSize: Double) -> CGFloat {
        guard config.appearance.magnificationEnabled else { return 4 }
        return max(36, ceil(CGFloat(iconSize * config.appearance.magnificationIntensity * 2.3)))
    }

    public static func computeRestingLayout(
        config: StageDockConfig,
        displayConfig: DisplayDockConfig,
        runningApps: [TrackedApp],
        shelfCount: Int,
        trashCount: Int = 0,
        appBadges: [String: String] = [:],
        activeWorkspaceID: String? = nil,
        moduleTiles: [String: ModuleTileState],
        ephemeralTiles: [EphemeralTileEntry],
        availableLength: Double,
        isSettingsOpen: Bool,
        isSettingsActive: Bool
    ) -> DockRestingLayout {
        let isVertical = displayConfig.edge.isVertical
        let hasEdgeIndicators = LayoutEngine.hasEdgeIndicators(for: config.indicators.mode)
        let indicatorReserve: CGFloat = hasEdgeIndicators ? 8 : 0

        let rawBlocks = buildResolvedBlocks(
            config: config,
            runningApps: runningApps,
            shelfCount: shelfCount,
            trashCount: trashCount,
            appBadges: appBadges,
            activeWorkspaceID: activeWorkspaceID,
            moduleTiles: moduleTiles,
            ephemeralTiles: ephemeralTiles,
            isSettingsOpen: isSettingsOpen,
            isSettingsActive: isSettingsActive
        )

        let totalItemCount = rawBlocks.reduce(0) { $0 + $1.slots.count }
        let fixedSpacerTotal = rawBlocks.reduce(0.0) { total, block in
            guard block.isSpacer, case let .fixed(len) = block.spacerMode else { return total }
            return total + len
        }
        let flexibleSpacerCount = rawBlocks.filter {
            guard $0.isSpacer, case .flexible = $0.spacerMode else { return false }
            return true
        }.count
        let islandMainExtra = rawBlocks.reduce(0.0) { total, block in
            guard !block.isSpacer, block.island else { return total }
            return total + 18.0
        }
        let workspaceExtraWidth = rawBlocks.reduce(0.0) { total, block in
            total + block.slots.reduce(0.0) { slotTotal, slot in
                if case let .workspace(ws, _) = slot, !isVertical {
                    return slotTotal + max(0, Double(WorkspacePillView.horizontalRestingWidth(for: ws, pillConfig: config.workspacePillConfig)) - config.appearance.iconSize)
                }
                return slotTotal
            }
        }
        let blockGapCount = max(rawBlocks.count - 1, 0)
        let extraSlotGaps = rawBlocks.reduce(0.0) { total, block in
            guard !block.isSpacer, block.slots.count > 1 else { return total }
            return total + Double(block.slots.count - 1) * (block.gap - 6.0)
        }

        let initialSideHeadroom = sideMagnificationHeadroom(config: config, iconSize: config.appearance.iconSize)
        let initialTrackBudget = max(60.0, availableLength - Double(initialSideHeadroom * 2))
        let fixedExtraOverhead = fixedSpacerTotal
            + Double(flexibleSpacerCount) * 12.0
            + Double(blockGapCount) * 6.0
            + islandMainExtra
            + workspaceExtraWidth
            + extraSlotGaps

        let firstPassIconSize = LayoutEngine.effectiveIconSize(
            requestedSize: config.appearance.iconSize,
            itemCount: totalItemCount,
            fixedSpacerTotal: fixedExtraOverhead,
            spacing: 6,
            padding: config.appearance.padding,
            availableLength: initialTrackBudget,
            overflowBehavior: config.overflowBehavior
        )
        let refinedSideHeadroom = sideMagnificationHeadroom(config: config, iconSize: firstPassIconSize)
        let trackBudget = max(60.0, availableLength - Double(refinedSideHeadroom * 2))
        let iconSize = LayoutEngine.effectiveIconSize(
            requestedSize: config.appearance.iconSize,
            itemCount: totalItemCount,
            fixedSpacerTotal: fixedExtraOverhead,
            spacing: 6,
            padding: config.appearance.padding,
            availableLength: trackBudget,
            overflowBehavior: config.overflowBehavior
        )

        let pad = CGFloat(config.appearance.padding)
        let innerHeadroom = innerMagnificationHeadroom(config: config, iconSize: iconSize)
        let sideHeadroom = sideMagnificationHeadroom(config: config, iconSize: iconSize)
        let finalTrackBudget = max(60.0, availableLength - Double(sideHeadroom * 2))

        let (visibleBlocks, overflowSlots): ([ResolvedDockBlock], [ResolvedDockSlot]) = {
            guard config.overflowBehavior == .chevron, finalTrackBudget > 80 else {
                return (rawBlocks, [])
            }
            return splitChevronOverflow(
                blocks: rawBlocks,
                iconSize: iconSize,
                isVertical: isVertical,
                pillConfig: config.workspacePillConfig,
                maxTrackLength: CGFloat(finalTrackBudget) - (pad * 2) - 34
            )
        }()

        let baseGeo = computeRestingGeometry(
            blocks: visibleBlocks,
            iconSize: iconSize,
            isVertical: isVertical,
            pillConfig: config.workspacePillConfig,
            flexibleSpacerLength: 12.0,
            startOffset: 0
        )
        let flexCountVisible = visibleBlocks.filter {
            guard $0.isSpacer, case .flexible = $0.spacerMode else { return false }
            return true
        }.count

        let flexibleSpacerLength: CGFloat = {
            guard flexCountVisible > 0, finalTrackBudget > 120 else { return 12.0 }
            let targetMaxTrack = max(baseGeo.trackLength, CGFloat(finalTrackBudget) - (pad * 2))
            let extra = max(0, targetMaxTrack - baseGeo.trackLength)
            return 12.0 + floor(extra / CGFloat(flexCountVisible))
        }()

        let trackStart = sideHeadroom + pad
        let geo = computeRestingGeometry(
            blocks: visibleBlocks,
            iconSize: iconSize,
            isVertical: isVertical,
            pillConfig: config.workspacePillConfig,
            flexibleSpacerLength: flexibleSpacerLength,
            startOffset: trackStart
        )

        let rawShelfLength = geo.trackLength + (pad * 2) + (overflowSlots.isEmpty ? 0 : 28)
        let shelfMainLength: CGFloat = {
            if config.overflowBehavior == .scroll, finalTrackBudget > 60 {
                return min(rawShelfLength, CGFloat(finalTrackBudget))
            }
            return rawShelfLength
        }()
        let hasAnyIsland = visibleBlocks.contains { !$0.isSpacer && $0.island }
        let islandCrossPad: CGFloat = hasAnyIsland ? 10 : 0
        let shelfThickness = CGFloat(iconSize) + indicatorReserve + (pad * 1.6) + islandCrossPad
        let panelWidth = isVertical ? (shelfThickness + innerHeadroom + 4) : (shelfMainLength + sideHeadroom * 2)
        let panelHeight = isVertical ? (shelfMainLength + sideHeadroom * 2) : (shelfThickness + innerHeadroom + 4)

        let shelfRectInPanel: CGRect = {
            switch displayConfig.edge {
            case .bottom:
                return CGRect(x: sideHeadroom, y: 4, width: shelfMainLength, height: shelfThickness)
            case .top:
                return CGRect(x: sideHeadroom, y: panelHeight - 4 - shelfThickness, width: shelfMainLength, height: shelfThickness)
            case .left:
                return CGRect(x: 4, y: sideHeadroom, width: shelfThickness, height: shelfMainLength)
            case .right:
                return CGRect(x: panelWidth - 4 - shelfThickness, y: sideHeadroom, width: shelfThickness, height: shelfMainLength)
            }
        }()

        var slotRects: [String: CGRect] = [:]
        for (slotID, centerAxis) in geo.centers {
            let slotMainSize = geo.sizes[slotID] ?? CGFloat(iconSize)
            if isVertical {
                let y = panelHeight - centerAxis - (slotMainSize * 0.5)
                let x = displayConfig.edge == .left ? 4 + pad * 0.8 : panelWidth - 4 - pad * 0.8 - CGFloat(iconSize) - indicatorReserve
                slotRects[slotID] = CGRect(x: x, y: y, width: CGFloat(iconSize) + indicatorReserve, height: slotMainSize)
            } else {
                let x = centerAxis - (slotMainSize * 0.5)
                let y = displayConfig.edge == .top ? panelHeight - 4 - pad * 0.8 - CGFloat(iconSize) - indicatorReserve : 4 + pad * 0.8
                slotRects[slotID] = CGRect(x: x, y: y, width: slotMainSize, height: CGFloat(iconSize) + indicatorReserve)
            }
        }

        let nonSpacerBlocks = visibleBlocks.filter { !$0.isSpacer }
        let usesFloatingIslands = config.appearance.materialStyle == .liquidGlass
            && !nonSpacerBlocks.isEmpty
            && nonSpacerBlocks.allSatisfy(\.island)

        return DockRestingLayout(
            blocks: visibleBlocks,
            overflowSlots: overflowSlots,
            effectiveIconSize: iconSize,
            flexibleSpacerLength: flexibleSpacerLength,
            restingCenters: geo.centers,
            slotRectsInPanel: slotRects,
            shelfMainLength: shelfMainLength,
            shelfThickness: shelfThickness,
            shelfRectInPanel: shelfRectInPanel,
            panelSize: CGSize(width: panelWidth, height: panelHeight),
            innerHeadroom: innerHeadroom,
            sideHeadroom: sideHeadroom,
            usesFloatingIslands: usesFloatingIslands
        )
    }

    private static func buildResolvedBlocks(
        config: StageDockConfig,
        runningApps: [TrackedApp],
        shelfCount: Int,
        trashCount: Int,
        appBadges: [String: String],
        activeWorkspaceID: String?,
        moduleTiles: [String: ModuleTileState],
        ephemeralTiles: [EphemeralTileEntry],
        isSettingsOpen: Bool,
        isSettingsActive: Bool
    ) -> [ResolvedDockBlock] {
        let pinnedBundles = Set(
            config.blocks.flatMap { block -> [String] in
                guard case let .zone(zone) = block else { return [] }
                return zone.items.compactMap { item in
                    if case let .app(bundleId) = item { return bundleId }
                    return nil
                }
            }
        )
        let runningByBundle = Dictionary(uniqueKeysWithValues: runningApps.map { ($0.id, $0) })

        var blocks: [ResolvedDockBlock] = []
        var insertedSettingsSlot = false
        var seenSlotIDs: Set<String> = []

        func appendUnique(_ slot: ResolvedDockSlot, to list: inout [ResolvedDockSlot]) {
            guard seenSlotIDs.insert(slot.id).inserted else { return }
            list.append(slot)
        }

        let configuredZones = config.blocks.compactMap { block -> DockZone? in
            guard case let .zone(z) = block, !z.collapsed else { return nil }
            return z
        }
        let syntheticIsland = !configuredZones.isEmpty && configuredZones.allSatisfy(\.islandBackground)

        func systemSlots() -> [ResolvedDockSlot] {
            var list: [ResolvedDockSlot] = []
            if config.showLaunchpadButton { list.append(.systemLaunchpad) }
            if config.showSpotlightButton { list.append(.systemSpotlight) }
            return list
        }

        if config.systemButtonsPlacement == .left {
            let sys = systemSlots()
            if !sys.isEmpty {
                blocks.append(ResolvedDockBlock(id: "sys-left", zoneID: nil, isSpacer: false, spacerMode: nil, island: syntheticIsland, gap: 6, slots: sys))
            }
        }

        for block in config.blocks {
            switch block {
            case let .spacer(spacer):
                blocks.append(ResolvedDockBlock(id: "spacer-\(spacer.id)", zoneID: nil, isSpacer: true, spacerMode: spacer.mode, island: false, gap: 0, slots: []))

            case let .zone(zone) where !zone.collapsed:
                var slots: [ResolvedDockSlot] = []
                for item in zone.items {
                    switch item {
                    case let .app(bundleId):
                        let running = runningByBundle[bundleId]
                        let name = running?.name ?? appName(for: bundleId)
                        let dimmed = config.appearance.dimMinimizedApps && isAppDimmed(running)
                        appendUnique(.app(
                            bundleId: bundleId,
                            name: name,
                            windowID: nil,
                            windowTitle: nil,
                            bundleURL: running?.bundleURL,
                            isRunning: running != nil,
                            isActive: running?.isActive ?? false,
                            isDimmed: dimmed,
                            pid: running?.pid,
                            isPinned: true,
                            badgeText: config.showAppBadges ? appBadges[bundleId] : nil,
                            zoneID: zone.id
                        ), to: &slots)

                    case .runningApps:
                        for app in runningApps where !pinnedBundles.contains(app.id) {
                            let dimmed = config.appearance.dimMinimizedApps && isAppDimmed(app)
                            let badge = config.showAppBadges ? appBadges[app.id] : nil
                            if config.appearance.windowGrouping == .perWindow, !app.windows.isEmpty {
                                for win in app.windows {
                                    appendUnique(.app(
                                        bundleId: app.id,
                                        name: app.name,
                                        windowID: win.id,
                                        windowTitle: win.title.isEmpty ? app.name : win.title,
                                        bundleURL: app.bundleURL,
                                        isRunning: true,
                                        isActive: app.isActive,
                                        isDimmed: win.isMinimized && config.appearance.dimMinimizedApps,
                                        pid: app.pid,
                                        isPinned: false,
                                        badgeText: badge,
                                        zoneID: zone.id
                                    ), to: &slots)
                                }
                            } else {
                                appendUnique(.app(
                                    bundleId: app.id,
                                    name: app.name,
                                    windowID: nil,
                                    windowTitle: nil,
                                    bundleURL: app.bundleURL,
                                    isRunning: true,
                                    isActive: app.isActive,
                                    isDimmed: dimmed,
                                    pid: app.pid,
                                    isPinned: false,
                                    badgeText: badge,
                                    zoneID: zone.id
                                ), to: &slots)
                            }
                        }
                        if isSettingsOpen && !insertedSettingsSlot {
                            appendUnique(.systemSettings(isActive: isSettingsActive), to: &slots)
                            insertedSettingsSlot = true
                        }

                    case .workspaces:
                        for ws in config.workspaces {
                            appendUnique(.workspace(ws, isActive: ws.id == activeWorkspaceID), to: &slots)
                        }
                    case let .appFolder(id):
                        if let folder = config.appFolders.first(where: { $0.id == id }) {
                            appendUnique(.appFolder(folder, zoneID: zone.id), to: &slots)
                        }
                    case let .diskFolder(id):
                        if let folder = config.diskFolders.first(where: { $0.id == id }) {
                            appendUnique(.diskFolder(folder, zoneID: zone.id), to: &slots)
                        }
                    case .shelf:
                        appendUnique(.shelf(count: shelfCount, zoneID: zone.id), to: &slots)
                    case .trash:
                        appendUnique(.trash(itemCount: trashCount, zoneID: zone.id), to: &slots)
                    case let .module(id):
                        let tile = moduleTiles[id] ?? ModuleTileState(moduleId: id, iconName: "cube", activityState: .idle)
                        appendUnique(.module(tile, zoneID: zone.id), to: &slots)
                    }
                }
                if !slots.isEmpty {
                    blocks.append(ResolvedDockBlock(id: "zone-\(zone.id)", zoneID: zone.id, isSpacer: false, spacerMode: nil, island: zone.islandBackground, gap: zone.gap, slots: slots))
                }

            default:
                break
            }
        }

        if isSettingsOpen && !insertedSettingsSlot {
            blocks.append(ResolvedDockBlock(
                id: "sys-settings-zone",
                zoneID: nil,
                isSpacer: false,
                spacerMode: nil,
                island: syntheticIsland,
                gap: 6,
                slots: [.systemSettings(isActive: isSettingsActive)]
            ))
        }

        if !ephemeralTiles.isEmpty {
            let ephSlots = ephemeralTiles.map { ResolvedDockSlot.module($0.tile, zoneID: nil) }
            blocks.append(ResolvedDockBlock(id: "ephemeral-modules", zoneID: nil, isSpacer: false, spacerMode: nil, island: syntheticIsland, gap: 6, slots: ephSlots))
        }

        if config.systemButtonsPlacement == .trueCenter {
            let sys = systemSlots()
            if !sys.isEmpty {
                let blockWidths = blocks.map { estimateBlockWidth($0, iconSize: config.appearance.iconSize, pillConfig: config.workspacePillConfig) }
                let totalWidth = blockWidths.reduce(0, +)
                let halfWidth = totalWidth / 2.0
                var runningWidth: Double = 0
                var insertIndex = blocks.count
                var bestDiff = Double.greatestFiniteMagnitude
                for idx in 0...blocks.count {
                    let diff = abs(runningWidth - halfWidth)
                    if diff < bestDiff {
                        bestDiff = diff
                        insertIndex = idx
                    }
                    if idx < blocks.count {
                        runningWidth += blockWidths[idx]
                    }
                }
                blocks.insert(
                    ResolvedDockBlock(id: "sys-center", zoneID: nil, isSpacer: false, spacerMode: nil, island: syntheticIsland, gap: 6, slots: sys),
                    at: insertIndex
                )
            }
        } else if config.systemButtonsPlacement == .right {
            let sys = systemSlots()
            if !sys.isEmpty {
                blocks.append(ResolvedDockBlock(id: "sys-right", zoneID: nil, isSpacer: false, spacerMode: nil, island: syntheticIsland, gap: 6, slots: sys))
            }
        }

        return blocks
    }

    private static func estimateBlockWidth(
        _ block: ResolvedDockBlock,
        iconSize: Double,
        pillConfig: WorkspacePillConfig
    ) -> Double {
        if block.isSpacer {
            if case let .fixed(len) = block.spacerMode { return len }
            return 12
        }
        var width: Double = block.island ? 18 : 0
        for (idx, slot) in block.slots.enumerated() {
            if idx > 0 { width += block.gap }
            if case let .workspace(ws, _) = slot {
                width += Double(WorkspacePillView.horizontalRestingWidth(for: ws, pillConfig: pillConfig))
            } else {
                width += iconSize
            }
        }
        return width
    }

    private static func splitChevronOverflow(
        blocks: [ResolvedDockBlock],
        iconSize: Double,
        isVertical: Bool,
        pillConfig: WorkspacePillConfig,
        maxTrackLength: CGFloat
    ) -> ([ResolvedDockBlock], [ResolvedDockSlot]) {
        var visible: [ResolvedDockBlock] = []
        var overflow: [ResolvedDockSlot] = []
        var cursor: CGFloat = 0
        var full = false

        for (bIdx, block) in blocks.enumerated() {
            if full {
                overflow.append(contentsOf: block.slots)
                continue
            }
            if bIdx > 0 { cursor += 6 }
            if block.isSpacer {
                let len: CGFloat = {
                    if case let .fixed(v) = block.spacerMode { return CGFloat(v) }
                    return 12
                }()
                if cursor + len <= maxTrackLength {
                    visible.append(block)
                    cursor += len
                } else {
                    full = true
                }
            } else {
                var keptSlots: [ResolvedDockSlot] = []
                let islandPad: CGFloat = block.island ? 9 : 0
                cursor += islandPad
                for (sIdx, slot) in block.slots.enumerated() {
                    let gap = sIdx > 0 ? CGFloat(block.gap) : 0
                    let slotMain: CGFloat = {
                        if case let .workspace(ws, _) = slot, !isVertical {
                            return WorkspacePillView.horizontalRestingWidth(for: ws, pillConfig: pillConfig)
                        }
                        return CGFloat(iconSize)
                    }()
                    if !full && cursor + gap + slotMain <= maxTrackLength {
                        keptSlots.append(slot)
                        cursor += gap + slotMain
                    } else {
                        full = true
                        overflow.append(slot)
                    }
                }
                cursor += islandPad
                if !keptSlots.isEmpty {
                    visible.append(ResolvedDockBlock(id: block.id, zoneID: block.zoneID, isSpacer: false, spacerMode: nil, island: block.island, gap: block.gap, slots: keptSlots))
                }
            }
        }
        return (visible, overflow)
    }

    private static func computeRestingGeometry(
        blocks: [ResolvedDockBlock],
        iconSize: Double,
        isVertical: Bool,
        pillConfig: WorkspacePillConfig,
        flexibleSpacerLength: CGFloat,
        startOffset: CGFloat
    ) -> (centers: [String: CGFloat], sizes: [String: CGFloat], trackLength: CGFloat) {
        var cursor = startOffset
        var centers: [String: CGFloat] = [:]
        var sizes: [String: CGFloat] = [:]
        let blockSpacing: CGFloat = 6

        for (blockIdx, block) in blocks.enumerated() {
            if blockIdx > 0 { cursor += blockSpacing }
            if block.isSpacer {
                let len: CGFloat = {
                    if case let .fixed(v) = block.spacerMode { return CGFloat(v) }
                    return flexibleSpacerLength
                }()
                cursor += len
            } else {
                let islandMainPad: CGFloat = block.island ? 9 : 0
                cursor += islandMainPad
                for (slotIdx, slot) in block.slots.enumerated() {
                    if slotIdx > 0 { cursor += CGFloat(block.gap) }
                    let slotMainSize: CGFloat = {
                        if case let .workspace(ws, _) = slot, !isVertical {
                            return WorkspacePillView.horizontalRestingWidth(for: ws, pillConfig: pillConfig)
                        }
                        return CGFloat(iconSize)
                    }()
                    centers[slot.id] = cursor + (slotMainSize * 0.5)
                    sizes[slot.id] = slotMainSize
                    cursor += slotMainSize
                }
                cursor += islandMainPad
            }
        }

        return (centers, sizes, max(0, cursor - startOffset))
    }

    private static func isAppDimmed(_ app: TrackedApp?) -> Bool {
        guard let app else { return false }
        if app.isHidden { return true }
        return !app.windows.isEmpty && app.windows.allSatisfy(\.isMinimized)
    }

    @MainActor
    static func slotLabel(_ slot: ResolvedDockSlot) -> String {
        let l10n = AppLocalization.shared
        switch slot {
        case let .app(_, name, _, windowTitle, _, _, _, _, _, _, _, _):
            if let windowTitle, !windowTitle.isEmpty { return "\(name) — \(windowTitle)" }
            return name
        case .systemLaunchpad: return l10n.t(.launchpadApps)
        case .systemSpotlight: return l10n.t(.spotlightSearch)
        case .systemSettings: return l10n.t(.settingsWindowTitle)
        case let .workspace(ws, _): return ws.name
        case let .appFolder(folder, _): return folder.name
        case let .diskFolder(folder, _): return folder.name
        case .shelf: return l10n.t(.shelfTitle)
        case let .trash(count, _):
            return count > 0 ? l10n.tf(.trashItemsCount, count) : l10n.t(.trashTitle)
        case let .module(tile, _): return tile.subtitle ?? tile.moduleId
        }
    }

    private static func appName(for bundleId: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleId.components(separatedBy: ".").last ?? bundleId
    }
}
