import AppKit
import LocalIPCKit
import MacSystemKit
import StageDockCore
import StageDockModules
import SwiftUI
import UniformTypeIdentifiers

/// Tab 7: Language, startup, macOS permissions, add-on modules, backup, and developer diagnostics
/// organized into 3 compact segmented sub-tabs with zero long scrolling.
struct ModulesSystemSettingsView: View {
    @ObservedObject var viewModel: SettingsViewModel
    @ObservedObject var moduleHost: ModuleHostService
    @ObservedObject var moduleRegistry: ModuleRegistryService
    @ObservedObject private var l10n = AppLocalization.shared

    @State private var statusBanner: (message: String, isError: Bool)?
    @State private var showDeveloperDiagnostics = false
    @State private var showResetConfirmation = false
    @State private var axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
    @State private var srGranted = PermissionChecker.isScreenRecordingGranted()

    init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
        self.moduleHost = viewModel.moduleHost
        self.moduleRegistry = viewModel.moduleRegistry
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsSubTabHeader(
                selection: $viewModel.systemAddonsSubTab,
                tabs: SystemAddonsSubTab.allCases
            ) { tab in
                Text(tab.title)
            }

            SettingsPageScroll {
                switch viewModel.systemAddonsSubTab {
                case .generalPermissions:
                    generalAndPermissionsSection
                case .addons:
                    addonsSection
                case .backupDiagnostics:
                    backupAndDiagnosticsSection
                }
            }
        }
        .alert(l10n.t(.restoreDefaultsConfirmTitle), isPresented: $showResetConfirmation) {
            Button(l10n.t(.cancel), role: .cancel) {}
            Button(l10n.t(.restoreDefaults), role: .destructive) {
                viewModel.resetToDefaults()
                statusBanner = (l10n.t(.restoreDefaults), false)
            }
        } message: {
            Text(l10n.t(.restoreDefaultsConfirmMessage))
        }
        .onAppear {
            refreshPermissions()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                refreshPermissions()
            }
        }
    }

    // MARK: - Sub-Tab 1: General & Permissions

    private var generalAndPermissionsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCardSection(
                l10n.t(.languageSectionTitle),
                footer: l10n.t(.languageExtensibleNote)
            ) {
                SettingsPickerRow(
                    title: l10n.t(.languagePickerTitle),
                    selection: $viewModel.config.language
                ) {
                    Text(l10n.t(.languageAutoOption)).tag(AppLanguage.system)
                    Text(l10n.t(.languagePolishOption)).tag(AppLanguage.pl)
                    Text(l10n.t(.languageEnglishOption)).tag(AppLanguage.en)
                }
            }

            SettingsCardSection(l10n.t(.startupAndWizardTitle)) {
                SettingsToggleRow(
                    title: l10n.t(.launchAtLoginTitle),
                    isOn: Binding(
                        get: { viewModel.launchAtLogin },
                        set: { viewModel.setLaunchAtLogin($0) }
                    )
                )
                Divider()
                HStack {
                    Text(l10n.t(.initialSetupWizard)).font(.callout)
                    Spacer()
                    Button(l10n.t(.runSetupWizardEllipsis)) {
                        viewModel.onOpenOnboarding()
                    }
                    .buttonStyle(.bordered)
                }
            }

            SettingsCardSection(l10n.t(.permissionsSectionTitle)) {
                permissionRow(
                    title: l10n.t(.accessibilityLabel),
                    reason: l10n.t(.axPermissionReason),
                    helpKey: .helpAccessibility,
                    isGranted: axGranted,
                    grantedText: l10n.t(.statusGranted)
                ) {
                    _ = PermissionChecker.isAccessibilityTrusted(prompt: true)
                    PermissionChecker.openPrivacySettings(.accessibility)
                }

                Divider()

                permissionRow(
                    title: l10n.t(.screenRecordingLabel),
                    reason: l10n.t(.srPermissionReason),
                    helpKey: .helpScreenRecording,
                    isGranted: srGranted,
                    grantedText: l10n.t(.statusGranted)
                ) {
                    _ = PermissionChecker.requestScreenRecording()
                    PermissionChecker.openPrivacySettings(.screenRecording)
                }
            }
        }
    }

    // MARK: - Sub-Tab 2: Add-ons (Modules)

    private var addonsSection: some View {
        SettingsCardSection(
            l10n.t(.addonsModulesTitle),
            footer: l10n.t(.addonsModulesFooter)
        ) {
            if viewModel.config.installedModules.isEmpty && moduleRegistry.availableManifests.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "puzzlepiece.extension")
                        .font(.system(size: 28))
                        .foregroundStyle(.secondary)
                    Text(l10n.t(.noInstalledAddons))
                        .font(.callout.weight(.medium))
                    Button(moduleRegistry.isRefreshing ? l10n.t(.checkingUpdates) : l10n.t(.checkAvailableAddons)) {
                        Task {
                            await moduleRegistry.fetchRegistry(from: viewModel.config.registryURL)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(moduleRegistry.isRefreshing)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            } else {
                ForEach($viewModel.config.installedModules) { $record in
                    HStack(spacing: 12) {
                        Image(systemName: "puzzlepiece.extension.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(record.enabled ? Color.accentColor : .secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.name)
                                .font(.callout.weight(.medium))
                            Text("v\(record.version) · \(record.kind == .lightweight ? "Widget" : "Companion")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Toggle("", isOn: Binding(
                            get: { record.enabled },
                            set: { enabled in
                                record.enabled = enabled
                                moduleRegistry.setModuleEnabled(record, enabled: enabled, socketPath: moduleHost.socketPath)
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)

                        Button(role: .destructive) {
                            let moduleID = record.id
                            moduleRegistry.uninstallModule(id: moduleID)
                            viewModel.config.installedModules.removeAll { $0.id == moduleID }
                            for i in viewModel.config.blocks.indices {
                                if case var .zone(zone) = viewModel.config.blocks[i] {
                                    zone.items.removeAll { $0 == .module(id: moduleID) }
                                    viewModel.config.blocks[i] = .zone(zone)
                                }
                            }
                        } label: {
                            Image(systemName: "trash")
                                .frame(width: 18, height: 18)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help(l10n.t(.delete))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                }

                ForEach(moduleRegistry.availableManifests, id: \.id) { manifest in
                    manifestCard(manifest)
                    Divider()
                }

                Button(moduleRegistry.isRefreshing ? l10n.t(.checkingUpdates) : l10n.t(.checkAddonUpdates)) {
                    Task {
                        await moduleRegistry.fetchRegistry(from: viewModel.config.registryURL)
                    }
                }
                .controlSize(.small)
                .disabled(moduleRegistry.isRefreshing)
            }

            if let err = moduleRegistry.lastError {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - Sub-Tab 3: Backup & Diagnostics

    private var backupAndDiagnosticsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            SettingsCardSection(
                l10n.t(.backupAndMacDockTitle),
                footer: l10n.t(.emergencyNativeDockFooter)
            ) {
                HStack(spacing: 12) {
                    Button(l10n.t(.exportJSON)) { exportConfig() }
                    Button(l10n.t(.importJSON)) { importConfig() }
                    Spacer()
                    Button(l10n.t(.restoreDefaults), role: .destructive) {
                        showResetConfirmation = true
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let statusBanner {
                    Text(statusBanner.message)
                        .font(.caption)
                        .foregroundStyle(statusBanner.isError ? .red : .green)
                }

                Divider()

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l10n.t(.nativeMacDockTitle))
                            .font(.callout.weight(.medium))
                        Text(l10n.t(.nativeMacDockDesc))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(l10n.t(.restoreNativeDockButton), role: .destructive) {
                        viewModel.setNativeDockHidden(false)
                        statusBanner = (l10n.t(.restoreNativeDock), false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SettingsCardSection {
                DisclosureGroup(l10n.t(.developerDiagnosticsTitle), isExpanded: $showDeveloperDiagnostics) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            TextField("URL registry.json", text: $viewModel.config.registryURL)
                                .textFieldStyle(.roundedBorder)
                            Button(moduleRegistry.isRefreshing ? l10n.t(.checkingUpdates) : l10n.t(.refreshRegistry)) {
                                Task {
                                    await moduleRegistry.fetchRegistry(from: viewModel.config.registryURL)
                                }
                            }
                            .disabled(moduleRegistry.isRefreshing)
                        }

                        HStack {
                            Text("Socket IPC: \(moduleHost.socketPath)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button(l10n.t(.copyLogs)) {
                                let text = moduleHost.ipcLogs
                                    .map { "[\($0.direction)] \($0.method): \($0.summary)" }
                                    .joined(separator: "\n")
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(text, forType: .string)
                            }
                            .controlSize(.small)
                            Button(l10n.t(.clear)) {
                                moduleHost.clearLogs()
                            }
                            .controlSize(.small)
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
                    .padding(.top, 8)
                }
            }
        }
    }

    private func refreshPermissions() {
        axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        srGranted = PermissionChecker.isScreenRecordingGranted()
    }

    @ViewBuilder
    private func permissionRow(
        title: String,
        reason: String,
        helpKey: L10nKey,
        isGranted: Bool,
        grantedText: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Circle()
                        .fill(isGranted ? Color.green : Color.orange)
                        .frame(width: 9, height: 9)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(title)
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.primary)
                            if isGranted {
                                Text(grantedText)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.green)
                            }
                        }
                        Text(reason)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Text(l10n.t(.openSystemSettingsButton))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HelpTipButton(helpKey)
        }
    }

    @ViewBuilder
    private func manifestCard(_ manifest: ModuleManifest) -> some View {
        let isInstalled = viewModel.config.installedModules.contains { $0.id == manifest.id }

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(manifest.name) v\(manifest.version)")
                        .font(.callout.weight(.medium))
                    Text(manifest.kind == .lightweight ? "Widget" : "Companion")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(isInstalled ? l10n.t(.updateAddon) : l10n.t(.installAddon)) {
                    guard let base = URL(string: viewModel.config.registryURL)?.deletingLastPathComponent() else {
                        statusBanner = (l10n.tf(.addonInstallError, "Invalid URL"), true)
                        return
                    }
                    let dl = base.appendingPathComponent(manifest.executable)
                    Task {
                        do {
                            let installed = try await moduleRegistry.installModule(manifest: manifest, downloadURL: dl)
                            viewModel.config.installedModules.removeAll { $0.id == installed.id }
                            viewModel.config.installedModules.append(installed)
                            moduleRegistry.launchModule(installed, socketPath: moduleHost.socketPath)
                            statusBanner = (l10n.tf(.addonInstalledAndStarted, manifest.name), false)
                        } catch {
                            statusBanner = (l10n.tf(.addonInstallError, error.localizedDescription), true)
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
                            Text(dep.binaryName)
                                .font(.caption2)
                            if present {
                                Text("OK").font(.caption2.bold()).foregroundStyle(.green)
                            } else {
                                Button(l10n.t(.installAddon)) {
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func exportConfig() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "stagedock-config.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try viewModel.config.exportJSON()
            try data.write(to: url, options: .atomic)
            statusBanner = ("\(l10n.t(.exportJSON)) \(url.lastPathComponent)", false)
        } catch {
            statusBanner = (error.localizedDescription, true)
        }
    }

    private func importConfig() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            viewModel.config = try StageDockConfig.importJSON(data)
            statusBanner = ("\(l10n.t(.importJSON)) \(url.lastPathComponent)", false)
        } catch {
            statusBanner = (error.localizedDescription, true)
        }
    }
}
