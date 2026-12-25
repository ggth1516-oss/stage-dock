import AppKit
import PhosphorSwift
import StageDockCore
import StageDockSystem
import SwiftUI

struct MagnifiedWorkspaceSlotView: View {
    let workspace: WorkspaceDefinition
    let isActiveWorkspace: Bool
    let config: StageDockConfig
    let displayConfig: DisplayDockConfig
    let displayScale: CGFloat
    let baseSize: Double
    let restingCenter: CGFloat?
    @ObservedObject var pointerState: DockPointerState
    let reduceMotion: Bool
    let actions: DockBarActions

    @ObservedObject private var l10n = AppLocalization.shared

    private var isVertical: Bool { displayConfig.edge.isVertical }
    private var hasEdgeIndicators: Bool { LayoutEngine.hasEdgeIndicators(for: config.indicators.mode) }

    var body: some View {
        let scale: Double = {
            guard config.appearance.magnificationEnabled,
                  !reduceMotion,
                  let cursor = pointerState.axisCoordinate,
                  let center = restingCenter
            else { return 1.0 }
            let raw = LayoutEngine.magnificationScale(
                distanceFromCursor: abs(Double(cursor - center)),
                maxRadius: baseSize * 2.4,
                intensity: config.appearance.magnificationIntensity,
                enabled: true
            )
            return 1.0 + (raw - 1.0) * Double(pointerState.rampFactor)
        }()

        let pillView = WorkspacePillView(
            workspace: workspace,
            pillConfig: config.workspacePillConfig,
            height: CGFloat(baseSize),
            displayScale: displayScale,
            isVertical: isVertical,
            isActiveWorkspace: isActiveWorkspace,
            scale: scale,
            onActivateWorkspace: { actions.onActivateWorkspace(workspace) },
            onFocusApp: { bundleId in actions.onActivateApp(bundleId, true) }
        )

        Group {
            if isVertical {
                HStack(spacing: hasEdgeIndicators ? 3 : 0) {
                    if displayConfig.edge == .left && hasEdgeIndicators {
                        Color.clear.frame(width: 5, height: 5)
                    }
                    pillView
                    if displayConfig.edge == .right && hasEdgeIndicators {
                        Color.clear.frame(width: 5, height: 5)
                    }
                }
            } else {
                VStack(spacing: hasEdgeIndicators ? 3 : 0) {
                    if displayConfig.edge == .top && hasEdgeIndicators {
                        Color.clear.frame(width: 5, height: 5)
                    }
                    pillView
                    if displayConfig.edge != .top && hasEdgeIndicators {
                        Color.clear.frame(width: 5, height: 5)
                    }
                }
            }
        }
        .contextMenu {
            Button(l10n.t(.editIconEllipsis)) { actions.onEditCustomIcon(.workspace(workspace, isActive: isActiveWorkspace)) }
            Divider()
            Button(l10n.t(.stageDockSettingsEllipsis)) { actions.onOpenSettings() }
        }
    }
}

struct MagnifiedDockSlotView: View {
    let slot: ResolvedDockSlot
    let config: StageDockConfig
    let displayConfig: DisplayDockConfig
    let displayScale: CGFloat
    let baseSize: Double
    let restingCenter: CGFloat?
    @ObservedObject var pointerState: DockPointerState
    let reduceMotion: Bool
    let foregroundContrastColor: Color
    let onTap: () -> Void
    let onHoverIntent: (Bool) -> Task<Void, Never>?
    let onDropProviders: ([NSItemProvider]) -> Bool
    let contextMenuBuilder: () -> AnyView
    let actions: DockBarActions

    @State private var isHovered = false
    @State private var hoverTask: Task<Void, Never>?

    private var isVertical: Bool { displayConfig.edge.isVertical }
    private var hasEdgeIndicators: Bool { LayoutEngine.hasEdgeIndicators(for: config.indicators.mode) }

