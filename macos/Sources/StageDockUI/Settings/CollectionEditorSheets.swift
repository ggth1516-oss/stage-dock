import AppKit
import StageDockCore
import StageDockSystem
import SwiftUI

// MARK: - Dedicated Editor Sheets

struct WorkspaceEditorSheet: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Binding var workspace: WorkspaceDefinition

    @Environment(\.dismiss) private var dismiss
    @State private var showAppPicker = false
    @State private var showIconEditor = false
    @State private var savedLayoutNotice: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Podstawowe") {
                    TextField("Nazwa widoku", text: $workspace.name)
                    ColorPicker(
                        "Kolor wyróżnienia",
                        selection: Binding(
                            get: { Color(stageHex: workspace.colorHex) },
                            set: { workspace.colorHex = $0.toHexString() }
                        ),
                        supportsOpacity: false
                    )
                    Picker("Ikona", selection: Binding(
                        get: { workspace.iconStyle },
                        set: { newStyle in
                            workspace.iconStyle = newStyle
                            workspace.customIcon = nil
                            workspace.customIconName = nil
                            workspace.customImagePath = nil
                        }
                    )) {
                        Text("Brak").tag(WorkspaceIconStyle.none)
                        Text("Mozaika").tag(WorkspaceIconStyle.mosaic)
                        Text("Stos").tag(WorkspaceIconStyle.custom)
                    }
                    HStack {
                        Text("Własna ikona")
                        Spacer()
                        Button("Edytuj ikonę...") {
                            showIconEditor = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    Picker("Układ okien", selection: $workspace.layoutMode) {
                        Text("50/50").tag(WorkspaceLayoutMode.autoGrid5050)
                        Text("60/40").tag(WorkspaceLayoutMode.autoGrid6040)
                        Text("3 kolumny").tag(WorkspaceLayoutMode.autoGrid3Cols)
                        Text("Zapisane okna").tag(WorkspaceLayoutMode.savedFrames)
                    }
                    if workspace.layoutMode == .savedFrames {
                        HStack {
                            Button("Zapisz bieżące pozycje okien") {
                                Task {
                                    let captured = await WorkspaceService.captureCurrentFrames(for: workspace.appBundleIds)
                                    workspace.savedFrames = captured
                                    savedLayoutNotice = captured.isEmpty
                                        ? "Brak widocznych okien do zapisania (sprawdź Dostępność)."
                                        : "Zapisano układ \(captured.count) okien."
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            Spacer()
                            if let savedLayoutNotice {
                                Text(savedLayoutNotice)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Toggle("Tryb Solo (ukryj pozostałe aplikacje)", isOn: $workspace.soloMode)
                }

                Section("Aplikacje w widoku") {
                    if workspace.appBundleIds.isEmpty {
                        Text("Brak przypisanych aplikacji.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(workspace.appBundleIds, id: \.self) { bid in
                            HStack(spacing: 8) {
                                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                                if let cg = IconPipeline.shared.cgImage(
                                    forBundleId: bid,
                                    bundleURL: nil,
                                    pointSize: 20,
                                    displayScale: scale
                                ) {
                                    TrilinearIconView(cgImage: cg, displayScale: scale)
                                        .frame(width: 20, height: 20)
                                }
                                Text(viewModel.appDisplayName(for: bid))
                                Spacer()
                                Button {
                                    workspace.appBundleIds.removeAll { $0 == bid }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button("+ Wybierz aplikacje...") {
                        showAppPicker = true
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Gotowe") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 460, height: 500)
        .sheet(isPresented: $showAppPicker) {
            AppPickerSheet(
                viewModel: viewModel,
                title: "Aplikacje w widoku „\(workspace.name)”",
                mode: .multiSelect(selectedBundleIds: $workspace.appBundleIds)
            )
        }
        .sheet(isPresented: $showIconEditor) {
            CustomIconEditorSheet(
                title: "Ikona widoku: \(workspace.name)",
                initialSpec: workspace.customIcon ?? CustomIconSpec(
                    kind: workspace.customImagePath != nil ? .image : (workspace.customIconName != nil ? .phosphor : .default),
                    glyphName: workspace.customIconName ?? "squares-four",
                    colorHex: workspace.colorHex,
                    imageFileName: workspace.customImagePath
                )
            ) { updated in
                workspace.customIcon = (updated.kind == .default) ? nil : updated
                workspace.customIconName = (updated.kind == .phosphor) ? updated.glyphName : nil
                workspace.colorHex = updated.colorHex ?? workspace.colorHex
                workspace.customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
            }
        }
    }
}

struct DiskFolderEditorSheet: View {
    @Binding var folder: DiskFolderConfig
    @Environment(\.dismiss) private var dismiss
    @State private var showIconEditor = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Folder dysku") {
                    TextField("Nazwa na pasku", text: $folder.name)
                    Picker("Tryb wyświetlania", selection: $folder.displayMode) {
                        Text("Siatka").tag(FolderDisplayMode.grid)
                        Text("Lista").tag(FolderDisplayMode.list)
                    }
                    HStack {
                        Text("Własna ikona")
                        Spacer()
                        Button("Edytuj ikonę...") {
                            showIconEditor = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    ColorPicker(
                        "Kolor akcentu",
                        selection: Binding(
                            get: { Color(stageHex: folder.colorHex) },
                            set: { folder.colorHex = $0.toHexString() }
                        ),
                        supportsOpacity: false
                    )
                    HStack {
                        Text(folder.directoryPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer()
                        Button("Zmień folder...") {
                            let panel = NSOpenPanel()
                            panel.canChooseDirectories = true
                            panel.canChooseFiles = false
                            panel.allowsMultipleSelection = false
                            panel.directoryURL = URL(fileURLWithPath: folder.directoryPath)
                            if panel.runModal() == .OK, let path = panel.url?.path {
                                folder.directoryPath = path
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Gotowe") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 440, height: 350)
        .sheet(isPresented: $showIconEditor) {
            CustomIconEditorSheet(
                title: "Ikona folderu: \(folder.name)",
                defaultFilePath: folder.directoryPath,
                initialSpec: folder.customIcon ?? CustomIconSpec(
                    kind: folder.customImagePath != nil ? .image : .default,
                    glyphName: folder.glyphName,
                    colorHex: folder.colorHex,
                    imageFileName: folder.customImagePath
                )
            ) { updated in
                folder.customIcon = (updated.kind == .default) ? nil : updated
                folder.glyphName = updated.glyphName ?? folder.glyphName
                folder.colorHex = updated.colorHex ?? folder.colorHex
                folder.customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
            }
        }
    }
}

struct AppFolderEditorSheet: View {
    @ObservedObject var viewModel: SettingsViewModel
    @Binding var folder: AppFolderConfig

    @Environment(\.dismiss) private var dismiss
    @State private var showAppPicker = false
    @State private var showIconEditor = false

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Folder aplikacji") {
                    TextField("Nazwa folderu", text: $folder.name)
                    HStack {
                        Text("Ikona i kolor")
                        Spacer()
                        Button("Edytuj ikonę...") {
                            showIconEditor = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    ColorPicker(
                        "Kolor ikony",
                        selection: Binding(
                            get: { Color(stageHex: folder.colorHex) },
                            set: { folder.colorHex = $0.toHexString() }
                        ),
                        supportsOpacity: false
                    )
                }

                Section("Aplikacje w folderze") {
                    if folder.appBundleIds.isEmpty {
                        Text("Brak aplikacji w tym folderze.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(folder.appBundleIds, id: \.self) { bid in
                            HStack(spacing: 8) {
                                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                                if let cg = IconPipeline.shared.cgImage(
                                    forBundleId: bid,
                                    bundleURL: nil,
                                    pointSize: 20,
                                    displayScale: scale
                                ) {
                                    TrilinearIconView(cgImage: cg, displayScale: scale)
                                        .frame(width: 20, height: 20)
                                }
                                Text(viewModel.appDisplayName(for: bid))
                                Spacer()
                                Button {
                                    folder.appBundleIds.removeAll { $0 == bid }
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Button("+ Wybierz aplikacje...") {
                        showAppPicker = true
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Gotowe") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(14)
        }
        .frame(width: 440, height: 450)
        .sheet(isPresented: $showAppPicker) {
            AppPickerSheet(
                viewModel: viewModel,
                title: "Aplikacje w folderze „\(folder.name)”",
                mode: .multiSelect(selectedBundleIds: $folder.appBundleIds)
            )
        }
        .sheet(isPresented: $showIconEditor) {
            CustomIconEditorSheet(
                title: "Ikona folderu: \(folder.name)",
                initialSpec: folder.customIcon ?? CustomIconSpec(
                    kind: folder.customImagePath != nil ? .image : .phosphor,
                    glyphName: folder.glyphName,
                    colorHex: folder.colorHex,
                    imageFileName: folder.customImagePath
                )
            ) { updated in
                folder.customIcon = (updated.kind == .default) ? nil : updated
                folder.glyphName = updated.glyphName ?? folder.glyphName
                folder.colorHex = updated.colorHex ?? folder.colorHex
                folder.customImagePath = (updated.kind == .image) ? updated.imageFileName : nil
            }
        }
    }
}
