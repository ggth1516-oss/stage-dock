import AppKit
import LocalIPCKit
import PhosphorSwift
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI
import UniformTypeIdentifiers

public struct DockBarView: View {
    public let config: StageDockConfig
    public let displayConfig: DisplayDockConfig
    public let displayScale: CGFloat
    public let runningApps: [TrackedApp]
    public let shelfCount: Int
    public let trashCount: Int
    public let appBadges: [String: String]
    public let activeWorkspaceID: String?
    public let moduleTiles: [String: ModuleTileState]
    public let ephemeralTiles: [EphemeralTileEntry]
    public let availableLength: Double
    public let isSettingsOpen: Bool
    public let isSettingsActive: Bool
    public let pointerState: DockPointerState
    public let actions: DockBarActions

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var l10n = AppLocalization.shared

    @State private var showOverflowPopover = false
    @State private var scrollOffset: CGFloat = 0
    private let layout: DockRestingLayout

    public init(
        config: StageDockConfig,
        displayConfig: DisplayDockConfig,
        displayScale: CGFloat = 2.0,
        runningApps: [TrackedApp],
        shelfCount: Int = 0,
        trashCount: Int = 0,
        appBadges: [String: String] = [:],
        activeWorkspaceID: String? = nil,
        moduleTiles: [String: ModuleTileState] = [:],
        ephemeralTiles: [EphemeralTileEntry] = [],
        availableLength: Double,
        isSettingsOpen: Bool = false,
        isSettingsActive: Bool = false,
        pointerState: DockPointerState = DockPointerState(),
        actions: DockBarActions
    ) {
        self.config = config
        self.displayConfig = displayConfig
        self.displayScale = max(1.0, displayScale)
        self.runningApps = runningApps
        self.shelfCount = shelfCount
        self.trashCount = trashCount
        self.appBadges = appBadges
        self.activeWorkspaceID = activeWorkspaceID
        self.moduleTiles = moduleTiles
        self.ephemeralTiles = ephemeralTiles
        self.availableLength = availableLength
        self.isSettingsOpen = isSettingsOpen
        self.isSettingsActive = isSettingsActive
        self.pointerState = pointerState
        self.actions = actions
        self.layout = DockLayoutResolver.computeRestingLayout(
            config: config,
            displayConfig: displayConfig,
            runningApps: runningApps,
            shelfCount: shelfCount,
            trashCount: trashCount,
            appBadges: appBadges,
            activeWorkspaceID: activeWorkspaceID,
            moduleTiles: moduleTiles,
            ephemeralTiles: ephemeralTiles,
            availableLength: availableLength,
            isSettingsOpen: isSettingsOpen,
            isSettingsActive: isSettingsActive
        )
    }

    public static func innerMagnificationHeadroom(config: StageDockConfig, iconSize: Double) -> CGFloat {
        DockLayoutResolver.innerMagnificationHeadroom(config: config, iconSize: iconSize)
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
        DockLayoutResolver.computeRestingLayout(
            config: config,
            displayConfig: displayConfig,
            runningApps: runningApps,
            shelfCount: shelfCount,
            trashCount: trashCount,
            appBadges: appBadges,
            activeWorkspaceID: activeWorkspaceID,
            moduleTiles: moduleTiles,
            ephemeralTiles: ephemeralTiles,
            availableLength: availableLength,
            isSettingsOpen: isSettingsOpen,
            isSettingsActive: isSettingsActive
        )
    }

    @MainActor
    public static func slotLabel(_ slot: ResolvedDockSlot) -> String {
        DockLayoutResolver.slotLabel(slot)
    }

    private var isVertical: Bool { displayConfig.edge.isVertical }

    private var shelfAnchorAlignment: Alignment {
        switch displayConfig.edge {
        case .bottom: .bottom
        case .top: .top
        case .left: .leading
        case .right: .trailing
        }
    }