    var body: some View {
        let isActive = slotIsActive(slot)
        let isRunning = slotIsRunning(slot)
        let isDimmed = slotIsDimmed(slot)

        let scale: Double = {
            guard config.appearance.magnificationEnabled,
                  !reduceMotion,
                  let cursor = pointerState.axisCoordinate,
                  let center = restingCenter
            else { return 1.0 }
            let raw = LayoutEngine.magnificationScale(
                distanceFromCursor: abs(Double(cursor - center)),
                maxRadius: baseSize * 2.4,
                intensity: config.appearance.magnificationIntensity,
                enabled: true
            )
            return 1.0 + (raw - 1.0) * Double(pointerState.rampFactor)
        }()

        let targetSize = CGFloat(baseSize * scale)
        let decodePointSize: CGFloat = scale > 1.005
            ? ceil(CGFloat(baseSize * (1.0 + config.appearance.magnificationIntensity)))
            : CGFloat(baseSize)

        let liftX: CGFloat = (isActive && config.indicators.activeAppHighlight == .lift)
            ? (displayConfig.edge == .left ? 3 : (displayConfig.edge == .right ? -3 : 0))
            : 0
        let liftY: CGFloat = (isActive && config.indicators.activeAppHighlight == .lift)
            ? (displayConfig.edge == .bottom ? -3 : (displayConfig.edge == .top ? 3 : 0))
            : 0

        Group {
            if isVertical {
                HStack(spacing: hasEdgeIndicators ? 3 : 0) {
                    if displayConfig.edge == .left && hasEdgeIndicators {
                        edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: targetSize)
                    }
                    iconTileContainer(targetSize: targetSize, decodePointSize: decodePointSize, isRunning: isRunning, isActive: isActive, isDimmed: isDimmed)
                    if displayConfig.edge == .right && hasEdgeIndicators {
                        edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: targetSize)
                    }
                }
            } else {
                VStack(spacing: hasEdgeIndicators ? 3 : 0) {
                    if displayConfig.edge == .top && hasEdgeIndicators {
                        edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: targetSize)
                    }
                    iconTileContainer(targetSize: targetSize, decodePointSize: decodePointSize, isRunning: isRunning, isActive: isActive, isDimmed: isDimmed)
                    if displayConfig.edge != .top && hasEdgeIndicators {
                        edgeIndicatorView(isRunning: isRunning, isActive: isActive, size: targetSize)
                    }
                }
            }
        }
        .offset(x: liftX, y: liftY)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
            actions.onHoverSlotChanged(slot.id, hovering)
            hoverTask?.cancel()
            if !hovering {
                actions.onHideHoverLabel()
            }
            hoverTask = onHoverIntent(hovering)
        }
        .onTapGesture {
            actions.onHideHoverLabel()
            onTap()
        }
        .onDrag {
            dragItemProvider(for: slot)
        }
        .onDrop(of: [.fileURL, .text], isTargeted: nil) { providers in
            onDropProviders(providers)
        }
        .contextMenu {
            contextMenuBuilder()
        }
    }

    private func dragItemProvider(for slot: ResolvedDockSlot) -> NSItemProvider {
        if case let .app(bundleId, _, _, _, _, _, _, _, _, isPinned, _, _) = slot {
            if isPinned, let data = try? JSONEncoder().encode(DockItemRef.app(bundleId: bundleId)),
               let json = String(data: data, encoding: .utf8)
            {
                return NSItemProvider(object: "app:\(bundleId)|ref:\(json)" as NSString)
            }
            return NSItemProvider(object: "app:\(bundleId)" as NSString)
        }
        if let ref = slot.itemRef,
           let data = try? JSONEncoder().encode(ref),
           let json = String(data: data, encoding: .utf8)
        {
            return NSItemProvider(object: "ref:\(json)" as NSString)
        }
        return NSItemProvider()
    }

    @ViewBuilder
    private func iconTileContainer(
        targetSize: CGFloat,
        decodePointSize: CGFloat,
        isRunning: Bool,
        isActive: Bool,
        isDimmed: Bool
    ) -> some View {
        ZStack(alignment: .topTrailing) {
            ZStack {
                if config.indicators.mode == .windowsBackground && isRunning {
                    RoundedRectangle(cornerRadius: max(8, targetSize * 0.22), style: .continuous)
                        .fill(foregroundContrastColor.opacity(isActive ? 0.20 : 0.09))
                }

                activeHighlightBackground(isActive: isActive, size: targetSize)

                DockSlotIconRenderer(
                    slot: slot,
                    config: config,
                    size: targetSize,
                    magnifiedDecodeSize: decodePointSize,
                    displayScale: displayScale,
                    isHovered: isHovered
                )
                .opacity(isDimmed ? 0.55 : 1.0)
            }
            .frame(width: targetSize, height: targetSize)

            badgeOverlay
        }
        .frame(width: targetSize, height: targetSize)
    }

    @ViewBuilder
    private var badgeOverlay: some View {
        switch slot {
        case let .app(_, _, _, _, _, _, _, _, _, _, badgeText, _) where config.showAppBadges && badgeText != nil && !(badgeText ?? "").isEmpty:
            Text(badgeText ?? "")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.red, in: Capsule())
                .shadow(color: .black.opacity(0.28), radius: 2, y: 1)
                .offset(x: 2, y: -2)
        case let .shelf(count, _) where count > 0:
            Text("\(count)")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color.accentColor, in: Capsule())
                .offset(x: 2, y: -2)
        case let .module(tile, _) where tile.badgeText != nil && !(tile.badgeText ?? "").isEmpty:
            Text(tile.badgeText ?? "")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Color(stageHex: tile.badgeColorHex ?? "#EF4444"), in: Capsule())
                .offset(x: 2, y: -2)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func edgeIndicatorView(isRunning: Bool, isActive: Bool, size: CGFloat) -> some View {
        let fill = isActive ? Color.accentColor : foregroundContrastColor.opacity(0.85)
        ZStack {
            switch config.indicators.mode {
            case .dots:
                Circle().fill(fill).frame(width: 4.5, height: 4.5).opacity(isRunning ? 1 : 0)
            case .pills:
                Capsule()
                    .fill(fill)
                    .frame(width: isVertical ? 3.5 : (isActive ? 14 : 8), height: isVertical ? (isActive ? 14 : 8) : 3.5)
                    .opacity(isRunning ? 1 : 0)
            case .underline:
                RoundedRectangle(cornerRadius: 1.2)
                    .fill(isActive ? Color.accentColor : foregroundContrastColor.opacity(0.7))
                    .frame(width: isVertical ? 2.5 : size * 0.55, height: isVertical ? size * 0.55 : 2.5)
                    .opacity(isRunning ? 1 : 0)
            case .windowsBackground, .none:
                EmptyView()
            }
        }
        .frame(width: isVertical ? 5 : nil, height: isVertical ? nil : 5)
    }

    @ViewBuilder
    private func activeHighlightBackground(isActive: Bool, size: CGFloat) -> some View {
        let bodySize = max(16, size * 0.82)
        let shape = RoundedRectangle(cornerRadius: max(6, bodySize * 0.235), style: .continuous)
        if isActive {
            switch config.indicators.activeAppHighlight {
            case .none, .lift:
                EmptyView()
            case .pill:
                shape.fill(foregroundContrastColor.opacity(0.14)).frame(width: bodySize, height: bodySize)
            case .border:
                shape.strokeBorder(Color.accentColor.opacity(0.92), lineWidth: 1.5).frame(width: bodySize, height: bodySize)
            case .glow:
                shape.fill(Color.accentColor.opacity(0.18)).shadow(color: Color.accentColor.opacity(0.55), radius: 6).frame(width: bodySize, height: bodySize)
            }
        }
    }

    private func slotIsActive(_ slot: ResolvedDockSlot) -> Bool {
        switch slot {
        case let .app(_, _, _, _, _, _, isActive, _, _, _, _, _): isActive
        case let .systemSettings(isActive): isActive
        default: false
        }
    }

    private func slotIsRunning(_ slot: ResolvedDockSlot) -> Bool {
        switch slot {
        case let .app(_, _, _, _, _, isRunning, _, _, _, _, _, _): isRunning
        case .systemSettings: true
        case let .module(tile, _): tile.activityState != .idle
        default: false
        }
    }

    private func slotIsDimmed(_ slot: ResolvedDockSlot) -> Bool {
        if case let .app(_, _, _, _, _, _, _, isDimmed, _, _, _, _) = slot { return isDimmed }
        return false
    }
}

