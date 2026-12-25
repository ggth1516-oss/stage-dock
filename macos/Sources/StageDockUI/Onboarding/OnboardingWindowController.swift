import AppKit
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockSystem
import SwiftUI

public struct OnboardingResult: Sendable {
    public let config: StageDockConfig
    public let hideNativeDock: Bool
    public let launchAtLogin: Bool
    public let openSettingsAfter: Bool
}

enum OnboardingThemePreset: String, CaseIterable, Identifiable {
    case liquidGlass
    case solid
    case oled
    case monochrome
    case floatingIslands

    var id: String { rawValue }

    @MainActor
    var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .liquidGlass: return l10n.t(.presetLiquidGlass)
        case .solid: return l10n.t(.presetSolid)
        case .oled: return l10n.t(.presetOled)
        case .monochrome: return l10n.t(.presetMono)
        case .floatingIslands: return l10n.t(.presetIslands)
        }
    }

    var materialStyle: MaterialStyle {
        switch self {
        case .liquidGlass, .monochrome, .floatingIslands: .liquidGlass
        case .solid: .solid
        case .oled: .oled
        }
    }

    var monochromeMode: Bool { self == .monochrome }
    var islands: Bool { self == .floatingIslands }
    var cornerRadius: Double {
        switch self {
        case .liquidGlass: 18
        case .solid: 12
        case .oled: 16
        case .monochrome: 14
        case .floatingIslands: 22
        }
    }
}

/// First-run interactive setup wizard: chooses language, inspects system Dock settings,
/// teaches beginner gestures, and walks through macOS privacy permissions.
@MainActor
public final class OnboardingWindowController: NSWindowController, NSWindowDelegate {
    private var completed = false
    private let existingConfig: StageDockConfig?
    private let currentHideNativeDock: Bool
    private let onComplete: (OnboardingResult) -> Void

    public init(
        snapshot: SystemDockSnapshot = SystemDockImporter.readCurrentSystemDock(),
        currentLanguage: AppLanguage = AppLocalization.shared.language,
        existingConfig: StageDockConfig? = nil,
        currentHideNativeDock: Bool = false,
        onComplete: @escaping (OnboardingResult) -> Void
    ) {
        self.existingConfig = existingConfig
        self.currentHideNativeDock = currentHideNativeDock
        self.onComplete = onComplete
        AppLocalization.shared.language = currentLanguage

        var finishClosure: ((OnboardingResult) -> Void)?
        var cancelClosure: (() -> Void)?
        let view = OnboardingWizardView(
            snapshot: snapshot,
            initialLanguage: currentLanguage,
            existingConfig: existingConfig,
            currentHideNativeDock: currentHideNativeDock,
            onFinish: { result in
                finishClosure?(result)
            },
            onCancel: {
                cancelClosure?()
            }
        )
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = AppLocalization.shared.t(.onboardingWindowTitle)
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 660, height: 640))
        window.center()
        super.init(window: window)
        window.delegate = self

        finishClosure = { [weak self] result in
            guard let self, !self.completed else { return }
            self.completed = true
            self.onComplete(result)
            self.close()
        }
        cancelClosure = { [weak self] in
            guard let self, !self.completed else { return }
            self.completed = true
            if let existingConfig = self.existingConfig, existingConfig.hasCompletedOnboarding {
                AppLocalization.shared.language = existingConfig.language
            }
            self.close()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func showAndFocus() {
        window?.title = AppLocalization.shared.t(.onboardingWindowTitle)
        NSApp.activate(ignoringOtherApps: true)
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }

    public func windowWillClose(_ notification: Notification) {
        guard !completed else { return }
        completed = true
        if let existingConfig, existingConfig.hasCompletedOnboarding {
            AppLocalization.shared.language = existingConfig.language
            return
        }
        var cfg = existingConfig ?? StageDockConfig.default()
        cfg.hasCompletedOnboarding = true
        cfg.language = AppLocalization.shared.language
        onComplete(
            OnboardingResult(
                config: cfg,
                hideNativeDock: currentHideNativeDock,
                launchAtLogin: SMAppService.mainApp.status == .enabled,
                openSettingsAfter: false
            )
        )
    }
}

struct OnboardingWizardView: View {
    enum Step: Int, CaseIterable {
        case systemImport = 0
        case placementAndStyle = 1
        case beginnerGuide = 2
        case permissions = 3
        case summary = 4

        @MainActor
        var title: String {
            let l10n = AppLocalization.shared
            switch self {
            case .systemImport: return l10n.t(.onboardingStepImport)
            case .placementAndStyle: return l10n.t(.onboardingStepStyle)
            case .beginnerGuide: return l10n.t(.onboardingStepGuide)
            case .permissions: return l10n.t(.onboardingStepPermissions)
            case .summary: return l10n.t(.onboardingStepSummary)
            }
        }
    }