    public var body: some View {
        let iconSize = layout.effectiveIconSize
        let pad = CGFloat(config.appearance.padding)
        let innerHeadroom = layout.innerHeadroom
        let sideHeadroom = layout.sideHeadroom

        let isScroll = (config.overflowBehavior == .scroll)
        let topPad: CGFloat = (displayConfig.edge == .bottom && !isScroll) ? innerHeadroom : (isVertical ? sideHeadroom : (displayConfig.edge == .bottom ? 0 : 4))
        let bottomPad: CGFloat = (displayConfig.edge == .top && !isScroll) ? innerHeadroom : (isVertical ? sideHeadroom : (displayConfig.edge == .top ? 0 : 4))
        let leadingPad: CGFloat = (displayConfig.edge == .right && !isScroll) ? innerHeadroom : (isVertical ? (displayConfig.edge == .right ? 0 : 4) : sideHeadroom)
        let trailingPad: CGFloat = (displayConfig.edge == .left && !isScroll) ? innerHeadroom : (isVertical ? (displayConfig.edge == .left ? 0 : 4) : sideHeadroom)

        overflowWrappedTrack(iconSize: iconSize, padding: pad)
            .background(alignment: shelfAnchorAlignment) {
                if !layout.usesFloatingIslands {
                    dockBackgroundLayer
                        .frame(
                            width: isVertical ? layout.shelfThickness : nil,
                            height: isVertical ? nil : layout.shelfThickness
                        )
                        .shadow(color: .black.opacity(0.24), radius: 8, y: 2)
                }
            }
            .padding(.top, topPad)
            .padding(.bottom, bottomPad)
            .padding(.leading, leadingPad)
            .padding(.trailing, trailingPad)
            .frame(
                width: layout.panelSize.width,
                height: layout.panelSize.height,
                alignment: shelfAnchorAlignment
            )
            .contextMenu {
                Button(l10n.t(.newZone)) { actions.onCreateZone() }
                Divider()
                Button(l10n.t(.stageDockSettingsEllipsis)) { actions.onOpenSettings() }
                Button(l10n.t(.quitStageDock)) { actions.onQuitStageDock() }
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
            let innerHeadroom = layout.innerHeadroom
            let scrollHeadroomTop: CGFloat = displayConfig.edge == .bottom ? innerHeadroom : 0
            let scrollHeadroomBottom: CGFloat = displayConfig.edge == .top ? innerHeadroom : 0
            let scrollHeadroomLeading: CGFloat = displayConfig.edge == .right ? innerHeadroom : 0
            let scrollHeadroomTrailing: CGFloat = displayConfig.edge == .left ? innerHeadroom : 0

            ScrollView(isVertical ? .vertical : .horizontal, showsIndicators: false) {
                track
                    .background(
                        GeometryReader { geo in
                            let frame = geo.frame(in: .named("StageDockScrollSpace"))
                            let offset = isVertical ? -frame.minY : -frame.minX
                            Color.clear
                                .onAppear {
                                    if abs(scrollOffset - offset) > 0.5 {
                                        scrollOffset = offset
                                        actions.onScrollOffsetChanged?(offset)
                                    }
                                }
                                .onChange(of: offset) { newOffset in
                                    scrollOffset = newOffset
                                    actions.onScrollOffsetChanged?(newOffset)
                                }
                        }
                    )
                    .padding(.top, scrollHeadroomTop)
                    .padding(.bottom, scrollHeadroomBottom)
                    .padding(.leading, scrollHeadroomLeading)
                    .padding(.trailing, scrollHeadroomTrailing)
            }
            .coordinateSpace(name: "StageDockScrollSpace")
            .frame(
                maxWidth: isVertical ? nil : layout.shelfMainLength,
                maxHeight: isVertical ? layout.shelfMainLength : nil
            )
        case .chevron:
            if layout.overflowSlots.isEmpty {
                track
            } else {
                let stack = isVertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
                stack {
                    track
                    Button { showOverflowPopover.toggle() } label: {
                        (isVertical ? Ph.caretDown.bold : Ph.caretRight.bold)
                            .aspectRatio(contentMode: .fit)
                            .frame(width: 14, height: 14)
                            .foregroundStyle(foregroundContrastColor)
                            .padding(4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showOverflowPopover) { overflowPopoverContent }
                }
            }
        }
    }

    private var overflowPopoverContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l10n.t(.hiddenItems)).font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(layout.overflowSlots) { slot in
                        Button {
                            showOverflowPopover = false
                            handleTap(slot)
                        } label: {
                            HStack(spacing: 8) {
                                DockSlotIconRenderer(slot: slot, config: config, size: 22, magnifiedDecodeSize: 22, displayScale: displayScale, isHovered: false)
                                Text(Self.slotLabel(slot)).font(.callout).lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
        .padding(12)
        .frame(width: 240)
    }

    private var trackHStackAlignment: VerticalAlignment { displayConfig.edge == .top ? .top : .bottom }
    private var trackVStackAlignment: HorizontalAlignment { displayConfig.edge == .left ? .leading : .trailing }

    @ViewBuilder
    private func dockTrack(iconSize: Double) -> some View {
        let layoutContainer = isVertical
            ? AnyLayout(VStackLayout(alignment: trackVStackAlignment, spacing: 6))
            : AnyLayout(HStackLayout(alignment: trackHStackAlignment, spacing: 6))

        let bodyContent = layoutContainer {
            ForEach(layout.blocks, id: \.id) { block in
                if block.isSpacer {
                    switch block.spacerMode {
                    case .flexible:
                        Color.clear.frame(
                            width: isVertical ? 1 : layout.flexibleSpacerLength,
                            height: isVertical ? layout.flexibleSpacerLength : 1
                        )
                    case let .fixed(len):
                        Color.clear.frame(width: isVertical ? 1 : CGFloat(len), height: isVertical ? CGFloat(len) : 1)
                    case .none:
                        EmptyView()
                    }
                } else {
                    zoneView(block: block, iconSize: iconSize)
                }
            }
        }

        if layout.usesFloatingIslands && !reduceTransparency {
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 12) {
                    bodyContent
                }
            } else {
                bodyContent
            }
        } else {
            bodyContent
        }
    }

