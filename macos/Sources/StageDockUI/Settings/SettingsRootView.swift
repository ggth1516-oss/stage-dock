import SwiftUI

public struct SettingsRootView: View {
    @ObservedObject public var viewModel: SettingsViewModel
    @ObservedObject private var l10n = AppLocalization.shared

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    private var matchingSections: [SettingsSection] {
        let q = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return SettingsSection.allCases }
        let matched = SettingsSection.allCases.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.searchKeywords.localizedCaseInsensitiveContains(q)
        }
        return matched.isEmpty ? SettingsSection.allCases : matched
    }

    public var body: some View {
        let _ = l10n.language
        NavigationSplitView {
            List(matchingSections, selection: $viewModel.selectedSection) { section in
                Label(section.title, systemImage: section.symbolName)
                    .lineLimit(1)
                    .padding(.vertical, 4)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .searchable(text: $viewModel.searchQuery, prompt: l10n.t(.settingsSearchPlaceholder))
            .navigationSplitViewColumnWidth(min: 205, ideal: 225, max: 260)
        } detail: {
            detailView(for: viewModel.selectedSection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(viewModel.selectedSection.title)
        }
        .frame(minWidth: 880, minHeight: 620)
        .onChange(of: viewModel.searchQuery) { newQuery in
            let matches = matchingSections
            if !matches.contains(viewModel.selectedSection), let first = matches.first {
                viewModel.selectedSection = first
            }
            viewModel.applySearchSubTabHint(for: newQuery)
        }
    }

    @ViewBuilder
    private func detailView(for section: SettingsSection) -> some View {
        switch section {
        case .barStudio:
            BarStudioSettingsView(viewModel: viewModel)
        case .behaviorAndDisplays:
            DisplaysBehaviorSettingsView(viewModel: viewModel)
        case .workspaceTools:
            WorkspaceToolsSettingsView(viewModel: viewModel)
        case .shortcuts:
            ShortcutsSettingsView()
        case .systemAndAddons:
            ModulesSystemSettingsView(viewModel: viewModel)
        }
    }
}