public struct DockSlotIconRenderer: View {
    public let slot: ResolvedDockSlot
    public let config: StageDockConfig
    public let size: CGFloat
    public let magnifiedDecodeSize: CGFloat
    public let displayScale: CGFloat
    public let isHovered: Bool

    @ObservedObject private var pipeline = IconPipeline.shared

    public init(
        slot: ResolvedDockSlot,
        config: StageDockConfig,
        size: CGFloat,
        magnifiedDecodeSize: CGFloat,
        displayScale: CGFloat,
        isHovered: Bool
    ) {
        self.slot = slot
        self.config = config
        self.size = size
        self.magnifiedDecodeSize = magnifiedDecodeSize
        self.displayScale = displayScale
        self.isHovered = isHovered
    }

    public var body: some View {
        let shouldDesaturate = config.appearance.monochromeMode && !(config.appearance.monochromeColorOnHover && isHovered)
        let glyphSize = max(11, size * 0.82 * 0.44)
        let _ = pipeline.asyncDecodeRevision

        Group {
            switch slot {
            case let .app(bundleId, _, _, _, bundleURL, _, _, _, _, _, _, _):
                if let custom = config.customAppIcons[bundleId], custom.kind != .default {
                    customIconSpecView(custom, fallbackGlyph: Ph.appWindow.fill, fallbackColor: "#3B82F6", glyphSize: glyphSize)
                } else if let cg = pipeline.cgImage(forBundleId: bundleId, bundleURL: bundleURL, pointSize: magnifiedDecodeSize, displayScale: displayScale) {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale).frame(width: size, height: size)
                } else {
                    SquircleIconTile(size: size) {
                        Ph.appWindow.regular.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }

            case .systemLaunchpad:
                SquircleIconTile(size: size) {
                    Ph.squaresFour.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }

            case .systemSpotlight:
                SquircleIconTile(size: size) {
                    Ph.magnifyingGlass.bold.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }

            case .systemSettings:
                SquircleIconTile(size: size) {
                    Ph.gear.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }

            case .workspace:
                EmptyView()

            case let .appFolder(folder, _):
                if let custom = folder.customIcon, custom.kind != .default {
                    customIconSpecView(custom, fallbackGlyph: Ph.squaresFour.fill, fallbackColor: folder.colorHex, glyphSize: glyphSize)
                } else if let customImagePath = folder.customImagePath, !customImagePath.isEmpty,
                          let cg = pipeline.customImageCGImage(pathOrFileName: customImagePath, pointSize: magnifiedDecodeSize, displayScale: displayScale, synchronousIfUncached: false)
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale).frame(width: size, height: size)
                } else {
                    let glyph = PhosphorGlyphResolver.image(named: folder.glyphName, weight: .fill) ?? Ph.squaresFour.fill
                    SquircleIconTile(size: size, topColor: Color(red: 0.24, green: 0.26, blue: 0.30), bottomColor: Color(red: 0.13, green: 0.14, blue: 0.17), glyphColor: Color(stageHex: folder.colorHex).opacity(0.95)) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }

            case let .diskFolder(folder, _):
                if let custom = folder.customIcon, custom.kind != .default {
                    customIconSpecView(custom, fallbackGlyph: Ph.folder.fill, fallbackColor: folder.colorHex, glyphSize: glyphSize)
                } else if let customImagePath = folder.customImagePath, !customImagePath.isEmpty,
                          let cg = pipeline.customImageCGImage(pathOrFileName: customImagePath, pointSize: magnifiedDecodeSize, displayScale: displayScale, synchronousIfUncached: false)
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale).frame(width: size, height: size)
                } else if let folderCG = pipeline.cgImage(forFilePath: folder.directoryPath, pointSize: magnifiedDecodeSize, displayScale: displayScale, cacheKey: "disk-folder::\(folder.directoryPath)") {
                    TrilinearIconView(cgImage: folderCG, displayScale: displayScale).frame(width: size, height: size)
                } else {
                    let glyph = PhosphorGlyphResolver.image(named: folder.glyphName, weight: .fill) ?? Ph.folder.fill
                    SquircleIconTile(size: size, glyphColor: Color(stageHex: folder.colorHex)) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }

            case .shelf:
                SquircleIconTile(size: size) {
                    Ph.tray.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }

            case let .trash(itemCount, _):
                if let trashCG = pipeline.trashCGImage(pointSize: magnifiedDecodeSize, displayScale: displayScale, isFull: itemCount > 0) {
                    TrilinearIconView(cgImage: trashCG, displayScale: displayScale).frame(width: size, height: size)
                } else {
                    SquircleIconTile(size: size) {
                        Ph.trash.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }

            case let .module(tile, _):
                if let path = tile.iconPath,
                   let cg = pipeline.customImageCGImage(pathOrFileName: path, pointSize: magnifiedDecodeSize, displayScale: displayScale, synchronousIfUncached: false)
                {
                    TrilinearIconView(cgImage: cg, displayScale: displayScale).frame(width: size, height: size)
                } else {
                    let glyph = tile.iconName.flatMap { PhosphorGlyphResolver.image(named: $0, weight: .fill) } ?? Ph.cube.fill
                    SquircleIconTile(size: size) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }
            }
        }
        .saturation(shouldDesaturate ? 0.0 : 1.0)
    }

    @ViewBuilder
    private func customIconSpecView(_ spec: CustomIconSpec, fallbackGlyph: Image, fallbackColor: String, glyphSize: CGFloat) -> some View {
        switch spec.kind {
        case .default:
            EmptyView()
        case .phosphor:
            let glyph = spec.glyphName.flatMap { PhosphorGlyphResolver.image(named: $0, weight: .fill) } ?? fallbackGlyph
            SquircleIconTile(size: size, glyphColor: Color(stageHex: spec.colorHex ?? fallbackColor)) {
                glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
            }
        case .image:
            if let file = spec.imageFileName,
               let cg = pipeline.customImageCGImage(pathOrFileName: file, pointSize: magnifiedDecodeSize, displayScale: displayScale, paddingFraction: spec.padding, tintHex: spec.tintEnabled ? (spec.colorHex ?? fallbackColor) : nil, synchronousIfUncached: false)
            {
                TrilinearIconView(cgImage: cg, displayScale: displayScale).frame(width: size, height: size)
            } else {
                SquircleIconTile(size: size, glyphColor: Color(stageHex: spec.colorHex ?? fallbackColor)) {
                    fallbackGlyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }
            }
        }
    }
}