    @ViewBuilder
    private func zoneView(block: ResolvedDockBlock, iconSize: Double) -> some View {
        let stack = isVertical
            ? AnyLayout(VStackLayout(alignment: trackVStackAlignment, spacing: CGFloat(block.gap)))
            : AnyLayout(HStackLayout(alignment: trackHStackAlignment, spacing: CGFloat(block.gap)))

        let content = stack {
            ForEach(block.slots) { slot in
                let effectiveScrollOffset = config.overflowBehavior == .scroll ? scrollOffset : 0
                if case let .workspace(ws, isActive) = slot {
                    MagnifiedWorkspaceSlotView(
                        workspace: ws,
                        isActiveWorkspace: isActive,
                        config: config,
                        displayConfig: displayConfig,
                        displayScale: displayScale,
                        baseSize: iconSize,
                        restingCenter: layout.restingCenters[slot.id].map { $0 - effectiveScrollOffset },
                        pointerState: pointerState,
                        reduceMotion: reduceMotion,
                        actions: actions
                    )
                } else {
                    MagnifiedDockSlotView(
                        slot: slot,
                        config: config,
                        displayConfig: displayConfig,
                        displayScale: displayScale,
                        baseSize: iconSize,
                        restingCenter: layout.restingCenters[slot.id].map { $0 - effectiveScrollOffset },
                        pointerState: pointerState,
                        reduceMotion: reduceMotion,
                        foregroundContrastColor: foregroundContrastColor,
                        onTap: { handleTap(slot) },
                        onHoverIntent: { hovering in handleHoverIntent(for: slot, hovering: hovering) },
                        onDropProviders: { providers in handleSlotDrop(slot: slot, providers: providers) },
                        contextMenuBuilder: { AnyView(slotContextMenu(slot)) },
                        actions: actions
                    )
                }
            }
        }
        .padding(.horizontal, block.island ? (isVertical ? 5 : 9) : 0)
        .padding(.vertical, block.island ? (isVertical ? 9 : 5) : 0)

        let islandRadius = max(12, CGFloat(config.appearance.cornerRadius) * 0.8)
        let islandShape = RoundedRectangle(cornerRadius: islandRadius, style: .continuous)

        if layout.usesFloatingIslands {
            if reduceTransparency {
                content
                    .background(islandShape.fill(Color(NSColor.windowBackgroundColor).opacity(0.95)))
                    .overlay(islandShape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
            } else {
                content
                    .background(
                        liquidGlassBackdrop(
                            shape: islandShape,
                            cornerRadius: islandRadius,
                            tintColor: Color(stageHex: config.appearance.barColorHex),
                            tintOpacity: max(0.03, config.appearance.opacity * 0.68),
                            blurRadius: config.appearance.blurRadius
                        )
                    )
                    .overlay(
                        islandShape.strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(0.28), Color.white.opacity(0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                    )
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 2)
            }
        } else if block.island {
            content.background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(foregroundContrastColor.opacity(0.10)))
        } else {
            content
        }
    }

