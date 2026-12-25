import AppKit
import Combine
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case barStudio
    case behaviorAndDisplays
    case workspaceTools
    case shortcuts
    case systemAndAddons

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .barStudio: return l10n.t(.tabYourBar)
        case .behaviorAndDisplays: return l10n.t(.tabBehaviorAndDisplays)
        case .workspaceTools: return l10n.t(.tabWorkspaceTools)
        case .shortcuts: return l10n.t(.tabShortcuts)
        case .systemAndAddons: return l10n.t(.tabSystemAndAddons)
        }
    }

    public var symbolName: String {
        switch self {
        case .barStudio: "dock.rectangle"
        case .behaviorAndDisplays: "macwindow.on.rectangle"
        case .workspaceTools: "square.stack.3d.up"
        case .shortcuts: "keyboard"
        case .systemAndAddons: "gearshape.2"
        }
    }

    @MainActor
    public var searchKeywords: String {
        switch self {
        case .barStudio:
            "twój pasek your bar edytor strefy zones odstęp spacer gap launchpad spotlight przyciski systemowe wygląd styl kolory blur rozmycie przezroczystość opacity płynne szkło liquid glass oled mono wyspy rozmiar padding margines wskaźniki badges etykiety"
        case .behaviorAndDisplays:
            "zachowanie ekrany monitory krawędź windowguard intellihide auto-hide dock macos opóźnienie wysunięcia okna minimalizacja grupowanie lock pip podgląd okien kliknięcia quit ⌘q"
        case .workspaceTools:
            "przestrzeń robocza widoki workspaces group focus pigułki foldery dysk aplikacje najechanie półka shelf schowek clipboard zrzuty screenshots shake"
        case .shortcuts:
            "skróty klawiszowe gesty myszy keyboard shortcuts option tab space hotkey"
        case .systemAndAddons:
            "system język language polski english logowanie kreator dodatki moduły uprawnienia dostępność accessibility ekran kopia json diagnostyka"
        }
    }
}

public enum BarStudioSubTab: String, CaseIterable, Identifiable, Sendable {
    case zones
    case styleBlur
    case dimensions
    case indicators

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .zones: return l10n.t(.studioSubZones)
        case .styleBlur: return l10n.t(.studioSubStyleBlur)
        case .dimensions: return l10n.t(.studioSubDimensions)
        case .indicators: return l10n.t(.studioSubIndicators)
        }
    }
}

public enum DisplaysBehaviorSubTab: String, CaseIterable, Identifiable, Sendable {
    case displaysEdge
    case windowsClicks

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .displaysEdge: return l10n.t(.subTabDisplaysEdge)
        case .windowsClicks: return l10n.t(.subTabWindowsClicks)
        }
    }
}

public enum WorkspaceToolsSubTab: String, CaseIterable, Identifiable, Sendable {
    case workspaces
    case folders
    case shelfClipboard

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .workspaces: return l10n.t(.tabWorkspaces)
        case .folders: return l10n.t(.subTabFoldersBar)
        case .shelfClipboard: return l10n.t(.subTabShelfClipboard)
        }
    }
}

public enum SystemAddonsSubTab: String, CaseIterable, Identifiable, Sendable {
    case generalPermissions
    case addons
    case backupDiagnostics

    public var id: String { rawValue }

    @MainActor
    public var title: String {
        let l10n = AppLocalization.shared
        switch self {
        case .generalPermissions: return l10n.t(.subTabGeneralPermissions)
        case .addons: return l10n.t(.subTabAddonsModules)
        case .backupDiagnostics: return l10n.t(.subTabBackupDiagnostics)
        }
    }
}

public enum BarEditorSelection: Equatable, Sendable {
    case block(String)
    case systemButtons
}

public struct ConnectedDisplayInfo: Identifiable, Equatable, Sendable {
    public var id: String { uuid }
    public let uuid: String
    public let name: String
    public let resolutionText: String
    public let isPrimary: Bool
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var config: StageDockConfig {
        didSet {
            AppLocalization.shared.language = config.language
            onConfigChanged(config)
        }
    }
    @Published public var selectedSection: SettingsSection = .barStudio
    @Published public var barStudioSubTab: BarStudioSubTab = .zones
    @Published public var displaysBehaviorSubTab: DisplaysBehaviorSubTab = .displaysEdge
    @Published public var workspaceToolsSubTab: WorkspaceToolsSubTab = .workspaces
    @Published public var systemAddonsSubTab: SystemAddonsSubTab = .generalPermissions
    @Published public var barEditorSelection: BarEditorSelection?
    @Published public var searchQuery: String = ""
    @Published public var launchAtLogin: Bool = false
    @Published public var isNativeDockHidden: Bool = false
    @Published public private(set) var installedApps: [DiscoveredApp] = []
    @Published public private(set) var isScanningApps = false

    public let moduleHost: ModuleHostService
    public let moduleRegistry: ModuleRegistryService
    public let shelfService: ShelfClipboardService
    public let nativeDockController: NativeDockController
    public let onConfigChanged: (StageDockConfig) -> Void
    public let onOpenOnboarding: () -> Void

    public var selectedBlockID: String? {
        get {
            if case let .block(id) = barEditorSelection { return id }
            return nil
        }
        set {
            barEditorSelection = newValue.map { .block($0) }
        }
    }

