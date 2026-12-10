import AppKit
import LocalIPCKit
import MacSystemKit
import StageDockCore
import StageDockModules
import SwiftUI
import UniformTypeIdentifiers

struct ModulesPermissionsSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var moduleHost: ModuleHostService
    @ObservedObject var moduleRegistry: ModuleRegistryService
    @State private var importError: String?

    init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
        self.moduleHost = viewModel.moduleHost
        self.moduleRegistry = viewModel.moduleRegistry
    }

    var body: some View {
        Form {
            Section("Rejestr mikro-aplikacji (StageDockModules)") {
                HStack {
                    TextField("URL registry.json", text: $viewModel.config.registryURL)
                    Button(moduleRegistry.isRefreshing ? "Pobieranie..." : "Odśwież") {
                        Task {
                            await moduleRegistry.fetchRegistry(from: viewModel.config.registryURL)
                        }
                    }
                    .disabled(moduleRegistry.isRefreshing)
                }

                if let err = moduleRegistry.lastError {
                    Text(err).font(.caption).foregroundStyle(.red)
                }

                if moduleRegistry.availableManifests.isEmpty {
                    Text("Brak pobranych manifestów z rejestru.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(moduleRegistry.availableManifests, id: \.id) { manifest in
                        manifestRow(manifest)
                    }
                }

                ForEach($viewModel.config.installedModules) { $record in
                    HStack {
                        VStack(alignment: .leading) {
                            Text("\(record.name) v\(record.version)")
                                .font(.callout.weight(.medium))
                            Text(record.kind.rawValue)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("Aktywny", isOn: Binding(
                            get: { record.enabled },
                            set: { enabled in
                                record.enabled = enabled
                                moduleRegistry.setModuleEnabled(record, enabled: enabled, socketPath: moduleHost.socketPath)
                            }
                        ))
                        .labelsHidden()
                    }
                }
            }

            Section("Konsola Debug IPC (ostatnie 200 zdarzeń)") {
                HStack {
                    Text("Socket: \(moduleHost.socketPath)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Kopiuj logi") {
                        let text = moduleHost.ipcLogs
                            .map { "[\($0.direction)] \($0.method): \($0.summary)" }
                            .joined(separator: "\n")
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(text, forType: .string)
                    }
                    Button("Wyczyść") {
                        moduleHost.clearLogs()
                    }
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(moduleHost.ipcLogs.reversed()) { entry in
                            Text("[\(entry.direction)] \(entry.method) — \(entry.summary)")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(entry.direction == "ERR" ? .red : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(height: 130)
                .padding(6)
                .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
            }

            Section("Audytor uprawnień macOS") {
                let axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
                let srGranted = PermissionChecker.isScreenRecordingGranted()
                let windowGuardEnabled = viewModel.config.defaultDisplayConfig.windowGuard

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(PermissionChecker.accessibilitySettingsLabel)
                            .font(.callout.weight(.medium))
                        Text(axGranted ? "Przyznano" : "Wymagane dla WindowGuard i kafelkowania")
                            .font(.caption)
                            .foregroundStyle(axGranted ? .green : .orange)
                    }
                    Spacer()
                    Button("Otwórz ustawienia") {
                        _ = PermissionChecker.isAccessibilityTrusted(prompt: true)
                        PermissionChecker.openPrivacySettings(.accessibility)
                    }
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nagrywanie ekranu (Screen Recording)")
                            .font(.callout.weight(.medium))
                        Text(srGranted ? "Przyznano (podgląd okien + Live PiP)" : "Opcjonalne dla miniatur okien")
                            .font(.caption)
                            .foregroundStyle(srGranted ? .green : .secondary)
                    }
                    Spacer()
                    Button("Otwórz ustawienia") {
                        _ = PermissionChecker.requestScreenRecording()
                        PermissionChecker.openPrivacySettings(.screenRecording)
                    }
                }

                if axGranted && !windowGuardEnabled {
                    Text("Uwaga: uprawnienie Accessibility jest aktywne, ale WindowGuard jest wyłączony.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section("Kopia zapasowa i reset") {
                HStack {
                    Button("Eksportuj JSON...") { exportConfig() }
                    Button("Importuj JSON...") { importConfig() }
                    Button("Przywróć domyślne", role: .destructive) {
                        viewModel.resetToDefaults()
                    }
                }

                if let importError {
                    Text(importError).font(.caption).foregroundStyle(.red)
                }

                Button("Przywróć natywny Dock macOS", role: .destructive) {
                    viewModel.nativeDockController.restoreNativeDock()
                }
            }
        }
        .formStyle(.grouped)
    }

    @ViewBuilder
    private func manifestRow(_ manifest: ModuleManifest) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(manifest.name) v\(manifest.version)")
                    .font(.callout.weight(.medium))
                Spacer()
                Button("Zainstaluj / Aktualizuj") {
                    guard let base = URL(string: viewModel.config.registryURL)?.deletingLastPathComponent() else { return }
                    let dl = base.appendingPathComponent(manifest.executable)
                    Task {
                        if let installed = try? await moduleRegistry.installModule(manifest: manifest, downloadURL: dl) {
                            viewModel.config.installedModules.removeAll { $0.id == installed.id }
                            viewModel.config.installedModules.append(installed)
                        }
                    }
                }
                .controlSize(.small)
            }

            if !manifest.homebrewDependencies.isEmpty {
                HStack(spacing: 8) {
                    ForEach(manifest.homebrewDependencies, id: \.formula) { dep in
                        let present = ModuleRegistryService.isHomebrewBinaryInstalled(dep.binaryName)
                        HStack(spacing: 4) {
                            Text("brew: \(dep.formula)")
                                .font(.caption2)
                            if present {
                                Text("OK").font(.caption2.bold()).foregroundStyle(.green)
                            } else {
                                Button("Zainstaluj") {
                                    Task { _ = await moduleRegistry.installHomebrewDependency(dep) }
                                }
                                .controlSize(.mini)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.15), in: Capsule())
                    }
                }
            }
        }
        .padding(.vertical, 3)
    }

    private func exportConfig() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "stagedock-config.json"
        if panel.runModal() == .OK, let url = panel.url, let data = try? viewModel.config.exportJSON() {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                viewModel.config = try StageDockConfig.importJSON(data)
                importError = nil
            } catch {
                importError = "Nie udało się zaimportować: \(error.localizedDescription)"
            }
        }
    }
}