    @ViewBuilder
    private var dockBackgroundLayer: some View {
        let radius = CGFloat(config.appearance.cornerRadius)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        if reduceTransparency {
            shape.fill(Color(NSColor.windowBackgroundColor).opacity(0.95))
                .overlay(shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
        } else {
            switch config.appearance.materialStyle {
            case .liquidGlass:
                liquidGlassBackdrop(
                    shape: shape,
                    cornerRadius: radius,
                    tintColor: Color(stageHex: config.appearance.barColorHex),
                    tintOpacity: max(0.03, config.appearance.opacity * 0.68),
                    blurRadius: config.appearance.blurRadius
                )
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.30), Color.white.opacity(0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                )
            case .solid:
                ZStack {
                    if config.appearance.opacity < 0.99 && config.appearance.blurRadius > 0.5 {
                        AdjustableGlassBackdropView(
                            cornerRadius: radius,
                            blurRadius: config.appearance.blurRadius,
                            saturation: 1.15
                        )
                    }
                    shape.fill(Color(stageHex: config.appearance.barColorHex).opacity(config.appearance.opacity))
                }
                .overlay(shape.strokeBorder(foregroundContrastColor.opacity(0.14), lineWidth: 1))
            case .oled:
                ZStack {
                    if config.appearance.opacity < 0.99 && config.appearance.blurRadius > 0.5 {
                        AdjustableGlassBackdropView(
                            cornerRadius: radius,
                            blurRadius: config.appearance.blurRadius,
                            saturation: 1.0
                        )
                    }
                    shape.fill(Color.black.opacity(config.appearance.opacity))
                }
                .overlay(shape.strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            }
        }
    }

    @ViewBuilder
    private func liquidGlassBackdrop(
        shape: RoundedRectangle,
        cornerRadius: CGFloat,
        tintColor: Color,
        tintOpacity: Double,
        blurRadius: Double
    ) -> some View {
        if AdjustableBackdropNSView.isDynamicBackdropSupported {
            ZStack {
                AdjustableGlassBackdropView(
                    cornerRadius: cornerRadius,
                    blurRadius: blurRadius,
                    saturation: blurRadius > 1 ? 1.35 : 1.0
                )
                shape.fill(tintColor.opacity(tintOpacity))
            }
        } else if #available(macOS 26.0, *) {
            if blurRadius < 8 {
                shape.fill(Color.clear)
                    .glassEffect(.clear.tint(tintColor.opacity(tintOpacity)), in: shape)
            } else {
                shape.fill(Color.clear)
                    .glassEffect(.regular.tint(tintColor.opacity(tintOpacity)), in: shape)
            }
        } else {
            VisualEffectGlassView()
                .opacity(config.appearance.opacity)
                .clipShape(shape)
        }
    }

