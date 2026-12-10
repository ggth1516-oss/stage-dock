import PhosphorSwift
import StageDockCore
import SwiftUI

struct GeneralDisplaySettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var selectedDisplayUUID: String = "__global__"

    var body: some View {
        Form {
            Section("Ekran docelowy") {
                let displays = viewModel.connectedDisplays()
                Picker("Konfiguracja dla:", selection: $selectedDisplayUUID) {
                    Text("Domyślna (Wszystkie monitory)").tag("__global__")
                    ForEach(displays, id: \.uuid) { display in
                        Text(display.name).tag(display.uuid)
                    }
                }

                if selectedDisplayUUID != "__global__" {
                    let hasCustom = viewModel.config.displayConfigs[selectedDisplayUUID] != nil
                    Toggle("Niezależne ustawienia dla tego monitora", isOn: Binding(
                        get: { hasCustom },
                        set: { enabled in
                            if enabled {
                                viewModel.config.displayConfigs[selectedDisplayUUID] = viewModel.config.defaultDisplayConfig
                            } else {
                                viewModel.config.displayConfigs.removeValue(forKey: selectedDisplayUUID)
                            }
                        }
                    ))
                }
            }

            Section("Krawędź ekranu") {
                let binding = currentDisplayBinding
                HStack(spacing: 10) {
                    edgeButton("Dół", edge: .bottom, binding: binding)
                    edgeButton("Lewo", edge: .left, binding: binding)
                    edgeButton("Prawo", edge: .right, binding: binding)
                    edgeButton("Góra", edge: .top, binding: binding)
                }
                .padding(.vertical, 4)
            }

            Section("Zachowanie na ekranie") {
                let binding = currentDisplayBinding
                Toggle("Intellihide (ukrywaj automatycznie)", isOn: binding.intellihide)
                Toggle("WindowGuard (chroń obszar paska przed oknami)", isOn: binding.windowGuard)
                Toggle("Filtruj okna tylko dla bieżącego monitora", isOn: binding.filterWindowsPerMonitor)
                Picker("Domyślny tryb blokady okna", selection: binding.defaultLockMode) {
                    Text("Lock Position").tag(WindowLockMode.lockPosition)
                    Text("Soft-Pin").tag(WindowLockMode.softPin)
                    Text("Live PiP").tag(WindowLockMode.livePiP)
                }
            }

            Section("System") {
                Toggle("Uruchamiaj przy logowaniu (Launch at Login)", isOn: Binding(
                    get: { viewModel.launchAtLogin },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))
            }
        }
        .formStyle(.grouped)
    }

    private var currentDisplayBinding: Binding<DisplayDockConfig> {
        if selectedDisplayUUID == "__global__" {
            return $viewModel.config.defaultDisplayConfig
        }
        return Binding(
            get: { viewModel.config.displayConfigs[selectedDisplayUUID] ?? viewModel.config.defaultDisplayConfig },
            set: { newVal in
                viewModel.config.displayConfigs[selectedDisplayUUID] = newVal
            }
        )
    }

    @ViewBuilder
    private func edgeButton(_ title: String, edge: DisplayEdge, binding: Binding<DisplayDockConfig>) -> some View {
        let selected = binding.wrappedValue.edge == edge
        Button {
            binding.wrappedValue.edge = edge
        } label: {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: 1.5)
                    .frame(width: 54, height: 34)
                    .overlay(alignment: alignmentFor(edge)) {
                        Capsule()
                            .fill(selected ? Color.accentColor : Color.secondary)
                            .frame(
                                width: edge.isVertical ? 4 : 26,
                                height: edge.isVertical ? 18 : 4
                            )
                            .padding(4)
                    }
                Text(title)
                    .font(.caption)
            }
            .padding(8)
            .background(selected ? Color.accentColor.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func alignmentFor(_ edge: DisplayEdge) -> Alignment {
        switch edge {
        case .bottom: .bottom
        case .top: .top
        case .left: .leading
        case .right: .trailing
        }
    }
}

