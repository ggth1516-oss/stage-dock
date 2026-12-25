import StageDockCore
import SwiftUI

extension DisplaysBehaviorSettingsView {
    // MARK: - Sub-Tab 1: Displays & Screen Edge

    var displaysAndEdgeSection: some View {
        let displays = viewModel.connectedDisplays()
        let activeEdge = currentDisplayBinding.wrappedValue.edge

        return VStack(alignment: .leading, spacing: 18) {
            SettingsCardSection(l10n.t(.displaysAndEdgeTitle)) {
                HStack {
                    Text(l10n.t(.barDisplayScope)).font(.callout)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { viewModel.config.showOnAllDisplays },
                        set: { all in
                            viewModel.config.showOnAllDisplays = all
                            if !all && viewModel.config.enabledDisplayUUIDs.isEmpty {
                                viewModel.config.enabledDisplayUUIDs = displays.map(\.uuid)
                            }
                            if all {
                                selectedDisplayUUID = "__global__"
                            }
                        }
                    )) {
                        Text(l10n.t(.allDisplays)).tag(true)
                        Text(l10n.t(.selectedDisplaysOnly)).tag(false)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 320)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 10)], spacing: 10) {
                    if viewModel.config.showOnAllDisplays {
                        displayScopeCard(
                            uuid: "__global__",
                            title: l10n.t(.defaultAllDisplays),
                            subtitle: l10n.tf(.connectedCount, displays.count),
                            isPrimary: false,
                            showToggle: false,
                            isDisplayEnabled: true
                        )
                    }

                    ForEach(displays) { display in
                        let isEnabled = viewModel.config.isDisplayEnabled(display.uuid)
                        displayScopeCard(
                            uuid: display.uuid,
                            title: display.name,
                            subtitle: display.resolutionText,
                            isPrimary: display.isPrimary,
                            showToggle: !viewModel.config.showOnAllDisplays,
                            isDisplayEnabled: isEnabled
                        )
                    }
                }

                if viewModel.hasNativeDockCollision(edge: activeEdge) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l10n.t(.nativeDockCollisionTitle))
                                .font(.callout.weight(.medium))
                            Text(l10n.t(.nativeDockCollisionBody))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(l10n.t(.nativeDockHideAction)) {
                            viewModel.setNativeDockHidden(true)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(10)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }

                Divider()

                HStack(alignment: .center, spacing: 18) {
                    Text(selectedDisplayUUID == "__global__" ? l10n.t(.defaultEdgeTitle) : l10n.t(.selectedDisplayEdgeTitle))
                        .font(.callout)
                    Spacer()
                    interactiveMonitorEdgeSchematic(binding: currentDisplayBinding)
                }
                .padding(.vertical, 2)
            }

            SettingsCardSection {
                SettingsToggleRow(
                    title: l10n.t(.hideNativeMacDock),
                    isOn: Binding(
                        get: { viewModel.isNativeDockHidden },
                        set: { viewModel.setNativeDockHidden($0) }
                    )
                )
                Divider()
                SettingsToggleRow(
                    title: l10n.t(.windowGuardTitle),
                    helpKey: .helpWindowGuard,
                    isOn: currentDisplayBinding.windowGuard
                )
                Divider()
                SettingsPickerRow(
                    title: l10n.t(.autoHideModeTitle),
                    helpKey: .helpAutoHideMode,
                    selection: currentDisplayBinding.autoHideMode
                ) {
                    Text(l10n.t(.autoHideAlwaysVisible)).tag(DockAutoHideMode.alwaysVisible)
                    Text(l10n.t(.autoHideSmartIntellihide)).tag(DockAutoHideMode.smartIntellihide)
                    Text(l10n.t(.autoHideAlwaysHide)).tag(DockAutoHideMode.alwaysAutoHide)
                }

                if currentDisplayBinding.wrappedValue.autoHideMode != .alwaysVisible {
                    Divider()
                    SettingsIntSliderRow(
                        title: l10n.t(.autoHideRevealDelayTitle),
                        helpKey: .helpAutoHideRevealDelay,
                        value: currentDisplayBinding.autoHideRevealDelayMs,
                        range: 0...500,
                        step: 20,
                        defaultValue: 80
                    ) { "\($0) ms" }
                }

                Divider()
                SettingsToggleRow(
                    title: l10n.t(.filterWindowsPerMonitor),
                    helpKey: .helpFilterPerMonitor,
                    isOn: currentDisplayBinding.filterWindowsPerMonitor
                )
                Divider()
                SettingsPickerRow(
                    title: l10n.t(.defaultLockModeTitle),
                    helpKey: .helpLockMode,
                    selection: currentDisplayBinding.defaultLockMode
                ) {
                    Text(l10n.t(.lockPosition)).tag(WindowLockMode.lockPosition)
                    Text(l10n.t(.softPinTop)).tag(WindowLockMode.softPin)
                    Text(l10n.t(.livePiP)).tag(WindowLockMode.livePiP)
                }

                if selectedDisplayUUID != "__global__" && viewModel.config.displayConfigs[selectedDisplayUUID] != nil {
                    Divider()
                    Button(l10n.t(.restoreGlobalDisplaySettings)) {
                        viewModel.config.displayConfigs.removeValue(forKey: selectedDisplayUUID)
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    @ViewBuilder
    private func displayScopeCard(
        uuid: String,
        title: String,
        subtitle: String,
        isPrimary: Bool,
        showToggle: Bool,
        isDisplayEnabled: Bool
    ) -> some View {
        let isEditingTarget = selectedDisplayUUID == uuid

        HStack(spacing: 8) {
            Button {
                if uuid != "__global__" && viewModel.config.displayConfigs[uuid] == nil {
                    viewModel.config.displayConfigs[uuid] = viewModel.config.defaultDisplayConfig
                }
                selectedDisplayUUID = uuid
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: uuid == "__global__" ? "display.2" : "display")
                        .font(.system(size: 19))
                        .foregroundStyle(isEditingTarget ? Color.accentColor : .secondary)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(title)
                                .font(.callout.weight(.semibold))
                                .lineLimit(1)
                            if isPrimary {
                                Text(l10n.t(.primaryBadge))
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.accentColor.opacity(0.16), in: Capsule())
                            }
                        }
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showToggle {
                Button {
                    toggleDisplayEnabled(uuid: uuid)
                } label: {
                    Image(systemName: isDisplayEnabled ? "checkmark.square.fill" : "square")
                        .font(.system(size: 18))
                        .foregroundStyle(isDisplayEnabled ? Color.accentColor : .secondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isEditingTarget ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.04),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isEditingTarget ? Color.accentColor : Color.secondary.opacity(0.22), lineWidth: isEditingTarget ? 1.5 : 1)
        )
    }

    private func toggleDisplayEnabled(uuid: String) {
        if let idx = viewModel.config.enabledDisplayUUIDs.firstIndex(of: uuid) {
            guard viewModel.config.enabledDisplayUUIDs.count > 1 else { return }
            viewModel.config.enabledDisplayUUIDs.remove(at: idx)
        } else {
            viewModel.config.enabledDisplayUUIDs.append(uuid)
        }
    }

    @ViewBuilder
    private func interactiveMonitorEdgeSchematic(binding: Binding<DisplayDockConfig>) -> some View {
        let current = binding.wrappedValue.edge
        VStack(spacing: 6) {
            edgeChip(l10n.t(.edgeTop), edge: .top, current: current) { binding.wrappedValue.edge = .top }
            HStack(spacing: 8) {
                edgeChip(l10n.t(.edgeLeft), edge: .left, current: current) { binding.wrappedValue.edge = .left }
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .frame(width: 82, height: 48)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                    .overlay(alignment: alignmentFor(current)) {
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(
                                width: current.isVertical ? 5 : 40,
                                height: current.isVertical ? 24 : 5
                            )
                            .padding(4)
                    }
                edgeChip(l10n.t(.edgeRight), edge: .right, current: current) { binding.wrappedValue.edge = .right }
            }
            edgeChip(l10n.t(.edgeBottom), edge: .bottom, current: current) { binding.wrappedValue.edge = .bottom }
        }
    }

    @ViewBuilder
    private func edgeChip(_ title: String, edge: DisplayEdge, current: DisplayEdge, action: @escaping () -> Void) -> some View {
        let selected = (edge == current)
        Button(action: action) {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? .white : .primary)
                .frame(minWidth: 52)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? Color.accentColor : Color.primary.opacity(0.08), in: Capsule())
                .contentShape(Capsule())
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

    var currentDisplayBinding: Binding<DisplayDockConfig> {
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
}
