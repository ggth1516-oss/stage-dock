import StageDockCore
import SwiftUI

enum DockStylePreset: String, CaseIterable, Identifiable {
    case liquidGlass
    case windows11Solid
    case oledPureBlack
    case monochromeMinimal
    case floatingIslands

    var id: String { rawValue }

    @MainActor
    var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .liquidGlass: return l10n.t(.presetLiquidGlass)
        case .windows11Solid: return l10n.t(.presetSolid)
        case .oledPureBlack: return l10n.t(.presetOled)
        case .monochromeMinimal: return l10n.t(.presetMono)
        case .floatingIslands: return l10n.t(.presetIslands)
        }
    }

    @MainActor
    var subtitle: String {
        let l10n = AppLocalization.shared
        switch self {
        case .liquidGlass: return l10n.t(.presetLiquidGlassSub)
        case .windows11Solid: return l10n.t(.presetSolidSub)
        case .oledPureBlack: return l10n.t(.presetOledSub)
        case .monochromeMinimal: return l10n.t(.presetMonoSub)
        case .floatingIslands: return l10n.t(.presetIslandsSub)
        }
    }

    func matches(_ config: StageDockConfig) -> Bool {
        let a = config.appearance
        switch self {
        case .liquidGlass:
            return a.materialStyle == .liquidGlass && !a.monochromeMode && !hasAllIslands(config)
        case .windows11Solid:
            return a.materialStyle == .solid && !a.monochromeMode
        case .oledPureBlack:
            return a.materialStyle == .oled && !a.monochromeMode
        case .monochromeMinimal:
            return a.monochromeMode
        case .floatingIslands:
            return a.materialStyle == .liquidGlass && !a.monochromeMode && hasAllIslands(config)
        }
    }

    private func hasAllIslands(_ config: StageDockConfig) -> Bool {
        let zones = config.blocks.compactMap { block -> DockZone? in
            if case let .zone(z) = block { return z }
            return nil
        }
        return !zones.isEmpty && zones.allSatisfy(\.islandBackground)
    }

    func apply(to config: inout StageDockConfig) {
        switch self {
        case .liquidGlass:
            config.appearance.materialStyle = .liquidGlass
            config.appearance.barColorHex = "#16181D"
            config.appearance.monochromeMode = false
            config.appearance.opacity = 0.86
            config.appearance.blurRadius = 20
            config.appearance.cornerRadius = 18
            setAllZonesIslandBackground(false, in: &config)
        case .windows11Solid:
            config.appearance.materialStyle = .solid
            config.appearance.barColorHex = "#1E222A"
            config.appearance.monochromeMode = false
            config.appearance.opacity = 0.94
            config.appearance.blurRadius = 16
            config.appearance.cornerRadius = 12
            setAllZonesIslandBackground(false, in: &config)
        case .oledPureBlack:
            config.appearance.materialStyle = .oled
            config.appearance.monochromeMode = false
            config.appearance.opacity = 0.98
            config.appearance.cornerRadius = 16
            setAllZonesIslandBackground(false, in: &config)
        case .monochromeMinimal:
            config.appearance.materialStyle = .liquidGlass
            config.appearance.barColorHex = "#16181D"
            config.appearance.monochromeMode = true
            config.appearance.monochromeColorOnHover = true
            config.appearance.blurRadius = 22
            config.appearance.cornerRadius = 14
            setAllZonesIslandBackground(false, in: &config)
        case .floatingIslands:
            config.appearance.materialStyle = .liquidGlass
            config.appearance.barColorHex = "#16181D"
            config.appearance.monochromeMode = false
            config.appearance.blurRadius = 22
            config.appearance.edgeMargin = 14
            config.appearance.cornerRadius = 22
            setAllZonesIslandBackground(true, in: &config)
        }
    }

    private func setAllZonesIslandBackground(_ enabled: Bool, in config: inout StageDockConfig) {
        for i in config.blocks.indices {
            if case var .zone(z) = config.blocks[i] {
                z.islandBackground = enabled
                config.blocks[i] = .zone(z)
            }
        }
    }
}

extension BarStudioSettingsView {
    // MARK: - Studio Tab 2: Style, Material & Blur