struct AppearanceSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Gotowe style (Presety)") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 10)], spacing: 10) {
                    presetCard("Liquid Glass", subtitle: "Przeźroczysty blur") {
                        viewModel.config.appearance.materialStyle = .liquidGlass
                        viewModel.config.appearance.monochromeMode = false
                        viewModel.config.appearance.opacity = 0.86
                        viewModel.config.appearance.cornerRadius = 18
                    }
                    presetCard("Windows 11 Solid", subtitle: "Jednolita belka") {
                        viewModel.config.appearance.materialStyle = .solid
                        viewModel.config.appearance.barColorHex = "#1E222A"
                        viewModel.config.appearance.monochromeMode = false
                        viewModel.config.appearance.opacity = 0.96
                        viewModel.config.appearance.cornerRadius = 12
                    }
                    presetCard("OLED Pure Black", subtitle: "Głęboka czerń") {
                        viewModel.config.appearance.materialStyle = .oled
                        viewModel.config.appearance.monochromeMode = false
                        viewModel.config.appearance.opacity = 0.98
                        viewModel.config.appearance.cornerRadius = 16
                    }
                    presetCard("Monochrome Minimal", subtitle: "Skala szarości") {
                        viewModel.config.appearance.materialStyle = .liquidGlass
                        viewModel.config.appearance.monochromeMode = true
                        viewModel.config.appearance.monochromeColorOnHover = true
                        viewModel.config.appearance.cornerRadius = 14
                    }
                    presetCard("Floating Islands", subtitle: "Wyspy stref") {
                        viewModel.config.appearance.materialStyle = .liquidGlass
                        viewModel.config.appearance.edgeMargin = 14
                        viewModel.config.appearance.cornerRadius = 22
                        for i in viewModel.config.blocks.indices {
                            if case var .zone(z) = viewModel.config.blocks[i] {
                                z.islandBackground = true
                                viewModel.config.blocks[i] = .zone(z)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Styl i kolorystyka") {
                Picker("Materiał paska", selection: $viewModel.config.appearance.materialStyle) {
                    Text("Liquid Glass").tag(MaterialStyle.liquidGlass)
                    Text("Solid").tag(MaterialStyle.solid)
                    Text("OLED Pure Black").tag(MaterialStyle.oled)
                }

                Toggle("Tryb monochromatyczny (Grayscale)", isOn: $viewModel.config.appearance.monochromeMode)
                if viewModel.config.appearance.monochromeMode {
                    Toggle("Przywróć kolor po najechaniu", isOn: $viewModel.config.appearance.monochromeColorOnHover)
                }

                HStack {
                    TextField("Kolor paska (#RRGGBB)", text: $viewModel.config.appearance.barColorHex)
                    let isLight = LayoutEngine.isLightBackground(hex: viewModel.config.appearance.barColorHex)
                    Text(isLight ? "Jasne tło" : "Ciemne tło")
                        .font(.caption2.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.secondary.opacity(0.18), in: Capsule())
                }
                Toggle("Auto-Contrast tekstu i glifów", isOn: $viewModel.config.appearance.autoContrast)
            }

            Section("Geometria") {
                HStack {
                    Text("Przezroczystość: \(Int(viewModel.config.appearance.opacity * 100))%")
                    Slider(value: $viewModel.config.appearance.opacity, in: 0.3...1.0)
                }
                HStack {
                    Text("Zaokrąglenie rogów: \(Int(viewModel.config.appearance.cornerRadius)) pt")
                    Slider(value: $viewModel.config.appearance.cornerRadius, in: 0...30)
                }
                HStack {
                    Text("Margines od krawędzi: \(Int(viewModel.config.appearance.edgeMargin)) pt")
                    Slider(value: $viewModel.config.appearance.edgeMargin, in: 0...28)
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func presetCard(_ title: String, subtitle: String, apply: @escaping () -> Void) -> some View {
        Button(action: apply) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.caption.weight(.semibold))
                Text(subtitle).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
