import StageDockCore
import SwiftUI

struct WorkspacesSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var newBundleInput = ""

    var body: some View {
        Form {
            Section("Globalne pigułki Wspólnych Widoków") {
                Toggle("Podświetlenie i ramka", isOn: $viewModel.config.workspacePillConfig.wsShowBorderGlow)
                Toggle("Kolorowa kropka", isOn: $viewModel.config.workspacePillConfig.wsShowColorDot)
                Toggle("Nazwy na pasku", isOn: $viewModel.config.workspacePillConfig.wsShowLabels)
                Toggle("Group Focus (podnoś wszystkie okna razem)", isOn: $viewModel.config.workspacePillConfig.groupFocusEnabled)
                HStack {
                    Text("Zaokrąglenie pigułki: \(Int(viewModel.config.workspacePillConfig.wsPillRadius)) pt")
                    Slider(value: $viewModel.config.workspacePillConfig.wsPillRadius, in: 4...20, step: 1)
                }
            }

            Section {
                ForEach($viewModel.config.workspaces) { $ws in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField("Nazwa", text: $ws.name)
                            TextField("Kolor #RRGGBB", text: $ws.colorHex)
                                .frame(width: 100)
                            Button("Usuń", role: .destructive) {
                                viewModel.config.workspaces.removeAll { $0.id == ws.id }
                            }
                        }

                        HStack {
                            Picker("Ikona", selection: $ws.iconStyle) {
                                Text("Brak").tag(WorkspaceIconStyle.none)
                                Text("Mozaika").tag(WorkspaceIconStyle.mosaic)
                                Text("Własna").tag(WorkspaceIconStyle.custom)
                            }
                            Picker("Układ", selection: $ws.layoutMode) {
                                Text("50/50").tag(WorkspaceLayoutMode.autoGrid5050)
                                Text("60/40").tag(WorkspaceLayoutMode.autoGrid6040)
                                Text("3 kolumny").tag(WorkspaceLayoutMode.autoGrid3Cols)
                                Text("Zapisane okna").tag(WorkspaceLayoutMode.savedFrames)
                            }
                        }

                        Toggle("Tryb Solo (ukryj pozostałe aplikacje)", isOn: $ws.soloMode)
                        Text("Aplikacje: \(ws.appBundleIds.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                Button("+ Nowy Wspólny Widok") {
                    let id = "ws-\(UUID().uuidString.prefix(5))"
                    viewModel.config.workspaces.append(
                        WorkspaceDefinition(id: id, name: "Widok \(viewModel.config.workspaces.count + 1)")
                    )
                }
            } header: {
                Text("Zdefiniowane Wspólne Widoki")
            }
        }
        .formStyle(.grouped)
    }
}

struct FoldersShelfSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @State private var newFolderPath = NSHomeDirectory() + "/Documents"

    var body: some View {
        Form {
            Section("Zachowanie folderów") {
                Toggle("Otwieraj foldery po najechaniu (Hover, 140 ms)", isOn: $viewModel.config.shelfClipboardConfig.openFoldersOnHover)
            }

            Section("Foldery dysku") {
                ForEach($viewModel.config.diskFolders) { $folder in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            TextField("Nazwa", text: $folder.name)
                            TextField("Kolor", text: $folder.colorHex).frame(width: 90)
                            Picker("Widok", selection: $folder.displayMode) {
                                Text("Lista").tag(FolderDisplayMode.list)
                                Text("Siatka").tag(FolderDisplayMode.grid)
                            }
                            .frame(width: 140)
                        }
                        TextField("Ścieżka", text: $folder.directoryPath)
                            .font(.caption)
                        HStack {
                            TextField("Glif Phosphor", text: $folder.glyphName)
                            TextField("Własny obraz (opcjonalnie)", text: Binding(
                                get: { folder.customImagePath ?? "" },
                                set: { folder.customImagePath = $0.isEmpty ? nil : $0 }
                            ))
                            Button("Usuń", role: .destructive) {
                                viewModel.config.diskFolders.removeAll { $0.id == folder.id }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }

                HStack {
                    TextField("Ścieżka nowego folderu", text: $newFolderPath)
                    Button("+ Dodaj folder dysku") {
                        let id = "df-\(UUID().uuidString.prefix(5))"
                        let name = URL(fileURLWithPath: newFolderPath).lastPathComponent
                        viewModel.config.diskFolders.append(
                            DiskFolderConfig(id: id, name: name.isEmpty ? "Folder" : name, directoryPath: newFolderPath)
                        )
                    }
                }
            }

            Section("Foldery aplikacji") {
                ForEach($viewModel.config.appFolders) { $folder in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            TextField("Nazwa", text: $folder.name)
                            TextField("Kolor", text: $folder.colorHex).frame(width: 90)
                            TextField("Glif", text: $folder.glyphName).frame(width: 90)
                            Button("Usuń", role: .destructive) {
                                viewModel.config.appFolders.removeAll { $0.id == folder.id }
                            }
                        }
                        Text("Aplikacje: \(folder.appBundleIds.joined(separator: ", "))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Button("+ Dodaj folder aplikacji") {
                    let id = "af-\(UUID().uuidString.prefix(5))"
                    viewModel.config.appFolders.append(AppFolderConfig(id: id, name: "Nowy folder"))
                }
            }

            Section("Półka i historia schowka") {
                Stepper(
                    "Limit wpisów schowka: \(viewModel.config.shelfClipboardConfig.clipboardHistoryLimit)",
                    value: $viewModel.config.shelfClipboardConfig.clipboardHistoryLimit,
                    in: 10...200,
                    step: 10
                )
                Stepper(
                    "Limit plików na półce: \(viewModel.config.shelfClipboardConfig.shelfMaxItems)",
                    value: $viewModel.config.shelfClipboardConfig.shelfMaxItems,
                    in: 10...200,
                    step: 10
                )
            }
        }
        .formStyle(.grouped)
    }
}