    let snapshot: SystemDockSnapshot
    let existingConfig: StageDockConfig?
    let currentHideNativeDock: Bool
    let onFinish: (OnboardingResult) -> Void
    let onCancel: () -> Void

    @ObservedObject var l10n = AppLocalization.shared
    @State var selectedLanguage: AppLanguage
    @State var step: Step = .systemImport
    @State var importAppsAndFolders = true
    @State var importSystemGeometry = true
    @State var selectedEdge: DisplayEdge
    @State var selectedPreset: OnboardingThemePreset = .liquidGlass
    @State var enableWindowGuard = true
    @State var enableIntellihide = false
    @State var hideNativeDock = false
    @State var launchAtLogin = false
    @State var openSettingsAfter = false

    @State var axGranted = PermissionChecker.isAccessibilityTrusted(prompt: false)
    @State var srGranted = PermissionChecker.isScreenRecordingGranted()

    init(
        snapshot: SystemDockSnapshot,
        initialLanguage: AppLanguage = .system,
        existingConfig: StageDockConfig? = nil,
        currentHideNativeDock: Bool = false,
        onFinish: @escaping (OnboardingResult) -> Void,
        onCancel: @escaping () -> Void = {}
    ) {
        self.snapshot = snapshot
        self.existingConfig = existingConfig
        self.currentHideNativeDock = currentHideNativeDock
        self.onFinish = onFinish
        self.onCancel = onCancel
        self._selectedLanguage = State(initialValue: initialLanguage)
        if let existingConfig, existingConfig.hasCompletedOnboarding {
            self._selectedEdge = State(initialValue: existingConfig.defaultDisplayConfig.edge)
            self._enableWindowGuard = State(initialValue: existingConfig.defaultDisplayConfig.windowGuard)
            self._enableIntellihide = State(initialValue: existingConfig.defaultDisplayConfig.intellihide)
            self._hideNativeDock = State(initialValue: currentHideNativeDock)
        } else {
            self._selectedEdge = State(initialValue: snapshot.edge)
            self._hideNativeDock = State(initialValue: currentHideNativeDock)
        }
        self._launchAtLogin = State(initialValue: SMAppService.mainApp.status == .enabled)
    }

    var body: some View {
        VStack(spacing: 0) {
            stepHeader
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch step {
                    case .systemImport:
                        systemImportContent
                    case .placementAndStyle:
                        placementAndStyleContent
                    case .beginnerGuide:
                        beginnerGuideContent
                    case .permissions:
                        permissionsContent
                    case .summary:
                        summaryContent
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()
            stepFooter
        }
        .frame(width: 660, height: 640)
        .onAppear(perform: refreshPermissions)
        .onChange(of: selectedLanguage) { newLang in
            l10n.language = newLang
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                refreshPermissions()
            }
        }
    }

    // MARK: - Header & Footer

