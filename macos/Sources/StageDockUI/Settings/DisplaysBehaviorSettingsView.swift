import StageDockCore
import SwiftUI

/// Tab 3: Displays & Edge placement paired with Windows & Click interactions in clean segmented sub-tabs.
struct DisplaysBehaviorSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var l10n = AppLocalization.shared

    @State var selectedDisplayUUID: String = "__global__"

    var body: some View {
        VStack(spacing: 0) {
            SettingsSubTabHeader(
                selection: $viewModel.displaysBehaviorSubTab,
                tabs: DisplaysBehaviorSubTab.allCases
            ) { tab in
                Text(tab.title)
            }

            SettingsPageScroll {
                switch viewModel.displaysBehaviorSubTab {
                case .displaysEdge:
                    displaysAndEdgeSection
                case .windowsClicks:
                    windowsAndClicksSection
                }
            }
        }
        .onAppear {
            viewModel.refreshNativeDockState()
        }
    }

    // MARK: - Sub-Tab 2: Windows & Clicks

    private var windowsAndClicksSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCardSection(l10n.t(.iconsAndFoldersBehaviorTitle)) {
                SettingsToggleRow(
                    title: l10n.t(.clickActiveMinimizesHides),
                    isOn: $viewModel.config.appearance.clickToMinimize
                )
                Divider()
                SettingsToggleRow(
                    title: l10n.t(.dimMinimizedApps),
                    isOn: $viewModel.config.appearance.dimMinimizedApps
                )
                Divider()
                SettingsToggleRow(
                    title: l10n.t(.windowPreviewOnHoverTitle),
                    helpKey: .helpWindowPreviewOnHover,
                    isOn: $viewModel.config.appearance.showWindowPreviewOnHover
                )

                if viewModel.config.appearance.showWindowPreviewOnHover {
                    Divider()
                    SettingsIntSliderRow(
                        title: l10n.t(.windowPreviewDelayTitle),
                        value: $viewModel.config.appearance.windowPreviewDelayMs,
                        range: 80...600,
                        step: 20,
                        defaultValue: 220
                    ) { "\($0) ms" }
                }

                Divider()
                SettingsToggleRow(
                    title: l10n.t(.protectQuitTitle),
                    helpKey: .helpProtectQuit,
                    isOn: $viewModel.config.protectQuitShortcut
                )
            }

            SettingsCardSection(l10n.t(.windowMgmtAndAnimationsTitle)) {
                SettingsPickerRow(
                    title: l10n.t(.windowGroupingTitle),
                    helpKey: .helpWindowGrouping,
                    selection: $viewModel.config.appearance.windowGrouping
                ) {
                    Text(l10n.t(.groupingByApp)).tag(WindowGroupingMode.byApp)
                    Text(l10n.t(.groupingPerWindow)).tag(WindowGroupingMode.perWindow)
                }
                Divider()
                SettingsToggleRow(
                    title: l10n.t(.animateTilingTitle),
                    isOn: $viewModel.config.appearance.windowAnimationsEnabled
                )
                Divider()
                SettingsPickerRow(
                    title: l10n.t(.minimizeEffectTitle),
                    selection: $viewModel.config.appearance.minimizeEffect
                ) {
                    Text(l10n.t(.minimizeScale)).tag(WindowMinimizeEffect.scale)
                    Text(l10n.t(.minimizeGenie)).tag(WindowMinimizeEffect.genie)
                }
            }
        }
    }
}
