import AppKit
import LocalIPCKit
import PhosphorSwift
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI
import UniformTypeIdentifiers

/// Represents a resolved renderable slot in the dock bar.
public enum ResolvedDockSlot: Identifiable {
    case app(bundleId: String, name: String, icon: NSImage?, isRunning: Bool, isActive: Bool, isDimmed: Bool, pid: pid_t?, isPinned: Bool)
    case systemLaunchpad
    case systemSpotlight
    case workspace(WorkspaceDefinition)
    case appFolder(AppFolderConfig)
    case diskFolder(DiskFolderConfig)
    case shelf(count: Int)
    case trash
    case module(ModuleTileState)

    public var id: String {
        switch self {
        case let .app(bundleId, _, _, _, _, _, _, _): "app-\(bundleId)"
        case .systemLaunchpad: "sys-launchpad"
        case .systemSpotlight: "sys-spotlight"
        case let .workspace(ws): "ws-\(ws.id)"
        case let .appFolder(folder): "app-folder-\(folder.id)"
        case let .diskFolder(folder): "disk-folder-\(folder.id)"
        case .shelf: "item-shelf"
        case .trash: "item-trash"
        case let .module(tile): "module-\(tile.moduleId)"
        }
    }
}

public struct DockBarActions {
    public var onActivateApp: (String) -> Void
    public var onMinimizeApp: (pid_t) -> Void
    public var onQuitApp: (pid_t) -> Void
    public var onTogglePin: (String) -> Void
    public var onCreateZone: () -> Void
    public var onOpenSettings: () -> Void
    public var onQuitStageDock: () -> Void
    public var onLaunchpad: () -> Void
    public var onSpotlight: () -> Void
    public var onShowWindowPreview: (TrackedApp) -> Void
    public var onActivateWorkspace: (WorkspaceDefinition) -> Void
    public var onAddAppToWorkspace: (String) -> Void
    public var onOpenAppFolder: (AppFolderConfig) -> Void
    public var onOpenDiskFolder: (DiskFolderConfig) -> Void
    public var onAddAppToFolder: (String, String) -> Void
    public var onOpenShelf: () -> Void
    public var onDropFilesToShelf: ([URL]) -> Void
    public var onTrashFiles: ([URL]) -> Void
    public var onEmptyTrash: () -> Void
    public var onOpenModule: (String) -> Void

    public init(
        onActivateApp: @escaping (String) -> Void,
        onMinimizeApp: @escaping (pid_t) -> Void,
        onQuitApp: @escaping (pid_t) -> Void,
        onTogglePin: @escaping (String) -> Void,
        onCreateZone: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuitStageDock: @escaping () -> Void,
        onLaunchpad: @escaping () -> Void,
        onSpotlight: @escaping () -> Void,
        onShowWindowPreview: @escaping (TrackedApp) -> Void = { _ in },
        onActivateWorkspace: @escaping (WorkspaceDefinition) -> Void = { _ in },
        onAddAppToWorkspace: @escaping (String) -> Void = { _ in },
        onOpenAppFolder: @escaping (AppFolderConfig) -> Void = { _ in },
        onOpenDiskFolder: @escaping (DiskFolderConfig) -> Void = { _ in },
        onAddAppToFolder: @escaping (String, String) -> Void = { _, _ in },
        onOpenShelf: @escaping () -> Void = {},
        onDropFilesToShelf: @escaping ([URL]) -> Void = { _ in },
        onTrashFiles: @escaping ([URL]) -> Void = { _ in },
        onEmptyTrash: @escaping () -> Void = {},
        onOpenModule: @escaping (String) -> Void = { _ in }
    ) {
        self.onActivateApp = onActivateApp
        self.onMinimizeApp = onMinimizeApp
        self.onQuitApp = onQuitApp
        self.onTogglePin = onTogglePin
        self.onCreateZone = onCreateZone
        self.onOpenSettings = onOpenSettings
        self.onQuitStageDock = onQuitStageDock
        self.onLaunchpad = onLaunchpad
        self.onSpotlight = onSpotlight
        self.onShowWindowPreview = onShowWindowPreview
        self.onActivateWorkspace = onActivateWorkspace
        self.onAddAppToWorkspace = onAddAppToWorkspace
        self.onOpenAppFolder = onOpenAppFolder
        self.onOpenDiskFolder = onOpenDiskFolder
        self.onAddAppToFolder = onAddAppToFolder
        self.onOpenShelf = onOpenShelf
        self.onDropFilesToShelf = onDropFilesToShelf
        self.onTrashFiles = onTrashFiles
        self.onEmptyTrash = onEmptyTrash
        self.onOpenModule = onOpenModule
    }
}