    var themeAndMaterialSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCardSection(l10n.t(.themeAndColorsTitle)) {
                HStack(spacing: 8) {
                    ForEach(DockStylePreset.allCases) { preset in
                        presetCard(preset)
                    }
                }
            }

            SettingsCardSection {
                SettingsPickerRow(title: l10n.t(.barMaterial), selection: $viewModel.config.appearance.materialStyle) {
                    Text(l10n.t(.presetLiquidGlass)).tag(MaterialStyle.liquidGlass)
                    Text(l10n.t(.presetSolid)).tag(MaterialStyle.solid)
                    Text("OLED").tag(MaterialStyle.oled)
                }

                if viewModel.config.appearance.materialStyle != .oled {
                    Divider()
                    HStack {
                        Text(l10n.t(.barColor)).font(.callout)
                        Spacer()
                        ColorPicker(
                            "",
                            selection: Binding(
                                get: { Color(stageHex: viewModel.config.appearance.barColorHex) },
                                set: { viewModel.config.appearance.barColorHex = $0.toHexString() }
                            ),
                            supportsOpacity: false
                        )
                        .labelsHidden()
                    }
                }

                if viewModel.config.appearance.materialStyle != .oled {
                    Divider()
                    SettingsSliderRow(
                        title: l10n.t(.blurStrengthTitle),
                        helpKey: .helpBlurStrength,
                        value: $viewModel.config.appearance.blurRadius,
                        range: 0...40,
                        step: 1,
                        defaultValue: 20
                    ) { "\(Int($0.rounded())) pt" }
                }

                Divider()
                SettingsSliderRow(
                    title: l10n.t(.transparency),
                    helpKey: .helpLiquidGlassOpacity,
                    value: $viewModel.config.appearance.opacity,
                    range: 0.3...1.0,
                    step: 0.02,
                    defaultValue: 0.86
                ) { "\(Int(($0 * 100).rounded()))%" }

                Divider()
                SettingsToggleRow(
                    title: l10n.t(.monochromeIcons),
                    helpKey: .helpMonochrome,
                    isOn: $viewModel.config.appearance.monochromeMode
                )

                if viewModel.config.appearance.monochromeMode {
                    Divider()
                    SettingsToggleRow(title: l10n.t(.monochromeHoverColor), isOn: $viewModel.config.appearance.monochromeColorOnHover)
                }

                Divider()
                SettingsToggleRow(title: l10n.t(.autoContrastText), isOn: $viewModel.config.appearance.autoContrast)
            }
        }
    }

    @ViewBuilder
    func presetCard(_ preset: DockStylePreset) -> some View {
        let isSelected = preset.matches(viewModel.config)
        Button {
            preset.apply(to: &viewModel.config)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.16, green: 0.22, blue: 0.34), Color(red: 0.10, green: 0.16, blue: 0.24)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    presetMiniBar(preset)
                        .padding(5)
                }
                .frame(height: 38)

                VStack(alignment: .leading, spacing: 1) {
                    Text(preset.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(preset.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.22), lineWidth: isSelected ? 1.75 : 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    func presetMiniBar(_ preset: DockStylePreset) -> some View {
        let dots = HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2.5).fill(Color.blue.opacity(0.85)).frame(width: 9, height: 9)
            RoundedRectangle(cornerRadius: 2.5).fill(Color.orange.opacity(0.85)).frame(width: 9, height: 9)
            RoundedRectangle(cornerRadius: 2.5).fill(Color.green.opacity(0.85)).frame(width: 9, height: 9)
        }
        .saturation(preset == .monochromeMinimal ? 0 : 1)

        switch preset {
        case .liquidGlass, .monochromeMinimal:
            dots.padding(.horizontal, 7).padding(.vertical, 4)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.25), lineWidth: 0.7))
        case .windows11Solid:
            dots.padding(.horizontal, 7).padding(.vertical, 4)
                .background(Color(stageHex: "#1E222A"), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.15), lineWidth: 0.7))
        case .oledPureBlack:
            dots.padding(.horizontal, 7).padding(.vertical, 4)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.7))
        case .floatingIslands:
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2.5).fill(Color.blue.opacity(0.85)).frame(width: 8, height: 8)
                    .padding(3)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
                RoundedRectangle(cornerRadius: 2.5).fill(Color.purple.opacity(0.85)).frame(width: 8, height: 8)
                    .padding(3)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 4))
            }
        }
    }
}