    private var stepHeader: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: "dock.rectangle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.t(.onboardingWelcomeTitle))
                    .font(.headline)
                Text(l10n.tf(.onboardingStepProgress, step.rawValue + 1, Step.allCases.count, step.title))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: $selectedLanguage) {
                Text("Auto").tag(AppLanguage.system)
                Text("PL").tag(AppLanguage.pl)
                Text("EN").tag(AppLanguage.en)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 126)

            HStack(spacing: 5) {
                ForEach(Step.allCases, id: \.rawValue) { candidate in
                    Capsule()
                        .fill(candidate.rawValue <= step.rawValue ? Color.accentColor : Color.secondary.opacity(0.25))
                        .frame(width: candidate == step ? 20 : 8, height: 6)
                        .animation(.easeInOut(duration: 0.2), value: step)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 15)
        .background(Color(NSColor.controlBackgroundColor).opacity(0.55))
    }

    private var stepFooter: some View {
        HStack {
            if step != .systemImport {
                Button(l10n.t(.onboardingBack)) {
                    if let prev = Step(rawValue: step.rawValue - 1) {
                        step = prev
                    }
                }
            } else {
                Button(l10n.t(.onboardingSkip)) {
                    if let existingConfig, existingConfig.hasCompletedOnboarding {
                        onCancel()
                    } else {
                        completeOnboarding(useSystemImport: false)
                    }
                }
                .foregroundStyle(.secondary)
            }

            Spacer()

            if step == .permissions && (!axGranted || !srGranted) {
                Button(l10n.t(.onboardingSkipLater)) {
                    step = .summary
                }
            }

            if step == .summary {
                Button(l10n.t(.onboardingFinishLaunch)) {
                    completeOnboarding(useSystemImport: true)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            } else {
                Button(l10n.t(.onboardingNext)) {
                    if let next = Step(rawValue: step.rawValue + 1) {
                        step = next
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
    }

    // MARK: - Step 1: System Import

    private var systemImportContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t(.onboardingStartFromMacTitle))
                    .font(.title3.weight(.semibold))
                Text(l10n.t(.onboardingStartFromMacBody))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label(l10n.t(.onboardingDetectedMacDock), systemImage: "macwindow")
                        .font(.callout.weight(.semibold))
                    Spacer()
                    Text("\(edgeLabel(snapshot.edge)) · \(Int(snapshot.iconSize)) pt")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                }

                if snapshot.pinnedAppBundleIds.isEmpty {
                    Text(l10n.t(.onboardingNoPinnedDetected))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                            ForEach(snapshot.pinnedAppBundleIds, id: \.self) { bid in
                                if let cg = IconPipeline.shared.cgImage(forBundleId: bid, bundleURL: nil, pointSize: 32, displayScale: scale) {
                                    TrilinearIconView(cgImage: cg, displayScale: scale)
                                        .frame(width: 32, height: 32)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }

                    Text("\(snapshot.pinnedAppBundleIds.count) \(l10n.t(.sectionApps).lowercased()) · \(snapshot.pinnedDiskFolders.count) \(l10n.t(.sectionDiskFolders).lowercased())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(0.18), lineWidth: 1)
            )

            VStack(spacing: 10) {
                onboardingToggleCard(
                    title: l10n.t(.onboardingImportAppsTitle),
                    subtitle: l10n.t(.onboardingImportAppsSub),
                    isOn: $importAppsAndFolders
                )

                onboardingToggleCard(
                    title: l10n.t(.onboardingImportGeomTitle),
                    subtitle: l10n.tf(.onboardingImportGeomSub, edgeLabel(snapshot.edge), Int(snapshot.iconSize)),
                    isOn: Binding(
                        get: { importSystemGeometry },
                        set: { newValue in
                            importSystemGeometry = newValue
                            if newValue {
                                selectedEdge = snapshot.edge
                            }
                        }
                    )
                )
            }
        }
    }

    // MARK: - Step 2: Placement & Style

    private var placementAndStyleContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.t(.onboardingEdgeAndStyleTitle))
                    .font(.title3.weight(.semibold))
                Text(l10n.t(.onboardingEdgeAndStyleSub))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                ForEach([DisplayEdge.bottom, .left, .right, .top], id: \.self) { edge in
                    let isSelected = selectedEdge == edge
                    Button {
                        selectedEdge = edge
                    } label: {
                        VStack(spacing: 6) {
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                                .frame(width: 48, height: 30)
                                .overlay(alignment: alignmentFor(edge)) {
                                    Capsule()
                                        .fill(isSelected ? Color.accentColor : Color.secondary)
                                        .frame(
                                            width: edge.isVertical ? 4 : 26,
                                            height: edge.isVertical ? 18 : 4
                                        )
                                        .padding(3)
                                }
                            Text(edgeLabel(edge))
                                .font(.caption.weight(isSelected ? .semibold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isSelected ? 1.5 : 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(l10n.t(.onboardingVisualTheme))
                    .font(.subheadline.weight(.semibold))

                HStack(spacing: 8) {
                    ForEach(OnboardingThemePreset.allCases) { preset in
                        let isSelected = selectedPreset == preset
                        Button {
                            selectedPreset = preset
                        } label: {
                            VStack(spacing: 6) {
                                presetMiniSwatches(preset)
                                Text(preset.title)
                                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .padding(.horizontal, 4)
                            .background(
                                isSelected ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: isSelected ? 1.5 : 1)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(spacing: 8) {
                onboardingToggleCard(
                    title: l10n.t(.onboardingWindowGuardTitle),
                    subtitle: l10n.t(.onboardingWindowGuardSub),
                    helpKey: .helpWindowGuard,
                    isOn: $enableWindowGuard
                )
                onboardingToggleCard(
                    title: l10n.t(.onboardingHideNativeTitle),
                    subtitle: l10n.t(.onboardingHideNativeSub),
                    isOn: $hideNativeDock
                )
                onboardingToggleCard(
                    title: l10n.t(.onboardingIntellihideTitle),
                    subtitle: l10n.t(.onboardingIntellihideSub),
                    helpKey: .helpAutoHideMode,
                    isOn: $enableIntellihide
                )
                onboardingToggleCard(
                    title: l10n.t(.onboardingLaunchLoginTitle),
                    subtitle: l10n.t(.onboardingLaunchLoginSub),
                    isOn: $launchAtLogin
                )
            }
        }
    }
}