public struct DockBarView: View {
    public let config: StageDockConfig
    public let displayConfig: DisplayDockConfig
    public let runningApps: [TrackedApp]
    public let shelfCount: Int
    public let moduleTiles: [String: ModuleTileState]
    public let ephemeralTiles: [EphemeralTileEntry]
    public let availableLength: Double
    public let actions: DockBarActions

    @State private var cursorCoordinate: CGFloat?
    @State private var hoveredSlotID: String?
    @State private var showOverflowPopover = false
    @State private var folderHoverTask: Task<Void, Never>?

    public init(
        config: StageDockConfig,
        displayConfig: DisplayDockConfig,
        runningApps: [TrackedApp],
        shelfCount: Int = 0,
        moduleTiles: [String: ModuleTileState] = [:],
        ephemeralTiles: [EphemeralTileEntry] = [],
        availableLength: Double,
        actions: DockBarActions
    ) {
        self.config = config
        self.displayConfig = displayConfig
        self.runningApps = runningApps
        self.shelfCount = shelfCount
        self.moduleTiles = moduleTiles
        self.ephemeralTiles = ephemeralTiles
        self.availableLength = availableLength
        self.actions = actions
    }

    private var isVertical: Bool {
        displayConfig.edge.isVertical
    }

    private var hasEdgeIndicators: Bool {
        LayoutEngine.hasEdgeIndicators(for: config.indicators.mode)
    }

    private var indicatorReserve: CGFloat {
        hasEdgeIndicators ? 10 : 0
    }

    private var resolvedBlocks: [(id: String, isSpacer: Bool, spacerMode: SpacerMode?, island: Bool, gap: Double, slots: [ResolvedDockSlot])] {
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

        var blocks: [(id: String, isSpacer: Bool, spacerMode: SpacerMode?, island: Bool, gap: Double, slots: [ResolvedDockSlot])] = []

        func systemSlots() -> [ResolvedDockSlot] {
            var list: [ResolvedDockSlot] = []
            if config.showLaunchpadButton { list.append(.systemLaunchpad) }
            if config.showSpotlightButton { list.append(.systemSpotlight) }
            return list
        }

        if config.systemButtonsPlacement == .left {
            let sys = systemSlots()
            if !sys.isEmpty {
                blocks.append((id: "sys-left", isSpacer: false, spacerMode: nil, island: false, gap: 6, slots: sys))
            }
        }

        for block in config.blocks {
            switch block {
            case let .spacer(spacer):
                blocks.append((id: "spacer-\(spacer.id)", isSpacer: true, spacerMode: spacer.mode, island: false, gap: 0, slots: []))
            case let .zone(zone) where !zone.collapsed:
                var slots: [ResolvedDockSlot] = []
                for item in zone.items {
                    switch item {
                    case let .app(bundleId):
                        let running = runningByBundle[bundleId]
                        let icon = iconForApp(bundleId: bundleId, bundleURL: running?.bundleURL)
                        let name = running?.name ?? appName(for: bundleId)
                        let dimmed = config.appearance.dimMinimizedApps && isAppDimmed(running)
                        slots.append(.app(
                            bundleId: bundleId,
                            name: name,
                            icon: icon,
                            isRunning: running != nil,
                            isActive: running?.isActive ?? false,
                            isDimmed: dimmed,
                            pid: running?.pid,
                            isPinned: true
                        ))
                    case .runningApps:
                        for app in runningApps where !pinnedBundles.contains(app.id) {
                            let icon = iconForApp(bundleId: app.id, bundleURL: app.bundleURL)
                            let dimmed = config.appearance.dimMinimizedApps && isAppDimmed(app)
                            slots.append(.app(
                                bundleId: app.id,
                                name: app.name,
                                icon: icon,
                                isRunning: true,
                                isActive: app.isActive,
                                isDimmed: dimmed,
                                pid: app.pid,
                                isPinned: false
                            ))
                        }
                    case .workspaces:
                        for ws in config.workspaces {
                            slots.append(.workspace(ws))
                        }
                    case let .appFolder(id):
                        if let folder = config.appFolders.first(where: { $0.id == id }) {
                            slots.append(.appFolder(folder))
                        }
                    case let .diskFolder(id):
                        if let folder = config.diskFolders.first(where: { $0.id == id }) {
                            slots.append(.diskFolder(folder))
                        }
                    case .shelf:
                        slots.append(.shelf(count: shelfCount))
                    case .trash:
                        slots.append(.trash)
                    case let .module(id):
                        let tile = moduleTiles[id] ?? ModuleTileState(moduleId: id, iconName: "cube", activityState: .idle)
                        slots.append(.module(tile))
                    }
                }
                if !slots.isEmpty {
                    blocks.append((id: "zone-\(zone.id)", isSpacer: false, spacerMode: nil, island: zone.islandBackground, gap: zone.gap, slots: slots))
                }
            default:
                break
            }
        }

        if !ephemeralTiles.isEmpty {
            let ephSlots = ephemeralTiles.map { ResolvedDockSlot.module($0.tile) }
            blocks.append((id: "ephemeral-modules", isSpacer: false, spacerMode: nil, island: true, gap: 6, slots: ephSlots))
        }

        if config.systemButtonsPlacement == .trueCenter {
            let sys = systemSlots()
            if !sys.isEmpty {
                let mid = blocks.count / 2
                blocks.insert((id: "sys-center", isSpacer: false, spacerMode: nil, island: false, gap: 6, slots: sys), at: mid)
            }
        } else if config.systemButtonsPlacement == .right {
            let sys = systemSlots()
            if !sys.isEmpty {
                blocks.append((id: "sys-right", isSpacer: false, spacerMode: nil, island: false, gap: 6, slots: sys))
            }
        }

        return blocks
    }

