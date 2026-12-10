import StageDockCore
import SwiftUI

struct SystemButtonsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Położenie przycisków systemowych") {
                Picker("Umiejscowienie", selection: $viewModel.config.systemButtonsPlacement) {
                    Text("Lewo").tag(SystemButtonsPlacement.left)
                    Text("Prawdziwy środek").tag(SystemButtonsPlacement.trueCenter)
                    Text("Prawo").tag(SystemButtonsPlacement.right)
                    Text("Ukryte").tag(SystemButtonsPlacement.hidden)
                }
                .pickerStyle(.segmented)
            }

            Section("Widoczność przycisków") {
                Toggle("Pokaż przycisk Launchpad", isOn: $viewModel.config.showLaunchpadButton)
                Toggle("Pokaż przycisk Spotlight / Paleta poleceń", isOn: $viewModel.config.showSpotlightButton)
            }
        }
        .formStyle(.grouped)
    }
}

struct IconsWindowsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel

    var body: some View {
        Form {
            Section("Wskaźniki uruchomionych aplikacji") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 8)], spacing: 8) {
                    indicatorCard("Kropki", mode: .dots)
                    indicatorCard("Pigułki", mode: .pills)
                    indicatorCard("Kreska", mode: .underline)
                    indicatorCard("Tło (Win)", mode: .windowsBackground)
                    indicatorCard("Brak", mode: .none)
                }

                Picker("Podświetlenie aktywnej aplikacji", selection: $viewModel.config.indicators.activeAppHighlight) {
                    Text("Brak").tag(ActiveAppHighlight.none)
                    Text("Pigułka").tag(ActiveAppHighlight.pill)
                    Text("Ramka").tag(ActiveAppHighlight.border)
                    Text("Poświata (Glow)").tag(ActiveAppHighlight.glow)
                    Text("Uniesienie (Lift)").tag(ActiveAppHighlight.lift)
                }
            }

            Section("Rozmiar i powiększanie") {
                HStack {
                    Text("Rozmiar ikon: \(Int(viewModel.config.appearance.iconSize)) pt")
                    Slider(value: $viewModel.config.appearance.iconSize, in: 24...64, step: 1)
                }
                HStack {
                    Text("Margines wewnętrzny: \(Int(viewModel.config.appearance.padding)) pt")
                    Slider(value: $viewModel.config.appearance.padding, in: 4...20, step: 1)
                }
                Toggle("Efekt fali powiększenia (Magnification)", isOn: $viewModel.config.appearance.magnificationEnabled)
                if viewModel.config.appearance.magnificationEnabled {
                    HStack {
                        Text("Intensywność: \(Int(viewModel.config.appearance.magnificationIntensity * 100))%")
                        Slider(value: $viewModel.config.appearance.magnificationIntensity, in: 0.1...1.0)
                    }
                }
            }

            Section("Zachowanie okien i przepełnienia") {
                Picker("Przepełnienie paska", selection: $viewModel.config.overflowBehavior) {
                    Text("Auto-skalowanie").tag(OverflowBehavior.autoShrink)
                    Text("Przewijanie").tag(OverflowBehavior.scroll)
                    Text("Menu »").tag(OverflowBehavior.chevron)
                }
                Picker("Grupowanie okien", selection: $viewModel.config.appearance.windowGrouping) {
                    Text("Według aplikacji").tag(WindowGroupingMode.byApp)
                    Text("Osobno dla każdego okna").tag(WindowGroupingMode.perWindow)
                }
                Toggle("Kliknięcie aktywnej aplikacji minimalizuje / ukrywa", isOn: $viewModel.config.appearance.clickToMinimize)
                Toggle("Przygaś zminimalizowane aplikacje", isOn: $viewModel.config.appearance.dimMinimizedApps)
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func indicatorCard(_ title: String, mode: IndicatorMode) -> some View {
        let selected = viewModel.config.indicators.mode == mode
        Button {
            viewModel.config.indicators.mode = mode
        } label: {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
    }
}
