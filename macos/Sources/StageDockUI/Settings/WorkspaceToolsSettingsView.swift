import AppKit
import PhosphorSwift
import StageDockCore
import StageDockSystem
import SwiftUI

/// Tab 3 (`Przestrzeń robocza`): Combines Workspaces (definitions + pill appearance),
/// Dock Folders (disk + app folders + hover delay), and Shelf & Clipboard in 3 clean segmented tabs.
struct WorkspaceToolsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject private var l10n = AppLocalization.shared

    @State private var editingWorkspaceID: String?
    @State private var editingDiskFolderID: String?
    @State private var editingAppFolderID: String?

    var body: some View {
        VStack(spacing: 0) {
            SettingsSubTabHeader(
                selection: $viewModel.workspaceToolsSubTab,
                tabs: WorkspaceToolsSubTab.allCases
            ) { tab in
                Text(tab.title)
            }

            SettingsPageScroll {
                switch viewModel.workspaceToolsSubTab {
                case .workspaces:
                    workspacesListSection
                    workspacePillsSection
                case .folders:
                    foldersListSection
                    foldersBehaviorSection
                case .shelfClipboard:
                    shelfAndClipboardSection
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { editingWorkspaceID != nil },
            set: { if !$0 { editingWorkspaceID = nil } }
        )) {
            if let id = editingWorkspaceID,
               let idx = viewModel.config.workspaces.firstIndex(where: { $0.id == id })
            {
                WorkspaceEditorSheet(viewModel: viewModel, workspace: $viewModel.config.workspaces[idx])
            }
        }
        .sheet(isPresented: Binding(
            get: { editingDiskFolderID != nil },
            set: { if !$0 { editingDiskFolderID = nil } }
        )) {
            if let id = editingDiskFolderID,
               let idx = viewModel.config.diskFolders.firstIndex(where: { $0.id == id })
            {
                DiskFolderEditorSheet(folder: $viewModel.config.diskFolders[idx])
            }
        }
        .sheet(isPresented: Binding(
            get: { editingAppFolderID != nil },
            set: { if !$0 { editingAppFolderID = nil } }
        )) {
            if let id = editingAppFolderID,
               let idx = viewModel.config.appFolders.firstIndex(where: { $0.id == id })
            {
                AppFolderEditorSheet(viewModel: viewModel, folder: $viewModel.config.appFolders[idx])
            }
        }
    }

    // MARK: - Sub-Tab 1: Workspaces

    private var workspacesListSection: some View {
        SettingsCardSection(
            l10n.t(.workspacesSectionTitle),
            footer: l10n.t(.workspacesSectionFooter)
        ) {
            ForEach(viewModel.config.workspaces) { ws in
                workspaceRow(ws)
                Divider()
            }

            Button(l10n.t(.newWorkspaceButton)) {
                let id = "ws-\(UUID().uuidString.prefix(5))"
                let created = WorkspaceDefinition(id: id, name: "\(l10n.t(.sectionWorkspaces)) \(viewModel.config.workspaces.count + 1)")
                viewModel.config.workspaces.append(created)
                editingWorkspaceID = id
            }
        }
    }

    private var workspacePillsSection: some View {
        SettingsCardSection(l10n.t(.systemButtonsAndPillsTitle)) {
            SettingsToggleRow(
                title: l10n.t(.groupFocusTitle),
                helpKey: .helpGroupFocus,
                isOn: $viewModel.config.workspacePillConfig.groupFocusEnabled
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.wsBorderGlow),
                isOn: $viewModel.config.workspacePillConfig.wsShowBorderGlow
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.wsColorDot),
                isOn: $viewModel.config.workspacePillConfig.wsShowColorDot
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.wsShowLabels),
                isOn: $viewModel.config.workspacePillConfig.wsShowLabels
            )
            Divider()
            SettingsSliderRow(
                title: l10n.t(.wsPillRadius),
                value: $viewModel.config.workspacePillConfig.wsPillRadius,
                range: 4...20,
                step: 1,
                defaultValue: 10
            ) { "\(Int($0)) pt" }
        }
    }

    // MARK: - Sub-Tab 2: Folders

    private var foldersListSection: some View {
        SettingsCardSection(
            l10n.t(.foldersSectionTitle),
            footer: l10n.t(.foldersSectionFooter)
        ) {
            ForEach(viewModel.config.diskFolders) { folder in
                diskFolderRow(folder)
                Divider()
            }

            ForEach(viewModel.config.appFolders) { folder in
                appFolderRow(folder)
                Divider()
            }

            HStack(spacing: 12) {
                Button(l10n.t(.addDiskFolderButton)) {
                    if let chosen = pickDirectory(initialPath: NSHomeDirectory()) {
                        let id = "df-\(UUID().uuidString.prefix(5))"
                        let name = URL(fileURLWithPath: chosen).lastPathComponent
                        let created = DiskFolderConfig(
                            id: id,
                            name: name.isEmpty ? "Folder" : name,
                            directoryPath: chosen
                        )
                        viewModel.config.diskFolders.append(created)
                        editingDiskFolderID = id
                    }
                }

                Button(l10n.t(.addAppFolderButton)) {
                    let id = "af-\(UUID().uuidString.prefix(5))"
                    let created = AppFolderConfig(id: id, name: l10n.t(.zoneAppFolders))
                    viewModel.config.appFolders.append(created)
                    editingAppFolderID = id
                }
            }
        }
    }

    private var foldersBehaviorSection: some View {
        SettingsCardSection {
            SettingsToggleRow(
                title: l10n.t(.openFoldersOnHover),
                isOn: $viewModel.config.shelfClipboardConfig.openFoldersOnHover
            )

            if viewModel.config.shelfClipboardConfig.openFoldersOnHover {
                Divider()
                SettingsIntSliderRow(
                    title: l10n.t(.folderHoverDelayTitle),
                    helpKey: .helpFolderHoverDelay,
                    value: $viewModel.config.shelfClipboardConfig.hoverIntentDelayMs,
                    range: 60...500,
                    step: 20,
                    defaultValue: 140
                ) { "\($0) ms" }
            }
        }
    }

    // MARK: - Sub-Tab 3: Shelf & Clipboard

    private var shelfAndClipboardSection: some View {
        SettingsCardSection(
            l10n.t(.shelfAndClipboardTitle),
            footer: l10n.t(.shelfAndClipboardFooter)
        ) {
            SettingsToggleRow(
                title: l10n.t(.enableClipboardMonitor),
                isOn: $viewModel.config.shelfClipboardConfig.clipboardMonitorEnabled
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.persistClipboardHistoryTitle),
                helpKey: .helpClipboardPersist,
                isOn: $viewModel.config.shelfClipboardConfig.persistClipboardHistory
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.captureScreenshotsTitle),
                helpKey: .helpCaptureScreenshots,
                isOn: $viewModel.config.shelfClipboardConfig.captureScreenshotsToClipboard
            )
            Divider()
            SettingsToggleRow(
                title: l10n.t(.shakeToSummonShelfTitle),
                helpKey: .helpShakeShelf,
                isOn: $viewModel.config.shelfClipboardConfig.shakeToSummonShelf
            )
            Divider()
            Stepper(
                l10n.tf(.clipboardLimit, viewModel.config.shelfClipboardConfig.clipboardHistoryLimit),
                value: $viewModel.config.shelfClipboardConfig.clipboardHistoryLimit,
                in: 10...200,
                step: 10
            )
            Divider()
            Stepper(
                l10n.tf(.shelfLimit, viewModel.config.shelfClipboardConfig.shelfMaxItems),
                value: $viewModel.config.shelfClipboardConfig.shelfMaxItems,
                in: 10...200,
                step: 10
            )
            Divider()
            HStack(spacing: 12) {
                Button(l10n.t(.clearShelf)) {
                    viewModel.shelfService.clearShelf()
                }
                Button(l10n.t(.clearClipboard)) {
                    viewModel.shelfService.clearClipboardHistory(keepPinned: false)
                }
            }
        }
    }

    // MARK: - Row Builders

    @ViewBuilder
    private func workspaceRow(_ ws: WorkspaceDefinition) -> some View {
        let appSummary = ws.appBundleIds.isEmpty
            ? l10n.t(.noOpenWindows)
            : ws.appBundleIds.prefix(3).map { viewModel.appDisplayName(for: $0) }.joined(separator: ", ")
            + (ws.appBundleIds.count > 3 ? " +\(ws.appBundleIds.count - 3)" : "")

        HStack(spacing: 12) {
            Button {
                editingWorkspaceID = ws.id
            } label: {
                HStack(spacing: 12) {
                    Circle()
                        .fill(Color(stageHex: ws.colorHex))
                        .frame(width: 11, height: 11)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(ws.name)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.primary)
                        Text("\(appSummary) · \(layoutLabel(ws.layoutMode))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(l10n.t(.edit)) {
                editingWorkspaceID = ws.id
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(role: .destructive) {
                viewModel.config.workspaces.removeAll { $0.id == ws.id }
            } label: {
                Image(systemName: "trash")
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(l10n.t(.delete))
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func diskFolderRow(_ folder: DiskFolderConfig) -> some View {
        HStack(spacing: 12) {
            Button {
                editingDiskFolderID = folder.id
            } label: {
                HStack(spacing: 12) {
                    let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                    if let custom = folder.customIcon, custom.kind == .image, let file = custom.imageFileName,
                       let cg = IconPipeline.shared.customImageCGImage(
                           pathOrFileName: file,
                           pointSize: 24,
                           displayScale: scale,
                           paddingFraction: custom.padding,
                           tintHex: custom.tintEnabled ? (custom.colorHex ?? folder.colorHex) : nil
                       )
                    {
                        TrilinearIconView(cgImage: cg, displayScale: scale)
                            .frame(width: 24, height: 24)
                    } else if let custom = folder.customIcon, custom.kind == .phosphor,
                              let glyph = (custom.glyphName ?? folder.glyphName).nilIfEmpty.flatMap({ PhosphorGlyphResolver.image(named: $0, weight: .fill) })
                    {
                        glyph
                            .aspectRatio(contentMode: .fit)
                            .foregroundStyle(Color(stageHex: custom.colorHex ?? folder.colorHex))
                            .frame(width: 20, height: 20)
                            .frame(width: 24, height: 24)
                    } else if let cg = IconPipeline.shared.cgImage(
                        forFilePath: folder.directoryPath,
                        pointSize: 24,
                        displayScale: scale,
                        cacheKey: "settings-df::\(folder.directoryPath)"
                    ) {
                        TrilinearIconView(cgImage: cg, displayScale: scale)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "folder.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Color(stageHex: folder.colorHex))
                            .frame(width: 24, height: 24)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(folder.name)
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(folder.displayMode == .grid ? l10n.t(.folderGrid) : l10n.t(.folderList))
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.16), in: Capsule())
                        }
                        Text(folder.directoryPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(l10n.t(.edit)) {
                editingDiskFolderID = folder.id
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(role: .destructive) {
                viewModel.config.diskFolders.removeAll { $0.id == folder.id }
            } label: {
                Image(systemName: "trash")
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(l10n.t(.delete))
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func appFolderRow(_ folder: AppFolderConfig) -> some View {
        HStack(spacing: 12) {
            Button {
                editingAppFolderID = folder.id
            } label: {
                HStack(spacing: 12) {
                    let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                    if let custom = folder.customIcon, custom.kind == .image, let file = custom.imageFileName,
                       let cg = IconPipeline.shared.customImageCGImage(
                           pathOrFileName: file,
                           pointSize: 24,
                           displayScale: scale,
                           paddingFraction: custom.padding,
                           tintHex: custom.tintEnabled ? (custom.colorHex ?? folder.colorHex) : nil
                       )
                    {
                        TrilinearIconView(cgImage: cg, displayScale: scale)
                            .frame(width: 24, height: 24)
                    } else if let glyph = (folder.customIcon?.glyphName ?? folder.glyphName).nilIfEmpty.flatMap({
                        PhosphorGlyphResolver.image(named: $0, weight: .fill)
                    }) {
                        glyph
                            .aspectRatio(contentMode: .fit)
                            .foregroundStyle(Color(stageHex: folder.customIcon?.colorHex ?? folder.colorHex))
                            .frame(width: 20, height: 20)
                            .frame(width: 24, height: 24)
                    } else {
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 17))
                            .foregroundStyle(Color(stageHex: folder.colorHex))
                            .frame(width: 24, height: 24)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(folder.name)
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.primary)
                            Text(l10n.t(.sectionApps))
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.secondary.opacity(0.16), in: Capsule())
                        }
                        Text("\(folder.appBundleIds.count) \(l10n.t(.sectionApps).lowercased())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(l10n.t(.edit)) {
                editingAppFolderID = folder.id
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button(role: .destructive) {
                viewModel.config.appFolders.removeAll { $0.id == folder.id }
            } label: {
                Image(systemName: "trash")
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(l10n.t(.delete))
        }
        .padding(.vertical, 2)
    }

    private func layoutLabel(_ mode: WorkspaceLayoutMode) -> String {
        switch mode {
        case .autoGrid5050: "50/50"
        case .autoGrid6040: "60/40"
        case .autoGrid3Cols: "3 cols"
        case .savedFrames: "Saved"
        }
    }

    private func pickDirectory(initialPath: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: initialPath)
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