    private var totalItemCount: Int {
        resolvedBlocks.reduce(0) { $0 + $1.slots.count }
    }

    private var fixedSpacerTotal: Double {
        resolvedBlocks.reduce(0.0) { total, block in
            guard block.isSpacer, case let .fixed(len) = block.spacerMode else { return total }
            return total + len
        }
    }

    private var effectiveIconSize: Double {
        LayoutEngine.effectiveIconSize(
            requestedSize: config.appearance.iconSize,
            itemCount: totalItemCount,
            fixedSpacerTotal: fixedSpacerTotal,
            spacing: 6,
            padding: config.appearance.padding,
            availableLength: availableLength,
            overflowBehavior: config.overflowBehavior
        )
    }

    public var body: some View {
        let iconSize = effectiveIconSize
        let pad = CGFloat(config.appearance.padding)

        ZStack {
            dockBackgroundLayer
                .padding(.top, displayConfig.edge == .bottom ? 18 : 4)
                .padding(.bottom, displayConfig.edge == .top ? 18 : 4)
                .padding(.leading, displayConfig.edge == .right ? 18 : 4)
                .padding(.trailing, displayConfig.edge == .left ? 18 : 4)

            overflowWrappedTrack(iconSize: iconSize, padding: pad)
                .padding(.top, displayConfig.edge == .bottom ? 18 : 4)
                .padding(.bottom, displayConfig.edge == .top ? 18 : 4)
                .padding(.leading, displayConfig.edge == .right ? 18 : 4)
                .padding(.trailing, displayConfig.edge == .left ? 18 : 4)
        }
        .contextMenu {
            Button("Nowa strefa") { actions.onCreateZone() }
            Divider()
            Button("Ustawienia StageDock...") { actions.onOpenSettings() }
            Button("Zakończ StageDock") { actions.onQuitStageDock() }
        }
    }

