import AppKit
import PhosphorSwift
import StageDockCore
import SwiftUI

private struct EditingAppIconTarget: Identifiable {
    let id: String
    var bundleId: String { id }
}

/// Tab 1 (`Twój pasek`): Unified WYSIWYG Bar Studio combining the interactive 1:1 dock stage
/// with 4 concise, centered, zero-scroll Studio tabs (`Zones`, `Style & Blur`, `Dimensions`, `Indicators`).
struct BarStudioSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var l10n = AppLocalization.shared

    @State private var showAppPicker = false
    @State private var appPickerZoneIndex: Int?
    @State private var editingAppIcon: EditingAppIconTarget?
    @State private var draggingZoneItemIndex: Int?

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                LiveDockPreviewCard(viewModel: viewModel)
                    .frame(maxWidth: SettingsLayoutMetrics.contentWidth)

                Picker("", selection: $viewModel.barStudioSubTab) {
                    ForEach(BarStudioSubTab.allCases) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(maxWidth: 540)
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .center)

            Divider()

            SettingsPageScroll {
                switch viewModel.barStudioSubTab {
                case .zones:
                    selectedElementInspector
                case .styleBlur:
                    themeAndMaterialSection
                case .dimensions:
                    dimensionsSection
                case .indicators:
                    indicatorsSection
                    badgesAndLabelsSection
                }
            }
        }
        .onAppear {
            if viewModel.barEditorSelection == nil {
                viewModel.barEditorSelection = viewModel.config.blocks.first.map { .block($0.id) } ?? .systemButtons
            }
        }
        .sheet(isPresented: $showAppPicker) {
            AppPickerSheet(
                viewModel: viewModel,
                title: l10n.t(.chooseAppForZone),
                mode: .singlePick { app in
                    guard let idx = appPickerZoneIndex,
                          viewModel.config.blocks.indices.contains(idx),
                          case var .zone(zone) = viewModel.config.blocks[idx]
                    else { return }
                    let ref = DockItemRef.app(bundleId: app.bundleIdentifier)
                    guard !placedItemsInDock.contains(ref) else { return }
                    zone.items.append(ref)
                    viewModel.config.blocks[idx] = .zone(zone)
                }
            )
        }
        .sheet(item: $editingAppIcon) { target in
            let currentSpec = viewModel.config.customAppIcons[target.bundleId] ?? CustomIconSpec(kind: .default)
            CustomIconEditorSheet(
                title: "\(l10n.t(.iconButton)): \(viewModel.appDisplayName(for: target.bundleId))",
                defaultBundleId: target.bundleId,
                initialSpec: currentSpec
            ) { updated in
                if updated.kind == .default {
                    viewModel.config.customAppIcons.removeValue(forKey: target.bundleId)
                } else {
                    viewModel.config.customAppIcons[target.bundleId] = updated
                }
            }
        }
    }

    // MARK: - Tab 1: Contextual Inspector for Clicked Block / System Cluster

    @ViewBuilder
    private var selectedElementInspector: some View {
        switch viewModel.barEditorSelection {
        case .systemButtons:
            systemButtonsInspector
        case let .block(id):
            if let idx = viewModel.config.blocks.firstIndex(where: { $0.id == id }) {
                blockInspector(at: idx)
            } else if !viewModel.config.blocks.isEmpty {
                blockInspector(at: 0)
            } else {
                systemButtonsInspector
            }
        case nil:
            if !viewModel.config.blocks.isEmpty {
                blockInspector(at: 0)
            } else {
                systemButtonsInspector
            }
        }
    }

    private var systemButtonsInspector: some View {
        SettingsCardSection(l10n.t(.inspectorSystemButtonsTitle)) {
            HStack {
                Text(l10n.t(.systemButtonsPosition)).font(.callout)
                Spacer()
                Picker("", selection: $viewModel.config.systemButtonsPlacement) {
                    Text(l10n.t(.posLeft)).tag(SystemButtonsPlacement.left)
                    Text(l10n.t(.posCenter)).tag(SystemButtonsPlacement.trueCenter)
                    Text(l10n.t(.posRight)).tag(SystemButtonsPlacement.right)
                    Text(l10n.t(.posHidden)).tag(SystemButtonsPlacement.hidden)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 280)
            }

            Divider()
            SettingsToggleRow(title: l10n.t(.showLaunchpadButton), isOn: $viewModel.config.showLaunchpadButton)

            if viewModel.config.showLaunchpadButton {
                Divider()
                SettingsPickerRow(
                    title: l10n.t(.launchpadActionTitle),
                    helpKey: .helpLaunchpadMode,
                    selection: $viewModel.config.launchpadMode
                ) {
                    Text(l10n.t(.launchpadActionStageDockGrid)).tag(LaunchpadActionMode.stageDockGrid)
                    Text(l10n.t(.launchpadActionSystemApps)).tag(LaunchpadActionMode.systemApps)
                }
            }

            Divider()
            SettingsToggleRow(title: l10n.t(.showSpotlightButton), isOn: $viewModel.config.showSpotlightButton)

            if viewModel.config.showSpotlightButton {
                Divider()
                SettingsPickerRow(
                    title: l10n.t(.spotlightActionTitle),
                    helpKey: .helpSpotlightMode,
                    selection: $viewModel.config.spotlightMode
                ) {
                    Text(l10n.t(.spotlightActionPalette)).tag(SpotlightActionMode.stageDockCommandPalette)
                    Text(l10n.t(.spotlightActionSystem)).tag(SpotlightActionMode.systemSpotlight)
                }
            }
        }
    }

    @ViewBuilder
    private func blockInspector(at index: Int) -> some View {
        let block = viewModel.config.blocks[index]

        switch block {
        case var .zone(zone):
            SettingsCardSection(l10n.t(.inspectorZoneTitle)) {
                HStack(spacing: 10) {
                    Text(l10n.t(.zoneName))
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    TextField("", text: Binding(
                        get: { zone.name },
                        set: { newName in
                            zone.name = newName
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 185)

                    Spacer()

                    blockReorderButtons(at: index)

                    Button(l10n.t(.deleteZone), role: .destructive) {
                        viewModel.config.blocks.remove(at: index)
                        viewModel.barEditorSelection = viewModel.config.blocks.first.map { .block($0.id) } ?? .systemButtons
                    }
                    .controlSize(.small)
                }

                Divider()

                HStack(spacing: 16) {
                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(
                            get: { zone.islandBackground },
                            set: { val in
                                zone.islandBackground = val
                                viewModel.config.blocks[index] = .zone(zone)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        Text(l10n.t(.zoneIslandBg)).font(.callout)
                        HelpTipButton(.helpFloatingIslands)
                    }

                    Divider().frame(height: 18)

                    HStack(spacing: 8) {
                        Toggle("", isOn: Binding(
                            get: { zone.collapsed },
                            set: { val in
                                zone.collapsed = val
                                viewModel.config.blocks[index] = .zone(zone)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        Text(l10n.t(.zoneHidden)).font(.callout)
                    }

                    Spacer()
                }

                Divider()

                SettingsSliderRow(
                    title: l10n.t(.zoneItemGap),
                    helpKey: .helpZoneGap,
                    value: Binding(
                        get: { zone.gap },
                        set: { newGap in
                            zone.gap = newGap
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                    ),
                    range: 2...16,
                    step: 1,
                    defaultValue: 6
                ) { "\(Int($0)) pt" }

                Divider()

                HStack(spacing: 10) {
                    Text("\(l10n.t(.zoneItemsLabel)) (\(zone.items.count))")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button(l10n.t(.addAppEllipsis)) {
                        appPickerZoneIndex = index
                        showAppPicker = true
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                    Menu(l10n.t(.insertElementMenu)) {
                        let placed = placedItemsInDock
                        if !viewModel.config.diskFolders.isEmpty {
                            Section(l10n.t(.zoneDiskFolders)) {
                                ForEach(viewModel.config.diskFolders) { folder in
                                    let ref = DockItemRef.diskFolder(id: folder.id)
                                    Button(folder.name) {
                                        zone.items.append(ref)
                                        viewModel.config.blocks[index] = .zone(zone)
                                    }
                                    .disabled(placed.contains(ref))
                                }
                            }
                        }
                        if !viewModel.config.appFolders.isEmpty {
                            Section(l10n.t(.zoneAppFolders)) {
                                ForEach(viewModel.config.appFolders) { folder in
                                    let ref = DockItemRef.appFolder(id: folder.id)
                                    Button(folder.name) {
                                        zone.items.append(ref)
                                        viewModel.config.blocks[index] = .zone(zone)
                                    }
                                    .disabled(placed.contains(ref))
                                }
                            }
                        }
                        if !viewModel.config.installedModules.isEmpty {
                            Section(l10n.t(.zoneModules)) {
                                ForEach(viewModel.config.installedModules) { mod in
                                    let ref = DockItemRef.module(id: mod.id)
                                    Button(mod.name) {
                                        zone.items.append(ref)
                                        viewModel.config.blocks[index] = .zone(zone)
                                    }
                                    .disabled(placed.contains(ref))
                                }
                            }
                        }
                        Divider()
                        Button(l10n.t(.zoneRunningApps)) {
                            zone.items.append(.runningApps)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        .disabled(placed.contains(.runningApps))
                        Button(l10n.t(.zoneWorkspaces)) {
                            zone.items.append(.workspaces)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        .disabled(placed.contains(.workspaces))
                        Button(l10n.t(.zoneShelf)) {
                            zone.items.append(.shelf)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        .disabled(placed.contains(.shelf))
                        Button(l10n.t(.zoneTrash)) {
                            zone.items.append(.trash)
                            viewModel.config.blocks[index] = .zone(zone)
                        }
                        .disabled(placed.contains(.trash))
                        Divider()
                        Button(l10n.t(.spacerAfterZone)) {
                            let id = "spacer-\(UUID().uuidString.prefix(5))"
                            let spacerBlock = DockBlock.spacer(DockSpacer(id: id, mode: .fixed(12)))
                            viewModel.config.blocks.insert(spacerBlock, at: min(index + 1, viewModel.config.blocks.count))
                        }
                    }
                    .fixedSize()
                    .controlSize(.small)
                }

                if zone.items.isEmpty {
                    Text(l10n.t(.zoneEmptyHint))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 155, maximum: 230), spacing: 8)],
                        spacing: 8
                    ) {
                        ForEach(Array(zone.items.enumerated()), id: \.offset) { itemIdx, item in
                            compactZoneItemTile(
                                item: item,
                                itemIdx: itemIdx,
                                zone: zone,
                                blockIndex: index
                            )
                        }
                    }
                }
            }

        case var .spacer(spacer):
            SettingsCardSection(l10n.t(.inspectorSpacerTitle)) {
                HStack(spacing: 12) {
                    Picker(l10n.t(.spacerMode), selection: Binding(
                        get: {
                            switch spacer.mode {
                            case .flexible: return 0
                            case .fixed: return 1
                            }
                        },
                        set: { tag in
                            spacer.mode = (tag == 0) ? .flexible : .fixed(12)
                            viewModel.config.blocks[index] = .spacer(spacer)
                        }
                    )) {
                        Text(l10n.t(.spacerFlexible)).tag(0)
                        Text(l10n.t(.spacerFixed)).tag(1)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 210)

                    Spacer()

                    blockReorderButtons(at: index)

                    Button(l10n.t(.deleteSpacer), role: .destructive) {
                        viewModel.config.blocks.remove(at: index)
                        viewModel.barEditorSelection = viewModel.config.blocks.first.map { .block($0.id) } ?? .systemButtons
                    }
                    .controlSize(.small)
                }

                if case let .fixed(width) = spacer.mode {
                    Divider()
                    SettingsSliderRow(
                        title: l10n.t(.spacerMode),
                        value: Binding(
                            get: { width },
                            set: { newVal in
                                spacer.mode = .fixed(newVal)
                                viewModel.config.blocks[index] = .spacer(spacer)
                            }
                        ),
                        range: 4...80,
                        step: 1,
                        defaultValue: 12
                    ) { "\(Int($0)) pt" }
                }
            }
        }
    }

    @ViewBuilder
    private func compactZoneItemTile(
        item: DockItemRef,
        itemIdx: Int,
        zone: DockZone,
        blockIndex: Int
    ) -> some View {
        HStack(spacing: 7) {
            zoneItemIcon(item)
            Text(itemLabel(item))
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Spacer(minLength: 2)
            if case let .app(bundleId) = item {
                Button {
                    editingAppIcon = EditingAppIconTarget(id: bundleId)
                } label: {
                    Image(systemName: "paintbrush")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .padding(3)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(l10n.t(.iconButton))
            }
            Button {
                var updated = zone
                updated.items.remove(at: itemIdx)
                viewModel.config.blocks[blockIndex] = .zone(updated)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(3)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(l10n.t(.delete))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onDrag {
            draggingZoneItemIndex = itemIdx
            return NSItemProvider(object: "item-\(itemIdx)" as NSString)
        }
        .onDrop(of: [.text], delegate: ZoneItemGridDropDelegate(
            targetIndex: itemIdx,
            draggingIndex: $draggingZoneItemIndex,
            moveAction: { from, to in
                var updated = zone
                let moved = updated.items.remove(at: from)
                updated.items.insert(moved, at: to)
                viewModel.config.blocks[blockIndex] = .zone(updated)
            }
        ))
    }

    @ViewBuilder
    private func blockReorderButtons(at index: Int) -> some View {
        HStack(spacing: 4) {
            Button {
                guard index > 0 else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    viewModel.config.blocks.swapAt(index, index - 1)
                }
            } label: {
                Image(systemName: "chevron.left")
            }
            .controlSize(.small)
            .disabled(index == 0)
            .help(l10n.t(.moveLeft))

            Button {
                guard index + 1 < viewModel.config.blocks.count else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    viewModel.config.blocks.swapAt(index, index + 1)
                }
            } label: {
                Image(systemName: "chevron.right")
            }
            .controlSize(.small)
            .disabled(index + 1 >= viewModel.config.blocks.count)
            .help(l10n.t(.moveRight))
        }
    }

    // MARK: - Tab 3: Dimensions

    private var dimensionsSection: some View {
        SettingsCardSection(l10n.t(.dimensionsAndEffectsTitle)) {
            SettingsSliderRow(
                title: l10n.t(.iconSize),
                value: $viewModel.config.appearance.iconSize,
                range: 24...64,
                step: 1,
                defaultValue: 46
            ) { "\(Int($0)) pt" }

            Divider()
            SettingsToggleRow(title: l10n.t(.waveMagnification), isOn: $viewModel.config.appearance.magnificationEnabled)

            if viewModel.config.appearance.magnificationEnabled {
                Divider()
                SettingsSliderRow(
                    title: l10n.t(.magnificationStrength),
                    value: $viewModel.config.appearance.magnificationIntensity,
                    range: 0.1...1.0,
                    step: 0.05,
                    defaultValue: 0.45
                ) { "\(Int(($0 * 100).rounded()))%" }
            }

            Divider()
            SettingsSliderRow(
                title: l10n.t(.cornerRadius),
                value: $viewModel.config.appearance.cornerRadius,
                range: 0...30,
                step: 1,
                defaultValue: 18
            ) { "\(Int($0)) pt" }

            Divider()
            SettingsSliderRow(
                title: l10n.t(.screenEdgeMargin),
                value: $viewModel.config.appearance.edgeMargin,
                range: 0...28,
                step: 1,
                defaultValue: 8
            ) { "\(Int($0)) pt" }

            Divider()
            SettingsSliderRow(
                title: l10n.t(.innerBarPadding),
                value: $viewModel.config.appearance.padding,
                range: 4...20,
                step: 1,
                defaultValue: 10
            ) { "\(Int($0)) pt" }

            Divider()
            SettingsPickerRow(
                title: l10n.t(.overflowBehavior),
                helpKey: .helpOverflowBehavior,
                selection: $viewModel.config.overflowBehavior
            ) {
                Text(l10n.t(.overflowAutoShrink)).tag(OverflowBehavior.autoShrink)
                Text(l10n.t(.overflowScroll)).tag(OverflowBehavior.scroll)
                Text(l10n.t(.overflowChevron)).tag(OverflowBehavior.chevron)
            }
        }
    }

    // MARK: - Tab 4: Indicators & Labels

    private var indicatorsSection: some View {
        SettingsCardSection(l10n.t(.indicatorsTitle)) {
            HStack(spacing: 8) {
                indicatorCard(l10n.t(.indicatorDots), mode: .dots)
                indicatorCard(l10n.t(.indicatorPills), mode: .pills)
                indicatorCard(l10n.t(.indicatorUnderline), mode: .underline)
                indicatorCard(l10n.t(.indicatorWindowsBg), mode: .windowsBackground)
                indicatorCard(l10n.t(.indicatorNone), mode: .none)
            }

            Divider()
            SettingsPickerRow(title: l10n.t(.activeAppHighlight), selection: $viewModel.config.indicators.activeAppHighlight) {
                Text(l10n.t(.highlightNone)).tag(ActiveAppHighlight.none)
                Text(l10n.t(.highlightPill)).tag(ActiveAppHighlight.pill)
                Text(l10n.t(.highlightBorder)).tag(ActiveAppHighlight.border)
                Text(l10n.t(.highlightGlow)).tag(ActiveAppHighlight.glow)
                Text(l10n.t(.highlightLift)).tag(ActiveAppHighlight.lift)
            }
        }
    }

    private var badgesAndLabelsSection: some View {
        SettingsCardSection {
            SettingsToggleRow(
                title: l10n.t(.showAppBadgesTitle),
                helpKey: .helpAppBadges,
                isOn: $viewModel.config.showAppBadges
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.showHoverLabelsTitle),
                helpKey: .helpHoverLabels,
                isOn: $viewModel.config.appearance.showHoverLabels
            )
        }
    }

    @ViewBuilder
    private func indicatorCard(_ title: String, mode: IndicatorMode) -> some View {
        let selected = viewModel.config.indicators.mode == mode
        Button {
            viewModel.config.indicators.mode = mode
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    if mode == .windowsBackground {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.accentColor.opacity(0.22))
                            .frame(width: 28, height: 28)
                    }
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.secondary.opacity(0.35))
                        .frame(width: 20, height: 20)
                }
                .frame(height: 28)

                Group {
                    switch mode {
                    case .dots:
                        Circle().fill(Color.accentColor).frame(width: 5, height: 5)
                    case .pills:
                        Capsule().fill(Color.accentColor).frame(width: 14, height: 4)
                    case .underline:
                        RoundedRectangle(cornerRadius: 1).fill(Color.accentColor).frame(width: 20, height: 3)
                    case .windowsBackground, .none:
                        Color.clear.frame(height: 5)
                    }
                }

                Text(title)
                    .font(.caption.weight(selected ? .semibold : .regular))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: selected ? 1.5 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func zoneItemIcon(_ item: DockItemRef) -> some View {
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        switch item {
        case let .app(bundleId):
            let spec = viewModel.config.customAppIcons[bundleId]
            if let spec, spec.kind == .image, let file = spec.imageFileName,
               let cg = IconPipeline.shared.customImageCGImage(
                   pathOrFileName: file,
                   pointSize: 18,
                   displayScale: scale,
                   paddingFraction: spec.padding,
                   tintHex: spec.tintEnabled ? spec.colorHex : nil
               )
            {
                TrilinearIconView(cgImage: cg, displayScale: scale).frame(width: 18, height: 18)
            } else if let spec, spec.kind == .phosphor, let glyphName = spec.glyphName,
                      let img = PhosphorGlyphResolver.image(named: glyphName, weight: .fill)
            {
                img.aspectRatio(contentMode: .fit)
                    .foregroundStyle(spec.colorHex.map { Color(stageHex: $0) } ?? .primary)
                    .frame(width: 16, height: 16)
            } else if let cg = IconPipeline.shared.cgImage(forBundleId: bundleId, bundleURL: nil, pointSize: 18, displayScale: scale) {
                TrilinearIconView(cgImage: cg, displayScale: scale).frame(width: 18, height: 18)
            } else {
                Ph.appWindow.regular.frame(width: 16, height: 16)
            }
        case .runningApps:
            Ph.browsers.regular.frame(width: 16, height: 16)
        case .workspaces:
            Ph.squaresFour.regular.frame(width: 16, height: 16)
        case let .appFolder(id):
            let folder = viewModel.config.appFolders.first(where: { $0.id == id })
            let glyph = folder.flatMap { PhosphorGlyphResolver.image(named: $0.glyphName, weight: .fill) } ?? Ph.folderSimpleUser.regular
            glyph.frame(width: 16, height: 16)
                .foregroundStyle(folder.map { Color(stageHex: $0.colorHex) } ?? .primary)
        case let .diskFolder(id):
            let folder = viewModel.config.diskFolders.first(where: { $0.id == id })
            let glyph = folder.flatMap { PhosphorGlyphResolver.image(named: $0.glyphName, weight: .fill) } ?? Ph.folderOpen.regular
            glyph.frame(width: 16, height: 16)
                .foregroundStyle(folder.map { Color(stageHex: $0.colorHex) } ?? .primary)
        case .shelf:
            Ph.tray.regular.frame(width: 16, height: 16)
        case .trash:
            Ph.trash.regular.frame(width: 16, height: 16)
        case .module:
            Ph.cube.regular.frame(width: 16, height: 16)
        }
    }

    private var placedItemsInDock: Set<DockItemRef> {
        Set(viewModel.config.blocks.flatMap { block -> [DockItemRef] in
            guard case let .zone(zone) = block else { return [] }
            return zone.items
        })
    }

    private func itemLabel(_ item: DockItemRef) -> String {
        switch item {
        case let .app(bundleId): viewModel.appDisplayName(for: bundleId)
        case .runningApps: l10n.t(.zoneRunningApps)
        case .workspaces: l10n.t(.zoneWorkspaces)
        case let .appFolder(id): viewModel.config.appFolders.first(where: { $0.id == id })?.name ?? id
        case let .diskFolder(id): viewModel.config.diskFolders.first(where: { $0.id == id })?.name ?? id
        case .shelf: l10n.t(.zoneShelf)
        case .trash: l10n.t(.zoneTrash)
        case let .module(id): viewModel.config.installedModules.first(where: { $0.id == id })?.name ?? id
        }
    }
}

private struct ZoneItemGridDropDelegate: DropDelegate {
    let targetIndex: Int
    @Binding var draggingIndex: Int?
    let moveAction: (Int, Int) -> Void

    func performDrop(info: DropInfo) -> Bool {
        draggingIndex = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let from = draggingIndex, from != targetIndex else { return }
        withAnimation(.easeInOut(duration: 0.14)) {
            moveAction(from, targetIndex)
            draggingIndex = targetIndex
        }
    }
}