    private var foregroundContrastColor: Color {
        guard config.appearance.autoContrast else { return .white }
        if reduceTransparency { return .primary }
        switch config.appearance.materialStyle {
        case .oled: return .white
        case .solid: return LayoutEngine.isLightBackground(hex: config.appearance.barColorHex) ? .black : .white
        case .liquidGlass:
            if config.appearance.opacity > 0.65 && LayoutEngine.isLightBackground(hex: config.appearance.barColorHex) {
                return .black
            }
            return .primary
        }
    }
}

private struct AdjustableGlassBackdropView: NSViewRepresentable {
    let cornerRadius: CGFloat
    let blurRadius: Double
    let saturation: Double

    func makeNSView(context: Context) -> AdjustableBackdropNSView {
        let view = AdjustableBackdropNSView()
        view.update(cornerRadius: cornerRadius, blurRadius: blurRadius, saturation: saturation)
        return view
    }

    func updateNSView(_ nsView: AdjustableBackdropNSView, context: Context) {
        nsView.update(cornerRadius: cornerRadius, blurRadius: blurRadius, saturation: saturation)
    }
}

@MainActor
private final class AdjustableBackdropNSView: NSView {
    static let isDynamicBackdropSupported: Bool = {
        guard NSClassFromString("CABackdropLayer") is CALayer.Type,
              let filterCls = NSClassFromString("CAFilter") as? NSObject.Type
        else { return false }
        return filterCls.responds(to: NSSelectorFromString("filterWithType:"))
    }()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func makeBackingLayer() -> CALayer {
        let layer: CALayer
        if let backdropClass = NSClassFromString("CABackdropLayer") as? CALayer.Type {
            layer = backdropClass.init()
        } else {
            layer = CALayer()
        }
        Self.configureBackdropLayer(layer)
        return layer
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let layer {
            Self.configureBackdropLayer(layer)
        }
    }

    override func layout() {
        super.layout()
        if let layer {
            Self.configureBackdropLayer(layer)
        }
    }

    func update(cornerRadius: CGFloat, blurRadius: Double, saturation: Double) {
        guard let layer else { return }
        Self.configureBackdropLayer(layer)
        layer.cornerRadius = cornerRadius
        layer.cornerCurve = .continuous
        layer.masksToBounds = true
        layer.filters = Self.makeFilters(blurRadius: blurRadius, saturation: saturation)
    }

    private static func configureBackdropLayer(_ layer: CALayer) {
        if layer.responds(to: NSSelectorFromString("setWindowServerAware:")) {
            layer.setValue(true, forKey: "windowServerAware")
        }
        if layer.responds(to: NSSelectorFromString("setUsesGlobalGroupNamespace:")) {
            layer.setValue(true, forKey: "usesGlobalGroupNamespace")
        }
        if layer.responds(to: NSSelectorFromString("setScale:")) {
            layer.setValue(1.0, forKey: "scale")
        }
    }

    private static func makeFilters(blurRadius: Double, saturation: Double) -> [Any] {
        guard let filterCls = NSClassFromString("CAFilter") as? NSObject.Type else { return [] }
        let selector = NSSelectorFromString("filterWithType:")
        guard filterCls.responds(to: selector) else { return [] }

        var filters: [Any] = []
        if blurRadius > 0.2,
           let blur = filterCls.perform(selector, with: "gaussianBlur")?.takeUnretainedValue() as? NSObject
        {
            let inputKeys = (blur.value(forKey: "inputKeys") as? [String]) ?? []
            blur.setValue(blurRadius, forKey: "inputRadius")
            if inputKeys.contains("inputNormalizeEdges") {
                blur.setValue(true, forKey: "inputNormalizeEdges")
            }
            filters.append(blur)
        }
        if abs(saturation - 1.0) > 0.01,
           let sat = filterCls.perform(selector, with: "colorSaturate")?.takeUnretainedValue() as? NSObject
        {
            sat.setValue(saturation, forKey: "inputAmount")
            filters.append(sat)
        }
        return filters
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