    @ViewBuilder
    private func overflowWrappedTrack(iconSize: Double, padding: CGFloat) -> some View {
        let track = dockTrack(iconSize: iconSize)
            .padding(.horizontal, isVertical ? padding * 0.8 : padding)
            .padding(.vertical, isVertical ? padding : padding * 0.8)

        switch config.overflowBehavior {
        case .autoShrink:
            track
        case .scroll:
            ScrollView(isVertical ? .vertical : .horizontal, showsIndicators: false) {
                track
            }
            .frame(
                maxWidth: isVertical ? nil : CGFloat(availableLength),
                maxHeight: isVertical ? CGFloat(availableLength) : nil
            )
        case .chevron:
            HStack(spacing: 4) {
                track
                    .frame(
                        maxWidth: isVertical ? nil : CGFloat(availableLength) - 32,
                        maxHeight: isVertical ? CGFloat(availableLength) - 32 : nil
                    )
                    .clipped()
                Button {
                    showOverflowPopover.toggle()
                } label: {
                    Ph.caretRight.regular
                        .frame(width: 16, height: 16)
                        .foregroundStyle(foregroundContrastColor)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showOverflowPopover) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ukryte elementy").font(.headline)
                        ForEach(resolvedBlocks.flatMap(\.slots)) { slot in
                            Text(slotLabel(slot)).font(.caption)
                        }
                    }
                    .padding(12)
                }
            }
        }
    }

    @ViewBuilder
    private func dockTrack(iconSize: Double) -> some View {
        let layout = isVertical
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 6))

        layout {
            ForEach(resolvedBlocks, id: \.id) { block in
                if block.isSpacer {
                    switch block.spacerMode {
                    case .flexible:
                        Spacer(minLength: 8)
                    case let .fixed(len):
                        Color.clear.frame(width: isVertical ? 1 : CGFloat(len), height: isVertical ? CGFloat(len) : 1)
                    case .none:
                        EmptyView()
                    }
                } else {
                    zoneView(slots: block.slots, gap: block.gap, island: block.island, iconSize: iconSize)
                }
            }
        }
        .onContinuousHover { phase in
            switch phase {
            case let .active(location):
                cursorCoordinate = isVertical ? location.y : location.x
            case .ended:
                cursorCoordinate = nil
            }
        }
    }

    @ViewBuilder
    private func zoneView(slots: [ResolvedDockSlot], gap: Double, island: Bool, iconSize: Double) -> some View {
        let stack = isVertical
            ? AnyLayout(VStackLayout(spacing: CGFloat(gap)))
            : AnyLayout(HStackLayout(spacing: CGFloat(gap)))

        stack {
            ForEach(slots) { slot in
                if case let .workspace(ws) = slot {
                    WorkspacePillView(
                        workspace: ws,
                        pillConfig: config.workspacePillConfig,
                        height: CGFloat(iconSize),
                        onActivateWorkspace: { actions.onActivateWorkspace(ws) },
                        onFocusApp: { bundleId in actions.onActivateApp(bundleId) }
                    )
                } else {
                    slotView(slot, baseSize: iconSize)
                }
            }
        }
        .padding(.horizontal, island ? 8 : 0)
        .padding(.vertical, island ? 4 : 0)
        .background {
            if island {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(foregroundContrastColor.opacity(0.08))
            }
        }
    }

    @ViewBuilder
    private func slotView(_ slot: ResolvedDockSlot, baseSize: Double) -> some View {
        let isHovered = hoveredSlotID == slot.id
        let isActive = slotIsActive(slot)
        let isRunning = slotIsRunning(slot)
        let isDimmed = slotIsDimmed(slot)

        GeometryReader { geo in
            let frame = geo.frame(in: .named("dock-track"))
            let centerCoord = isVertical ? frame.midY : frame.midX
            let distance = cursorCoordinate.map { abs(Double($0 - centerCoord)) } ?? .infinity
            let scale = LayoutEngine.magnificationScale(
                distanceFromCursor: distance,
                maxRadius: baseSize * 2.4,
                intensity: config.appearance.magnificationIntensity,
                enabled: config.appearance.magnificationEnabled && cursorCoordinate != nil
            )
            let liftOffset: CGFloat = (isActive && config.indicators.activeAppHighlight == .lift) ? -3 : 0

            VStack(spacing: hasEdgeIndicators ? 3 : 0) {
                if displayConfig.edge == .top && hasEdgeIndicators {
                    edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: baseSize)
                }

                ZStack(alignment: .topTrailing) {
                    if config.indicators.mode == .windowsBackground && isRunning {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(foregroundContrastColor.opacity(isActive ? 0.22 : 0.10))
                    }

                    activeHighlightBackground(isActive: isActive)

                    slotIconView(slot, size: baseSize, isHovered: isHovered)
                        .opacity(isDimmed ? 0.55 : 1.0)

                    badgeOverlay(for: slot)
                }
                .frame(width: baseSize, height: baseSize)
                .scaleEffect(scale)
                .offset(y: liftOffset)
                .animation(.spring(response: 0.18, dampingFraction: 0.72), value: scale)

                if displayConfig.edge != .top && hasEdgeIndicators {
                    edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: baseSize)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(
            width: isVertical ? CGFloat(baseSize) + indicatorReserve : CGFloat(baseSize),
            height: isVertical ? CGFloat(baseSize) : CGFloat(baseSize) + indicatorReserve
        )
        .onHover { hovering in
            hoveredSlotID = hovering ? slot.id : (hoveredSlotID == slot.id ? nil : hoveredSlotID)
            handleHoverIntent(for: slot, hovering: hovering)
        }
        .onTapGesture {
            handleTap(slot)
        }
        .onDrag {
            if case let .app(bundleId, _, _, _, _, _, _, _) = slot {
                return NSItemProvider(object: "app:\(bundleId)" as NSString)
            }
            return NSItemProvider()
        }
        .onDrop(of: [.fileURL, .text], isTargeted: nil) { providers in
            handleSlotDrop(slot: slot, providers: providers)
        }
        .help(slotLabel(slot))
        .contextMenu {
            slotContextMenu(slot)
        }
    }

    @ViewBuilder
    private func badgeOverlay(for slot: ResolvedDockSlot) -> some View {
        switch slot {
        case let .shelf(count) where count > 0:
            Text("\(count)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.accentColor, in: Capsule())
                .offset(x: 3, y: -3)
        case let .module(tile) where tile.badgeText != nil && !(tile.badgeText ?? "").isEmpty:
            Text(tile.badgeText ?? "")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color(hex: tile.badgeColorHex ?? "#EF4444"), in: Capsule())
                .offset(x: 3, y: -3)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func slotIconView(_ slot: ResolvedDockSlot, size: Double, isHovered: Bool) -> some View {
        let shouldDesaturate = config.appearance.monochromeMode && !(config.appearance.monochromeColorOnHover && isHovered)

        Group {
            switch slot {
            case let .app(_, _, icon, _, _, _, _, _):
                if let icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                } else {
                    Ph.appWindow.regular.resizable().aspectRatio(contentMode: .fit).padding(6).foregroundStyle(foregroundContrastColor)
                }
            case .systemLaunchpad:
                Ph.squaresFour.regular.resizable().aspectRatio(contentMode: .fit).padding(7).foregroundStyle(foregroundContrastColor)
            case .systemSpotlight:
                Ph.magnifyingGlass.regular.resizable().aspectRatio(contentMode: .fit).padding(7).foregroundStyle(foregroundContrastColor)
            case .workspace:
                EmptyView()
            case let .appFolder(folder):
                folderIconView(colorHex: folder.colorHex, customImagePath: folder.customImagePath, isDisk: false)
            case let .diskFolder(folder):
                folderIconView(colorHex: folder.colorHex, customImagePath: folder.customImagePath, isDisk: true)
            case .shelf:
                Ph.tray.regular.resizable().aspectRatio(contentMode: .fit).padding(7).foregroundStyle(foregroundContrastColor)
            case .trash:
                Ph.trash.regular.resizable().aspectRatio(contentMode: .fit).padding(7).foregroundStyle(foregroundContrastColor)
            case let .module(tile):
                if let path = tile.iconPath, let img = NSImage(contentsOfFile: path) {
                    Image(nsImage: img).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Ph.cube.regular.resizable().aspectRatio(contentMode: .fit).padding(7).foregroundStyle(foregroundContrastColor)
                }
            }
        }
        .saturation(shouldDesaturate ? 0.0 : 1.0)
    }

    @ViewBuilder
    private func folderIconView(colorHex: String, customImagePath: String?, isDisk: Bool) -> some View {
        if let customImagePath, let img = NSImage(contentsOfFile: customImagePath) {
            Image(nsImage: img).resizable().aspectRatio(contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(hex: colorHex).opacity(0.24))
                if isDisk {
                    Ph.folderOpen.regular.resizable().aspectRatio(contentMode: .fit).padding(8).foregroundStyle(Color(hex: colorHex))
                } else {
                    Ph.squaresFour.regular.resizable().aspectRatio(contentMode: .fit).padding(8).foregroundStyle(Color(hex: colorHex))
                }
            }
        }
    }

    @ViewBuilder
    private func edgeIndicatorView(isRunning: Bool, isActive: Bool, size: Double) -> some View {
        switch config.indicators.mode {
        case .dots:
            Circle()
                .fill(isActive ? Color.accentColor : foregroundContrastColor.opacity(0.85))
                .frame(width: 4, height: 4)
                .opacity(isRunning ? 1 : 0)
        case .pills:
            Capsule()
                .fill(isActive ? Color.accentColor : foregroundContrastColor.opacity(0.85))
                .frame(width: isActive ? 14 : 8, height: 3.5)
                .opacity(isRunning ? 1 : 0)
        case .underline:
            RoundedRectangle(cornerRadius: 1)
                .fill(isActive ? Color.accentColor : foregroundContrastColor.opacity(0.7))
                .frame(width: size * 0.55, height: 2.5)
                .opacity(isRunning ? 1 : 0)
        case .windowsBackground, .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private func activeHighlightBackground(isActive: Bool) -> some View {
        if isActive {
            switch config.indicators.activeAppHighlight {
            case .none, .lift:
                EmptyView()
            case .pill:
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(foregroundContrastColor.opacity(0.14))
            case .border:
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 1.5)
            case .glow:
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.accentColor.opacity(0.18))
                    .shadow(color: Color.accentColor.opacity(0.55), radius: 6)
            }
        }
    }

    @ViewBuilder
    private var dockBackgroundLayer: some View {
        let radius = CGFloat(config.appearance.cornerRadius)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        switch config.appearance.materialStyle {
        case .liquidGlass:
            VisualEffectGlassView()
                .opacity(config.appearance.opacity)
                .clipShape(shape)
                .overlay(shape.strokeBorder(foregroundContrastColor.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 4)
        case .solid:
            shape
                .fill(Color(hex: config.appearance.barColorHex).opacity(config.appearance.opacity))
                .overlay(shape.strokeBorder(foregroundContrastColor.opacity(0.14), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 4)
        case .oled:
            shape
                .fill(Color.black.opacity(max(0.92, config.appearance.opacity)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
        }
    }

    private var foregroundContrastColor: Color {
        guard config.appearance.autoContrast else { return .white }
        switch config.appearance.materialStyle {
        case .oled: return .white
        case .solid: return LayoutEngine.isLightBackground(hex: config.appearance.barColorHex) ? .black : .white
        case .liquidGlass: return .primary
        }
    }

    @ViewBuilder
    private func slotContextMenu(_ slot: ResolvedDockSlot) -> some View {
        switch slot {
        case let .app(bundleId, _, _, isRunning, _, _, pid, _):
            Button("Otwórz / Przywróć") { actions.onActivateApp(bundleId) }
            if isRunning {
                if let app = runningApps.first(where: { $0.id == bundleId }) {
                    Button("Podgląd okien...") { actions.onShowWindowPreview(app) }
                }
                if let pid {
                    Button("Minimalizuj") { actions.onMinimizeApp(pid) }
                    Button("Zakończ") { actions.onQuitApp(pid) }
                }
            }
            Divider()
            Button("Przypnij / Odepnij") { actions.onTogglePin(bundleId) }
            Button("Dodaj do Wspólnego Widoku") { actions.onAddAppToWorkspace(bundleId) }
        case .trash:
            Button("Opróżnij Kosz") { actions.onEmptyTrash() }
        default:
            EmptyView()
        }
        Divider()
        Button("Nowa strefa") { actions.onCreateZone() }
        Button("Ustawienia StageDock...") { actions.onOpenSettings() }
        Button("Zakończ StageDock") { actions.onQuitStageDock() }
    }

    // MARK: - Interactions & Helpers

    private func handleTap(_ slot: ResolvedDockSlot) {
        switch slot {
        case let .app(bundleId, _, _, isRunning, isActive, _, pid, _):
            if isActive && config.appearance.clickToMinimize, let pid {
                WindowActionsService.hideApp(pid: pid)
            } else if isRunning, let app = runningApps.first(where: { $0.id == bundleId }), app.windows.count > 1 {
                actions.onShowWindowPreview(app)
            } else {
                actions.onActivateApp(bundleId)
            }
        case .systemLaunchpad:
            actions.onLaunchpad()
        case .systemSpotlight:
            actions.onSpotlight()
        case let .workspace(ws):
            actions.onActivateWorkspace(ws)
        case let .appFolder(folder):
            actions.onOpenAppFolder(folder)
        case let .diskFolder(folder):
            actions.onOpenDiskFolder(folder)
        case .shelf:
            actions.onOpenShelf()
        case .trash:
            if let trashURL = FileManager.default.urls(for: .trashDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(trashURL)
            }
        case let .module(tile):
            actions.onOpenModule(tile.moduleId)
        }
    }

    private func handleHoverIntent(for slot: ResolvedDockSlot, hovering: Bool) {
        folderHoverTask?.cancel()
        guard hovering else { return }

        switch slot {
        case let .app(bundleId, _, _, isRunning, _, _, _, _) where isRunning:
            if let app = runningApps.first(where: { $0.id == bundleId }), !app.windows.isEmpty {
                folderHoverTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 220_000_000)
                    guard !Task.isCancelled else { return }
                    actions.onShowWindowPreview(app)
                }
            }
        case let .diskFolder(folder) where config.shelfClipboardConfig.openFoldersOnHover:
            let delayNs = UInt64(max(60, config.shelfClipboardConfig.hoverIntentDelayMs)) * 1_000_000
            folderHoverTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                actions.onOpenDiskFolder(folder)
            }
        case let .appFolder(folder) where config.shelfClipboardConfig.openFoldersOnHover:
            let delayNs = UInt64(max(60, config.shelfClipboardConfig.hoverIntentDelayMs)) * 1_000_000
            folderHoverTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: delayNs)
                guard !Task.isCancelled else { return }
                actions.onOpenAppFolder(folder)
            }
        default:
            break
        }
    }

    private func handleSlotDrop(slot: ResolvedDockSlot, providers: [NSItemProvider]) -> Bool {
        switch slot {
        case let .appFolder(folder):
            for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.text.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.text.identifier, options: nil) { item, _ in
                    if let str = item as? String, str.hasPrefix("app:") {
                        let bundleId = String(str.dropFirst(4))
                        Task { @MainActor in actions.onAddAppToFolder(bundleId, folder.id) }
                    } else if let data = item as? Data, let str = String(data: data, encoding: .utf8), str.hasPrefix("app:") {
                        let bundleId = String(str.dropFirst(4))
                        Task { @MainActor in actions.onAddAppToFolder(bundleId, folder.id) }
                    }
                }
            }
            return true
        case .shelf:
            loadFileURLs(from: providers) { urls in
                actions.onDropFilesToShelf(urls)
            }
            return true
        case .trash:
            loadFileURLs(from: providers) { urls in
                actions.onTrashFiles(urls)
            }
            return true
        default:
            return false
        }
    }

    private func loadFileURLs(from providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                guard let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                Task { @MainActor in completion([url]) }
            }
        }
    }

    private func isAppDimmed(_ app: TrackedApp?) -> Bool {
        guard let app else { return false }
        if app.isHidden { return true }
        return !app.windows.isEmpty && app.windows.allSatisfy(\.isMinimized)
    }

    private func slotIsActive(_ slot: ResolvedDockSlot) -> Bool {
        if case let .app(_, _, _, _, isActive, _, _, _) = slot { return isActive }
        return false
    }

    private func slotIsRunning(_ slot: ResolvedDockSlot) -> Bool {
        if case let .app(_, _, _, isRunning, _, _, _, _) = slot { return isRunning }
        if case let .module(tile) = slot { return tile.activityState != .idle }
        return false
    }

    private func slotIsDimmed(_ slot: ResolvedDockSlot) -> Bool {
        if case let .app(_, _, _, _, _, isDimmed, _, _) = slot { return isDimmed }
        return false
    }

    private func slotLabel(_ slot: ResolvedDockSlot) -> String {
        switch slot {
        case let .app(_, name, _, _, _, _, _, _): name
        case .systemLaunchpad: "Launchpad"
        case .systemSpotlight: "Spotlight"
        case let .workspace(ws): ws.name
        case let .appFolder(folder): folder.name
        case let .diskFolder(folder): folder.name
        case .shelf: "Półka"
        case .trash: "Kosz"
        case let .module(tile): tile.subtitle ?? tile.moduleId
        }
    }

    private func iconForApp(bundleId: String, bundleURL: URL?) -> NSImage? {
        if let url = bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }

    private func appName(for bundleId: String) -> String {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleId.components(separatedBy: ".").last ?? bundleId
    }
}

private struct VisualEffectGlassView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = Color(red: 0.09, green: 0.09, blue: 0.11)
            return
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self = Color(red: r, green: g, blue: b)
    }
}
