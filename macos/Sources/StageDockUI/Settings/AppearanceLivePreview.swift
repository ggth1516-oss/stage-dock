import AppKit
import MacSystemKit
import PhosphorSwift
import StageDockCore
import SwiftUI
import UniformTypeIdentifiers

/// Single clean interactive WYSIWYG dock stage inside `BarStudioSettingsView`.
/// Reflects icon size, bar padding, edge margin, corner radius, zone gaps, blur radius,
/// opacity, active highlight, and indicators at true proportional scale without noisy floating bars.
struct LiveDockPreviewCard: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject private var l10n = AppLocalization.shared

    @State private var draggingBlockID: String?
    @State private var hoveredBlockID: String?

    private var showEditingChrome: Bool {
        viewModel.barStudioSubTab == .zones
    }

    private var visiblePreviewBlocks: [DockBlock] {
        viewModel.config.blocks.filter {
            if case let .zone(z) = $0 { return !z.collapsed }
            return true
        }
    }

    private var usesFloatingIslandsPreview: Bool {
        let zones = visiblePreviewBlocks.compactMap { block -> DockZone? in
            if case let .zone(z) = block { return z }
            return nil
        }
        return viewModel.config.appearance.materialStyle == .liquidGlass
            && !zones.isEmpty
            && zones.allSatisfy(\.islandBackground)
    }

    private var effectivePreviewEdge: DisplayEdge {
        if NSScreen.screens.count == 1,
           let primary = NSScreen.screens.first,
           let sid = (primary.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
        {
            let uuid = DisplayGeometry.persistentDisplayUUID(for: sid)
            return viewModel.config.displayConfig(for: uuid).edge
        }
        return viewModel.config.defaultDisplayConfig.edge
    }

    var body: some View {
        let edge = effectivePreviewEdge
        let isVertical = edge.isVertical
        let stageHeight: CGFloat = isVertical ? 196 : 138

        VStack(alignment: .leading, spacing: 8) {
            studioToolbar

            ZStack {
                desktopStageWallpaper

                if isLiquidGlassOrTranslucentSolid {
                    desktopStageWallpaper
                        .blur(radius: CGFloat(viewModel.config.appearance.blurRadius * 0.45))
                        .saturation(viewModel.config.appearance.materialStyle == .liquidGlass ? 1.32 : 1.12)
                        .allowsHitTesting(false)
                        .mask {
                            stageContent(edge: edge, isVertical: isVertical, maskOnly: true)
                        }
                }

                stageContent(edge: edge, isVertical: isVertical, maskOnly: false)
            }
            .frame(height: stageHeight)
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
        }
    }

    // MARK: - Studio Header Toolbar (Edge Switcher + Insert Relative to Selection)

    private var studioToolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(l10n.t(.studioEdgeLabel))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 2) {
                    edgeMiniButton(.bottom, symbol: "arrow.down.to.line")
                    edgeMiniButton(.top, symbol: "arrow.up.to.line")
                    edgeMiniButton(.left, symbol: "arrow.left.to.line")
                    edgeMiniButton(.right, symbol: "arrow.right.to.line")
                }
                .padding(2)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }

            Spacer()

            if usesFloatingIslandsPreview {
                Text(l10n.t(.floatingIslandsActiveBadge))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.14), in: Capsule())
            }

            Button {
                viewModel.barStudioSubTab = .zones
                viewModel.barEditorSelection = .systemButtons
            } label: {
                Label(l10n.t(.systemClusterLabel), systemImage: "square.grid.2x2")
            }
            .buttonStyle(.bordered)
            .tint(viewModel.barEditorSelection == .systemButtons && showEditingChrome ? .accentColor : .secondary)
            .controlSize(.small)

            Button {
                insertBlock(zone: true)
            } label: {
                Label(l10n.t(.addZone), systemImage: "plus")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                insertBlock(zone: false)
            } label: {
                Label(l10n.t(.addSpacer), systemImage: "space")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    @ViewBuilder
    private func edgeMiniButton(_ edge: DisplayEdge, symbol: String) -> some View {
        let selected = effectivePreviewEdge == edge
        Button {
            viewModel.config.defaultDisplayConfig.edge = edge
            if NSScreen.screens.count == 1,
               let primary = NSScreen.screens.first,
               let sid = (primary.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
            {
                let uuid = DisplayGeometry.persistentDisplayUUID(for: sid)
                if viewModel.config.displayConfigs[uuid] != nil {
                    viewModel.config.displayConfigs[uuid]?.edge = edge
                }
            }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(selected ? .white : .secondary)
                .frame(width: 22, height: 20)
                .background(selected ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(edgeName(edge))
    }

    private func edgeName(_ edge: DisplayEdge) -> String {
        switch edge {
        case .bottom: l10n.t(.edgeBottom)
        case .top: l10n.t(.edgeTop)
        case .left: l10n.t(.edgeLeft)
        case .right: l10n.t(.edgeRight)
        }
    }

    private func insertBlock(zone: Bool) {
        let insertIndex: Int = {
            if case let .block(id) = viewModel.barEditorSelection,
               let idx = viewModel.config.blocks.firstIndex(where: { $0.id == id })
            {
                return min(idx + 1, viewModel.config.blocks.count)
            }
            return viewModel.config.blocks.count
        }()

        let newBlock: DockBlock = if zone {
            .zone(DockZone(id: "zone-\(UUID().uuidString.prefix(5))", name: l10n.t(.newZone), pinned: true, islandBackground: true, items: []))
        } else {
            .spacer(DockSpacer(id: "spacer-\(UUID().uuidString.prefix(5))", mode: .fixed(12)))
        }
        viewModel.config.blocks.insert(newBlock, at: insertIndex)
        viewModel.barStudioSubTab = .zones
        viewModel.barEditorSelection = .block(newBlock.id)
    }

    // MARK: - Calm Wallpaper Backdrop (Soft luminous aurora horizon behind the dock for Blur preview)

    private var desktopStageWallpaper: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.11, blue: 0.21),
                    Color(red: 0.13, green: 0.18, blue: 0.30),
                    Color(red: 0.09, green: 0.19, blue: 0.28)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft horizon color bands behind the dock area so changing Blur (0 -> 40)
            // clearly diffuses background color transitions without harsh rectangular clutter.
            HStack(spacing: 40) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.28, green: 0.56, blue: 0.96).opacity(0.68), Color(red: 0.42, green: 0.34, blue: 0.92).opacity(0.42)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 190, height: 42)
                    .rotationEffect(.degrees(-8))

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.94, green: 0.42, blue: 0.62).opacity(0.65), Color(red: 0.96, green: 0.64, blue: 0.32).opacity(0.45)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 150, height: 46)
                    .rotationEffect(.degrees(6))

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.18, green: 0.78, blue: 0.66).opacity(0.62), Color(red: 0.22, green: 0.55, blue: 0.88).opacity(0.44)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: 170, height: 40)
                    .rotationEffect(.degrees(-5))
            }
            .offset(y: effectivePreviewEdge == .top ? -22 : (effectivePreviewEdge.isVertical ? 0 : 28))
        }
    }

    private var isLiquidGlassOrTranslucentSolid: Bool {
        let a = viewModel.config.appearance
        return a.materialStyle == .liquidGlass || (a.materialStyle == .solid && a.opacity < 0.99 && a.blurRadius > 0.5)
    }

    // MARK: - Scaled 1:1 Layout Positioning (Reflects edgeMargin & padding cleanly)

    @ViewBuilder
    private func stageContent(edge: DisplayEdge, isVertical: Bool, maskOnly: Bool) -> some View {
        let scale: CGFloat = isVertical ? 0.54 : 0.68
        let edgeMargin = CGFloat(viewModel.config.appearance.edgeMargin) * scale

        if isVertical {
            HStack {
                if edge == .right { Spacer(minLength: 8) }
                liveBarStrip(isVertical: true, scale: scale, maskOnly: maskOnly)
                    .padding(.leading, edge == .left ? edgeMargin : 0)
                    .padding(.trailing, edge == .right ? edgeMargin : 0)
                if edge == .left { Spacer(minLength: 8) }
            }
            .padding(.vertical, 8)
        } else {
            VStack {
                if edge != .top { Spacer(minLength: 4) }
                HStack {
                    Spacer(minLength: 0)
                    liveBarStrip(isVertical: false, scale: scale, maskOnly: maskOnly)
                    Spacer(minLength: 0)
                }
                .padding(.top, edge == .top ? edgeMargin : 0)
                .padding(.bottom, edge != .top ? edgeMargin : 0)
                if edge == .top { Spacer(minLength: 4) }
            }
            .padding(.horizontal, 12)
        }
    }

    // MARK: - True-Proportional Bar Strip Rendering

    @ViewBuilder
    private func liveBarStrip(isVertical: Bool, scale: CGFloat, maskOnly: Bool) -> some View {
        let a = viewModel.config.appearance
        let barCorner = CGFloat(a.cornerRadius) * scale
        let barShape = RoundedRectangle(cornerRadius: barCorner, style: .continuous)
        let innerHPad = CGFloat(a.padding) * scale
        let innerVPad = CGFloat(a.padding) * scale * 0.8
        let blocks = visiblePreviewBlocks
        let centerIdx = blocks.count / 2
        let floatingIslands = usesFloatingIslandsPreview

        let stack = isVertical
            ? AnyLayout(VStackLayout(spacing: 6 * scale))
            : AnyLayout(HStackLayout(spacing: 6 * scale))

        let content = stack {
            if viewModel.config.systemButtonsPlacement == .left {
                liveSystemCluster(isVertical: isVertical, scale: scale, floatingIslands: floatingIslands, maskOnly: maskOnly)
            }

            ForEach(Array(blocks.enumerated()), id: \.element.id) { idx, block in
                if viewModel.config.systemButtonsPlacement == .trueCenter && idx == centerIdx {
                    liveSystemCluster(isVertical: isVertical, scale: scale, floatingIslands: floatingIslands, maskOnly: maskOnly)
                }

                switch block {
                case let .spacer(spacer):
                    let spacerLen: CGFloat = {
                        switch spacer.mode {
                        case .flexible: return 24 * scale
                        case let .fixed(len): return max(5, CGFloat(len) * scale)
                        }
                    }()
                    let spacerSelected = !maskOnly && showEditingChrome && viewModel.barEditorSelection == .block(block.id)

                    Button {
                        viewModel.barEditorSelection = .block(block.id)
                    } label: {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(maskOnly ? Color.clear : (spacerSelected ? Color.accentColor : Color.white.opacity(showEditingChrome ? 0.24 : 0.08)))
                            .frame(
                                width: isVertical ? 22 * scale : spacerLen,
                                height: isVertical ? spacerLen : 26 * scale
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(spacerSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                            .overlay(alignment: .top) {
                                if spacerSelected {
                                    Text(spacerText(spacer.mode))
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.accentColor, in: Capsule())
                                        .fixedSize()
                                        .offset(y: -22)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .opacity(maskOnly ? 0 : 1)
                    .onDrag {
                        draggingBlockID = block.id
                        return NSItemProvider(object: block.id as NSString)
                    }
                    .onDrop(of: [.text], delegate: PreviewBlockReorderDelegate(
                        targetBlockID: block.id,
                        blocks: $viewModel.config.blocks,
                        draggingBlockID: $draggingBlockID
                    ))

                case let .zone(zone):
                    let zoneSelected = !maskOnly && showEditingChrome && viewModel.barEditorSelection == .block(block.id)
                    let zoneHovered = !maskOnly && showEditingChrome && hoveredBlockID == block.id
                    let islandRadius = max(8, barCorner * 0.8)
                    let islandShape = RoundedRectangle(cornerRadius: islandRadius, style: .continuous)
                    let scaledZoneGap = CGFloat(zone.gap) * scale

                    let zoneStack = isVertical
                        ? AnyLayout(VStackLayout(spacing: scaledZoneGap))
                        : AnyLayout(HStackLayout(spacing: scaledZoneGap))

                    let zoneContent = zoneStack {
                        if zone.items.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "plus.square.dashed")
                                    .font(.system(size: 10))
                                Text(zone.name)
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .foregroundStyle(.white.opacity(0.72))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 5)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        } else {
                            ForEach(Array(zone.items.enumerated()), id: \.offset) { _, item in
                                livePreviewItem(item, isVertical: isVertical, scale: scale)
                            }
                        }
                    }
                    .opacity(maskOnly ? 0 : 1)
                    .padding(.horizontal, zone.islandBackground ? (isVertical ? 5 * scale : 9 * scale) : 0)
                    .padding(.vertical, zone.islandBackground ? (isVertical ? 9 * scale : 5 * scale) : 0)
                    .background {
                        if maskOnly {
                            if floatingIslands {
                                islandShape.fill(Color.white)
                            }
                        } else {
                            if floatingIslands {
                                liveChromeOverlay(shape: islandShape)
                            } else if zone.islandBackground {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(previewContrastColor.opacity(0.11))
                            }
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: floatingIslands ? islandRadius : 8, style: .continuous)
                            .strokeBorder(
                                zoneSelected ? Color.accentColor : (zoneHovered ? Color.accentColor.opacity(0.55) : Color.clear),
                                lineWidth: zoneSelected ? 2 : 1.25
                            )
                    )
                    .overlay(alignment: isVertical ? .topLeading : .top) {
                        if zoneSelected && !isVertical {
                            Text(zone.name)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.accentColor, in: Capsule())
                                .fixedSize()
                                .offset(y: effectivePreviewEdge == .top ? 36 : -22)
                        }
                    }
                    .contentShape(Rectangle())

                    Button {
                        viewModel.barEditorSelection = .block(block.id)
                    } label: {
                        zoneContent
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredBlockID = hovering ? block.id : (hoveredBlockID == block.id ? nil : hoveredBlockID)
                    }
                    .onDrag {
                        draggingBlockID = block.id
                        return NSItemProvider(object: block.id as NSString)
                    }
                    .onDrop(of: [.text], delegate: PreviewBlockReorderDelegate(
                        targetBlockID: block.id,
                        blocks: $viewModel.config.blocks,
                        draggingBlockID: $draggingBlockID
                    ))
                }
            }

            if viewModel.config.systemButtonsPlacement == .trueCenter && blocks.isEmpty {
                liveSystemCluster(isVertical: isVertical, scale: scale, floatingIslands: floatingIslands, maskOnly: maskOnly)
            }

            if viewModel.config.systemButtonsPlacement == .right {
                liveSystemCluster(isVertical: isVertical, scale: scale, floatingIslands: floatingIslands, maskOnly: maskOnly)
            }
        }

        if floatingIslands {
            content
        } else {
            content
                .padding(.horizontal, isVertical ? innerVPad : innerHPad)
                .padding(.vertical, isVertical ? innerHPad : innerVPad)
                .background {
                    if maskOnly {
                        barShape.fill(Color.white)
                    } else {
                        liveChromeOverlay(shape: barShape)
                    }
                }
        }
    }

    private func spacerText(_ mode: SpacerMode) -> String {
        switch mode {
        case .flexible: l10n.t(.spacerFlexible)
        case let .fixed(len): "\(Int(len)) pt"
        }
    }

    @ViewBuilder
    private func liveSystemCluster(isVertical: Bool, scale: CGFloat, floatingIslands: Bool, maskOnly: Bool) -> some View {
        let iconSide = CGFloat(viewModel.config.appearance.iconSize) * scale
        let glyphSize = max(9, iconSide * 0.42)
        let clusterSelected = !maskOnly && showEditingChrome && viewModel.barEditorSelection == .systemButtons
        let islandRadius = max(8, CGFloat(viewModel.config.appearance.cornerRadius) * scale * 0.8)
        let islandShape = RoundedRectangle(cornerRadius: islandRadius, style: .continuous)

        let clusterStack = isVertical ? AnyLayout(VStackLayout(spacing: 4 * scale)) : AnyLayout(HStackLayout(spacing: 4 * scale))
        let content = clusterStack {
            if viewModel.config.showLaunchpadButton {
                SquircleIconTile(size: iconSide) {
                    Ph.squaresFour.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }
                .saturation(viewModel.config.appearance.monochromeMode ? 0 : 1)
            }
            if viewModel.config.showSpotlightButton {
                SquircleIconTile(size: iconSide) {
                    Ph.magnifyingGlass.bold.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }
                .saturation(viewModel.config.appearance.monochromeMode ? 0 : 1)
            }
        }
        .opacity(maskOnly ? 0 : 1)
        .padding(floatingIslands ? 5 * scale : 0)
        .background {
            if maskOnly {
                if floatingIslands && (viewModel.config.showLaunchpadButton || viewModel.config.showSpotlightButton) {
                    islandShape.fill(Color.white)
                }
            } else if floatingIslands && (viewModel.config.showLaunchpadButton || viewModel.config.showSpotlightButton) {
                liveChromeOverlay(shape: islandShape)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: floatingIslands ? islandRadius : 8, style: .continuous)
                .strokeBorder(clusterSelected ? Color.accentColor : Color.clear, lineWidth: 2)
        )
        .overlay(alignment: .top) {
            if clusterSelected && !isVertical {
                Text(l10n.t(.systemClusterLabel))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.accentColor, in: Capsule())
                    .fixedSize()
                    .offset(y: effectivePreviewEdge == .top ? 36 : -22)
            }
        }
        .contentShape(Rectangle())

        Button {
            viewModel.barEditorSelection = .systemButtons
        } label: {
            content
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func livePreviewItem(_ item: DockItemRef, isVertical: Bool, scale: CGFloat) -> some View {
        let iconSide = CGFloat(viewModel.config.appearance.iconSize) * scale
        let mono = viewModel.config.appearance.monochromeMode
        let glyphSize = max(8, iconSide * 0.82 * 0.44)
        let backingScale = NSScreen.main?.backingScaleFactor ?? 2.0

        switch item {
        case let .app(bundleId):
            let customSpec = viewModel.config.customAppIcons[bundleId]
            let isSimulatedRunning = (bundleId == "com.apple.Safari" || bundleId == "com.apple.Finder")
            let isSimulatedActive = (bundleId == "com.apple.Safari")

            VStack(spacing: 2) {
                ZStack {
                    if isSimulatedActive {
                        activeHighlightBackdrop(size: iconSide)
                    }
                    if let customSpec, customSpec.kind == .image, let file = customSpec.imageFileName,
                       let cg = IconPipeline.shared.customImageCGImage(
                           pathOrFileName: file,
                           pointSize: iconSide,
                           displayScale: backingScale,
                           paddingFraction: customSpec.padding,
                           tintHex: customSpec.tintEnabled ? specColorOrNil(customSpec) : nil
                       )
                    {
                        TrilinearIconView(cgImage: cg, displayScale: backingScale)
                            .frame(width: iconSide, height: iconSide)
                    } else if let customSpec, customSpec.kind == .phosphor, let glyphName = customSpec.glyphName,
                              let img = PhosphorGlyphResolver.image(named: glyphName, weight: .fill)
                    {
                        let tintColor = customSpec.colorHex.map { Color(stageHex: $0) } ?? .primary
                        SquircleIconTile(size: iconSide, glyphColor: tintColor) {
                            img.aspectRatio(contentMode: .fit)
                                .frame(width: glyphSize, height: glyphSize)
                        }
                    } else if let cg = IconPipeline.shared.cgImage(forBundleId: bundleId, bundleURL: nil, pointSize: iconSide, displayScale: backingScale) {
                        TrilinearIconView(cgImage: cg, displayScale: backingScale)
                            .frame(width: iconSide, height: iconSide)
                    } else {
                        SquircleIconTile(size: iconSide) {
                            Ph.appWindow.regular.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                        }
                    }
                }
                .offset(y: (isSimulatedActive && viewModel.config.indicators.activeAppHighlight == .lift) ? -2 : 0)

                if !isVertical {
                    if isSimulatedRunning {
                        liveIndicatorSample
                    } else {
                        Color.clear.frame(width: 4, height: 3)
                    }
                }
            }
            .saturation(mono ? 0 : 1)

        case .runningApps:
            let stack = isVertical ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
            stack {
                ForEach(["com.apple.TextEdit", "com.apple.Preview"], id: \.self) { bid in
                    VStack(spacing: 2) {
                        if let cg = IconPipeline.shared.cgImage(forBundleId: bid, bundleURL: nil, pointSize: iconSide, displayScale: backingScale) {
                            TrilinearIconView(cgImage: cg, displayScale: backingScale)
                                .frame(width: iconSide, height: iconSide)
                        }
                        if !isVertical { liveIndicatorSample }
                    }
                }
            }
            .saturation(mono ? 0 : 1)

        case .workspaces:
            if !isVertical {
                HStack(spacing: 3) {
                    ForEach(viewModel.config.workspaces.prefix(2)) { ws in
                        let pillHeight = max(18, iconSide * 0.72)
                        VStack(spacing: 2) {
                            HStack(spacing: 3) {
                                if let spec = ws.customIcon, spec.kind == .image, let file = spec.imageFileName,
                                   let cg = IconPipeline.shared.customImageCGImage(
                                       pathOrFileName: file,
                                       pointSize: max(12, pillHeight * 0.72),
                                       displayScale: backingScale,
                                       paddingFraction: spec.padding,
                                       tintHex: spec.tintEnabled ? (spec.colorHex ?? ws.colorHex) : nil
                                   )
                                {
                                    let mini = max(12, pillHeight * 0.72)
                                    TrilinearIconView(cgImage: cg, displayScale: backingScale)
                                        .frame(width: mini, height: mini)
                                } else {
                                    if viewModel.config.workspacePillConfig.wsShowColorDot {
                                        Circle().fill(Color(stageHex: ws.colorHex)).frame(width: 5, height: 5)
                                    }
                                    previewWorkspaceGlyph(ws, size: 9)
                                }
                                if viewModel.config.workspacePillConfig.wsShowLabels {
                                    Text(ws.name).font(.system(size: 9, weight: .semibold)).lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 6)
                            .frame(height: pillHeight)
                            .background(Color(stageHex: ws.colorHex).opacity(0.22), in: RoundedRectangle(cornerRadius: CGFloat(viewModel.config.workspacePillConfig.wsPillRadius) * scale, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: CGFloat(viewModel.config.workspacePillConfig.wsPillRadius) * scale, style: .continuous).strokeBorder(Color(stageHex: ws.colorHex).opacity(0.6), lineWidth: 0.8))
                            .frame(height: iconSide)

                            Color.clear.frame(width: 4, height: 3)
                        }
                    }
                }
            } else {
                ForEach(viewModel.config.workspaces.prefix(2)) { ws in
                    SquircleIconTile(size: iconSide, glyphColor: Color(stageHex: ws.colorHex)) {
                        previewWorkspaceGlyph(ws, size: glyphSize)
                    }
                }
            }

        case let .appFolder(id):
            let folder = viewModel.config.appFolders.first(where: { $0.id == id })
            let colorHex = folder?.customIcon?.colorHex ?? folder?.colorHex ?? "#6366F1"
            let glyph = (folder?.customIcon?.glyphName ?? folder?.glyphName).flatMap {
                PhosphorGlyphResolver.image(named: $0, weight: .fill)
            } ?? Ph.squaresFour.fill
            VStack(spacing: 2) {
                if let spec = folder?.customIcon, spec.kind == .image, let file = spec.imageFileName,
                   let cg = IconPipeline.shared.customImageCGImage(
                       pathOrFileName: file,
                       pointSize: iconSide,
                       displayScale: backingScale,
                       paddingFraction: spec.padding,
                       tintHex: spec.tintEnabled ? (spec.colorHex ?? folder?.colorHex) : nil
                   )
                {
                    TrilinearIconView(cgImage: cg, displayScale: backingScale).frame(width: iconSide, height: iconSide)
                } else {
                    SquircleIconTile(size: iconSide, glyphColor: Color(stageHex: colorHex)) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }
                if !isVertical { Color.clear.frame(width: 4, height: 3) }
            }
            .saturation(mono ? 0 : 1)

        case let .diskFolder(id):
            let folder = viewModel.config.diskFolders.first(where: { $0.id == id })
            let path = folder?.directoryPath ?? NSHomeDirectory()
            let colorHex = folder?.customIcon?.colorHex ?? folder?.colorHex ?? "#0EA5E9"
            let glyph = (folder?.customIcon?.glyphName ?? folder?.glyphName).flatMap {
                PhosphorGlyphResolver.image(named: $0, weight: .fill)
            } ?? Ph.folder.fill
            VStack(spacing: 2) {
                if let spec = folder?.customIcon, spec.kind == .image, let file = spec.imageFileName,
                   let cg = IconPipeline.shared.customImageCGImage(
                       pathOrFileName: file,
                       pointSize: iconSide,
                       displayScale: backingScale,
                       paddingFraction: spec.padding,
                       tintHex: spec.tintEnabled ? spec.colorHex : nil
                   )
                {
                    TrilinearIconView(cgImage: cg, displayScale: backingScale).frame(width: iconSide, height: iconSide)
                } else if let spec = folder?.customIcon, spec.kind == .phosphor {
                    SquircleIconTile(size: iconSide, glyphColor: Color(stageHex: colorHex)) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                } else if let cg = IconPipeline.shared.cgImage(forFilePath: path, pointSize: iconSide, displayScale: backingScale, cacheKey: "preview-df::\(path)") {
                    TrilinearIconView(cgImage: cg, displayScale: backingScale).frame(width: iconSide, height: iconSide)
                } else {
                    SquircleIconTile(size: iconSide, glyphColor: Color(stageHex: colorHex)) {
                        glyph.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }
                if !isVertical { Color.clear.frame(width: 4, height: 3) }
            }
            .saturation(mono ? 0 : 1)

        case .shelf:
            VStack(spacing: 2) {
                SquircleIconTile(size: iconSide) {
                    Ph.tray.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }
                if !isVertical { Color.clear.frame(width: 4, height: 3) }
            }
            .saturation(mono ? 0 : 1)

        case .trash:
            VStack(spacing: 2) {
                if let trashCG = IconPipeline.shared.trashCGImage(pointSize: iconSide, displayScale: backingScale) {
                    TrilinearIconView(cgImage: trashCG, displayScale: backingScale).frame(width: iconSide, height: iconSide)
                } else {
                    SquircleIconTile(size: iconSide) {
                        Ph.trash.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                    }
                }
                if !isVertical { Color.clear.frame(width: 4, height: 3) }
            }
            .saturation(mono ? 0 : 1)

        case .module:
            VStack(spacing: 2) {
                SquircleIconTile(size: iconSide) {
                    Ph.cube.fill.aspectRatio(contentMode: .fit).frame(width: glyphSize, height: glyphSize)
                }
                if !isVertical { Color.clear.frame(width: 4, height: 3) }
            }
            .saturation(mono ? 0 : 1)
        }
    }

    private func specColorOrNil(_ spec: CustomIconSpec) -> String? {
        spec.colorHex
    }

    @ViewBuilder
    private func previewWorkspaceGlyph(_ ws: WorkspaceDefinition, size: CGFloat) -> some View {
        if let spec = ws.customIcon, spec.kind == .phosphor, let glyphName = spec.glyphName,
           let img = PhosphorGlyphResolver.image(named: glyphName, weight: .fill)
        {
            img.aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else if let name = ws.customIconName, !name.isEmpty,
                  let img = PhosphorGlyphResolver.image(named: name, weight: .fill)
        {
            img.aspectRatio(contentMode: .fit).frame(width: size, height: size)
        } else {
            switch ws.iconStyle {
            case .none:
                EmptyView()
            case .mosaic:
                Ph.squaresFour.fill.aspectRatio(contentMode: .fit).frame(width: size, height: size)
            case .custom:
                Ph.stack.fill.aspectRatio(contentMode: .fit).frame(width: size, height: size)
            }
        }
    }

    @ViewBuilder
    private func activeHighlightBackdrop(size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: max(6, size * 0.24), style: .continuous)
        switch viewModel.config.indicators.activeAppHighlight {
        case .none, .lift:
            EmptyView()
        case .pill:
            shape.fill(Color.accentColor.opacity(0.24))
                .frame(width: size + 6, height: size + 4)
        case .border:
            shape.strokeBorder(Color.accentColor.opacity(0.9), lineWidth: 1.5)
                .frame(width: size + 4, height: size + 4)
        case .glow:
            shape.fill(Color.accentColor.opacity(0.32))
                .blur(radius: 4)
                .frame(width: size + 6, height: size + 6)
        }
    }

    @ViewBuilder
    private var liveIndicatorSample: some View {
        switch viewModel.config.indicators.mode {
        case .dots:
            Circle().fill(previewContrastColor.opacity(0.85)).frame(width: 3, height: 3)
        case .pills:
            Capsule().fill(previewContrastColor.opacity(0.85)).frame(width: 8, height: 2.5)
        case .underline:
            RoundedRectangle(cornerRadius: 1).fill(previewContrastColor.opacity(0.75)).frame(width: 12, height: 2)
        case .windowsBackground, .none:
            Color.clear.frame(width: 4, height: 3)
        }
    }

    @ViewBuilder
    private func liveChromeOverlay(shape: RoundedRectangle) -> some View {
        let a = viewModel.config.appearance
        switch a.materialStyle {
        case .liquidGlass:
            let tintOpacity = max(0.03, a.opacity * 0.68)
            shape.fill(Color(stageHex: a.barColorHex).opacity(tintOpacity))
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
                )
        case .solid:
            shape.fill(Color(stageHex: a.barColorHex).opacity(a.opacity))
                .overlay(shape.strokeBorder(previewContrastColor.opacity(0.16), lineWidth: 1))
        case .oled:
            shape.fill(Color.black.opacity(a.opacity))
                .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        }
    }

    private var previewContrastColor: Color {
        guard viewModel.config.appearance.autoContrast else { return .white }
        switch viewModel.config.appearance.materialStyle {
        case .oled: return .white
        case .solid: return LayoutEngine.isLightBackground(hex: viewModel.config.appearance.barColorHex) ? .black : .white
        case .liquidGlass:
            if viewModel.config.appearance.opacity > 0.65 &&
                LayoutEngine.isLightBackground(hex: viewModel.config.appearance.barColorHex)
            {
                return .black
            }
            return .white
        }
    }
}

private struct PreviewBlockReorderDelegate: DropDelegate {
    let targetBlockID: String
    @Binding var blocks: [DockBlock]
    @Binding var draggingBlockID: String?

    func performDrop(info: DropInfo) -> Bool {
        draggingBlockID = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let draggingBlockID,
              draggingBlockID != targetBlockID,
              let fromIdx = blocks.firstIndex(where: { $0.id == draggingBlockID }),
              let toIdx = blocks.firstIndex(where: { $0.id == targetBlockID })
        else { return }

        withAnimation(.easeInOut(duration: 0.15)) {
            let item = blocks.remove(at: fromIdx)
            blocks.insert(item, at: toIdx)
        }
    }
}
