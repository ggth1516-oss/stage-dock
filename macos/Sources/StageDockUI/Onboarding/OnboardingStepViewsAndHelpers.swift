import AppKit
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockSystem
import SwiftUI

extension OnboardingWizardView {
    // MARK: - Step 3: Beginner Guide

    var beginnerGuideContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t(.onboardingGuideTitle))
                    .font(.title3.weight(.semibold))
                Text(l10n.t(.onboardingGuideSub))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            guideCard(
                symbol: "macwindow.on.rectangle",
                color: .blue,
                title: l10n.t(.onboardingGuide1Title),
                description: l10n.t(.onboardingGuide1Body)
            )
            guideCard(
                symbol: "hand.draw",
                color: .purple,
                title: l10n.t(.onboardingGuide2Title),
                description: l10n.t(.onboardingGuide2Body)
            )
            guideCard(
                symbol: "tray.and.arrow.down.fill",
                color: .orange,
                title: l10n.t(.onboardingGuide3Title),
                description: l10n.t(.onboardingGuide3Body)
            )
            guideCard(
                symbol: "square.stack.3d.up.fill",
                color: .green,
                title: l10n.t(.onboardingGuide4Title),
                description: l10n.t(.onboardingGuide4Body)
            )
        }
    }

    @ViewBuilder
    private func guideCard(symbol: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(color.opacity(0.15))
                    .frame(width: 38, height: 38)
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(color)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    // MARK: - Step 4: Permissions

    var permissionsContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t(.onboardingPermsTitle))
                    .font(.title3.weight(.semibold))
                Text(l10n.t(.onboardingPermsSub))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            permissionCard(
                title: l10n.t(.accessibilityLabel),
                badge: axGranted ? l10n.t(.statusGranted) : "Required",
                isGranted: axGranted,
                description: l10n.t(.helpAccessibility),
                buttonTitle: axGranted ? l10n.t(.statusGranted) : l10n.t(.grantNow)
            ) {
                _ = PermissionChecker.isAccessibilityTrusted(prompt: true)
                PermissionChecker.openPrivacySettings(.accessibility)
            }

            permissionCard(
                title: l10n.t(.screenRecordingLabel),
                badge: srGranted ? l10n.t(.statusGranted) : "Optional",
                isGranted: srGranted,
                description: l10n.t(.helpScreenRecording),
                buttonTitle: srGranted ? l10n.t(.statusGranted) : l10n.t(.grantNow)
            ) {
                _ = PermissionChecker.requestScreenRecording()
                PermissionChecker.openPrivacySettings(.screenRecording)
            }

            Text(l10n.t(.onboardingPermsRefreshNote))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Step 5: Summary

    var summaryContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t(.onboardingSummaryTitle))
                    .font(.title3.weight(.semibold))
                Text(l10n.t(.onboardingSummarySub))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                summaryRow(
                    icon: "square.stack.3d.up.fill",
                    title: l10n.t(.sectionApps),
                    value: importAppsAndFolders && !snapshot.pinnedAppBundleIds.isEmpty
                        ? "\(snapshot.pinnedAppBundleIds.count) \(l10n.t(.sectionApps).lowercased()), \(snapshot.pinnedDiskFolders.count) \(l10n.t(.sectionDiskFolders).lowercased())"
                        : "Starter layout"
                )
                Divider()
                summaryRow(icon: "rectangle.inset.filled", title: l10n.t(.tabAppearance), value: "\(edgeLabel(selectedEdge)) · \(selectedPreset.title)")
                Divider()
                summaryRow(
                    icon: "lock.shield",
                    title: l10n.t(.permissionsSectionTitle),
                    value: "\(l10n.t(.accessibilityLabel)): \(axGranted ? "OK" : "—") · \(l10n.t(.screenRecordingLabel)): \(srGranted ? "OK" : "—")"
                )
                Divider()
                summaryRow(
                    icon: "dock.arrow.down.rectangle",
                    title: l10n.t(.nativeMacDockTitle),
                    value: hideNativeDock ? l10n.t(.hideNativeDock) : l10n.t(.alwaysVisibleSafeValue)
                )
            }
            .padding(16)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
            )

            onboardingToggleCard(
                title: l10n.t(.onboardingOpenSettingsAfterTitle),
                subtitle: l10n.t(.onboardingOpenSettingsAfterSub),
                isOn: $openSettingsAfter
            )
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    func onboardingToggleCard(title: String, subtitle: String, helpKey: L10nKey? = nil, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 10) {
            Button {
                isOn.wrappedValue.toggle()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let helpKey {
                HelpTipButton(helpKey)
            }

            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isOn.wrappedValue ? Color.accentColor.opacity(0.45) : Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    @ViewBuilder
    func permissionCard(
        title: String,
        badge: String,
        isGranted: Bool,
        description: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: isGranted ? "checkmark.seal.fill" : "exclamationmark.shield")
                .font(.system(size: 24))
                .foregroundStyle(isGranted ? .green : .orange)
                .frame(width: 30)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                    Text(badge)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isGranted ? .green : .orange)
                }
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 10)

            Button(buttonTitle, action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isGranted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder((isGranted ? Color.green : Color.secondary).opacity(0.25), lineWidth: 1)
        )
    }

    @ViewBuilder
    func summaryRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
                .frame(width: 20)
            Text(title)
                .font(.callout.weight(.medium))
            Spacer()
            Text(value)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    func presetMiniSwatches(_ preset: OnboardingThemePreset) -> some View {
        let pills = HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 2).fill(Color.blue).frame(width: 9, height: 9)
            RoundedRectangle(cornerRadius: 2).fill(Color.orange).frame(width: 9, height: 9)
            RoundedRectangle(cornerRadius: 2).fill(Color.green).frame(width: 9, height: 9)
        }
        .saturation(preset == .monochrome ? 0 : 1)

        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.14, green: 0.20, blue: 0.31))
            Group {
                switch preset {
                case .liquidGlass, .monochrome:
                    pills.padding(.horizontal, 6).padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 6))
                case .solid:
                    pills.padding(.horizontal, 6).padding(.vertical, 4)
                        .background(Color(stageHex: "#1E222A"), in: RoundedRectangle(cornerRadius: 4))
                case .oled:
                    pills.padding(.horizontal, 6).padding(.vertical, 4)
                        .background(Color.black, in: RoundedRectangle(cornerRadius: 6))
                case .floatingIslands:
                    pills.padding(.horizontal, 6).padding(.vertical, 4)
                        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 7))
                }
            }
        }
        .frame(height: 34)
    }

    func completeOnboarding(useSystemImport: Bool) {
        var config = useSystemImport
            ? SystemDockImporter.buildConfig(
                from: snapshot,
                importAppsAndFolders: importAppsAndFolders,
                importSystemGeometry: importSystemGeometry,
                edgeOverride: selectedEdge,
                materialStyle: selectedPreset.materialStyle,
                monochromeMode: selectedPreset.monochromeMode,
                cornerRadius: selectedPreset.cornerRadius,
                edgeMargin: selectedPreset.islands ? 14 : 8,
                windowGuard: enableWindowGuard,
                intellihide: enableIntellihide
            )
            : StageDockConfig.default()

        config.hasCompletedOnboarding = true
        config.language = selectedLanguage
        if selectedPreset.islands {
            for idx in config.blocks.indices {
                if case var .zone(z) = config.blocks[idx] {
                    z.islandBackground = true
                    config.blocks[idx] = .zone(z)
                }
            }
        }

        onFinish(
            OnboardingResult(
                config: config,
                hideNativeDock: useSystemImport ? hideNativeDock : currentHideNativeDock,
                launchAtLogin: useSystemImport ? launchAtLogin : (SMAppService.mainApp.status == .enabled),
                openSettingsAfter: useSystemImport ? openSettingsAfter : false
            )
        )
    }

    func refreshPermissions() {
        axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
        srGranted = PermissionChecker.isScreenRecordingGranted()
    }

    func alignmentFor(_ edge: DisplayEdge) -> Alignment {
        switch edge {
        case .bottom: .bottom
        case .top: .top
        case .left: .leading
        case .right: .trailing
        }
    }

    func edgeLabel(_ edge: DisplayEdge) -> String {
        switch edge {
        case .bottom: l10n.t(.edgeBottom)
        case .left: l10n.t(.edgeLeft)
        case .right: l10n.t(.edgeRight)
        case .top: l10n.t(.edgeTop)
        }
    }
}

private extension L10nKey {
    static let alwaysVisibleSafeValue = L10nKey.autoHideAlwaysVisible
}