    public init(
        config: StageDockConfig,
        moduleHost: ModuleHostService,
        moduleRegistry: ModuleRegistryService,
        shelfService: ShelfClipboardService,
        nativeDockController: NativeDockController,
        onConfigChanged: @escaping (StageDockConfig) -> Void,
        onOpenOnboarding: @escaping () -> Void = {}
    ) {
        self.config = config
        AppLocalization.shared.language = config.language
        self.moduleHost = moduleHost
        self.moduleRegistry = moduleRegistry
        self.shelfService = shelfService
        self.nativeDockController = nativeDockController
        self.onConfigChanged = onConfigChanged
        self.onOpenOnboarding = onOpenOnboarding
        self.barEditorSelection = config.blocks.first.map { .block($0.id) } ?? .systemButtons
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        self.isNativeDockHidden = nativeDockController.isNativeDockHidden
        refreshInstalledApps()
    }

    public func applySearchSubTabHint(for query: String) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return }

        if q.contains("blur") || q.contains("rozmy") || q.contains("przezroc") || q.contains("opacit") || q.contains("styl") || q.contains("motyw") || q.contains("mono") || q.contains("oled") {
            selectedSection = .barStudio
            barStudioSubTab = .styleBlur
        } else if q.contains("rozmiar") || q.contains("size") || q.contains("padding") || q.contains("margines") || q.contains("rogi") || q.contains("fala") || q.contains("przepełn") {
            selectedSection = .barStudio
            barStudioSubTab = .dimensions
        } else if q.contains("wskaźnik") || q.contains("indicator") || q.contains("badge") || q.contains("odznak") || q.contains("etykiet") {
            selectedSection = .barStudio
            barStudioSubTab = .indicators
        } else if q.contains("stref") || q.contains("zone") || q.contains("odstęp") || q.contains("spacer") || q.contains("launchpad") || q.contains("spotlight") {
            selectedSection = .barStudio
            barStudioSubTab = .zones
        } else if q.contains("widok") || q.contains("workspace") || q.contains("piguł") || q.contains("focus") {
            selectedSection = .workspaceTools
            workspaceToolsSubTab = .workspaces
        } else if q.contains("folder") {
            selectedSection = .workspaceTools
            workspaceToolsSubTab = .folders
        } else if q.contains("półk") || q.contains("shelf") || q.contains("schow") || q.contains("clipboard") || q.contains("zrzut") {
            selectedSection = .workspaceTools
            workspaceToolsSubTab = .shelfClipboard
        } else if q.contains("uprawn") || q.contains("accessib") || q.contains("język") || q.contains("language") {
            selectedSection = .systemAndAddons
            systemAddonsSubTab = .generalPermissions
        } else if q.contains("dodatk") || q.contains("moduł") || q.contains("module") {
            selectedSection = .systemAndAddons
            systemAddonsSubTab = .addons
        } else if q.contains("kopi") || q.contains("json") || q.contains("diagnos") {
            selectedSection = .systemAndAddons
            systemAddonsSubTab = .backupDiagnostics
        } else if q.contains("minimal") || q.contains("grup") || q.contains("quit") || q.contains("⌘q") || q.contains("klik") || q.contains("podgląd") {
            selectedSection = .behaviorAndDisplays
            displaysBehaviorSubTab = .windowsClicks
        } else if q.contains("ekran") || q.contains("monitor") || q.contains("krawędź") || q.contains("windowguard") || q.contains("intellihide") || q.contains("dock") {
            selectedSection = .behaviorAndDisplays
            displaysBehaviorSubTab = .displaysEdge
        }
    }

    public func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    public func setNativeDockHidden(_ hidden: Bool) {
        if hidden {
            nativeDockController.hideNativeDock()
        } else {
            nativeDockController.restoreNativeDock()
        }
        isNativeDockHidden = nativeDockController.isNativeDockHidden
    }

    public func refreshNativeDockState() {
        isNativeDockHidden = nativeDockController.isNativeDockHidden
    }

    public func hasNativeDockCollision(edge: DisplayEdge) -> Bool {
        !isNativeDockHidden
            && !nativeDockController.isNativeDockAutohideEnabled
            && nativeDockController.nativeDockEdge == edge
    }

    public func refreshInstalledApps() {
        guard !isScanningApps else { return }
        isScanningApps = true
        Task.detached(priority: .userInitiated) {
            let apps = AppScanner.scanInstalledApps()
            await MainActor.run { [weak self] in
                self?.installedApps = apps
                self?.isScanningApps = false
            }
        }
    }

    public func connectedDisplays() -> [ConnectedDisplayInfo] {
        let primaryScreen = NSScreen.screens.first
        return NSScreen.screens.enumerated().map { idx, screen in
            let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let uuid = DisplayGeometry.persistentDisplayUUID(for: screenID)
            let name = screen.localizedName.isEmpty ? "Display \(idx + 1)" : screen.localizedName
            let w = Int(round(screen.frame.width))
            let h = Int(round(screen.frame.height))
            return ConnectedDisplayInfo(
                uuid: uuid,
                name: name,
                resolutionText: "\(w) × \(h)",
                isPrimary: screen == primaryScreen
            )
        }
    }

    public func appDisplayName(for bundleId: String) -> String {
        if let match = installedApps.first(where: { $0.bundleIdentifier == bundleId }) {
            return match.name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return url.deletingPathExtension().lastPathComponent
        }
        return bundleId.components(separatedBy: ".").last ?? bundleId
    }

    public func resetToDefaults() {
        let lang = config.language
        var fresh = StageDockConfig.default()
        fresh.hasCompletedOnboarding = true
        fresh.language = lang
        config = fresh
        barEditorSelection = fresh.blocks.first.map { .block($0.id) } ?? .systemButtons
    }
}
