import SwiftUI

public struct SettingsRootView: View {
    @ObservedObject public var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationSplitView {
            List(SettingsSection.allCases, selection: $viewModel.selectedSection) { section in
                Label(section.title, systemImage: section.symbolName)
                    .tag(section)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 205, ideal: 225, max: 260)
        } detail: {
            detailView(for: viewModel.selectedSection)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 780, minHeight: 520)
    }

    @ViewBuilder
    private func detailView(for section: SettingsSection) -> some View {
        switch section {
        case .generalDisplay:
            GeneralDisplaySettingsView(viewModel: viewModel)
        case .appearance:
            AppearanceSettingsView(viewModel: viewModel)
        case .zonesEditor:
            ZonesEditorSettingsView(viewModel: viewModel)
        case .systemButtons:
            SystemButtonsSettingsView(viewModel: viewModel)
        case .iconsWindows:
            IconsWindowsSettingsView(viewModel: viewModel)
        case .workspaces:
            WorkspacesSettingsView(viewModel: viewModel)
        case .foldersShelf:
            FoldersShelfSettingsView(viewModel: viewModel)
        case .modulesPermissions:
            ModulesPermissionsSettingsView(viewModel: viewModel)
        }
    }
}
