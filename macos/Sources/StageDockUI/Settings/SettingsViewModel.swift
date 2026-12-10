import AppKit
import Combine
import MacSystemKit
import ServiceManagement
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI

public enum SettingsSection: String, CaseIterable, Identifiable, Sendable {
    case generalDisplay
    case appearance
    case zonesEditor
    case systemButtons
    case iconsWindows
    case workspaces
    case foldersShelf
    case modulesPermissions

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .generalDisplay: "Ogólne i Ekran"
        case .appearance: "Wygląd paska"
        case .zonesEditor: "Edytor Stref"
        case .systemButtons: "Przyciski systemowe"
        case .iconsWindows: "Ikony i Okna"
        case .workspaces: "Wspólne Widoki"
        case .foldersShelf: "Foldery i Półka"
        case .modulesPermissions: "Moduły, Uprawnienia i Kopia"
        }
    }

    public var symbolName: String {
        switch self {
        case .generalDisplay: "display"
        case .appearance: "paintbrush"
        case .zonesEditor: "rectangle.3.group"
        case .systemButtons: "square.grid.2x2"
        case .iconsWindows: "macwindow"
        case .workspaces: "square.stack.3d.up"
        case .foldersShelf: "folder"
        case .modulesPermissions: "puzzlepiece.extension"
        }
    }
}

@MainActor
public final class SettingsViewModel: ObservableObject {
    @Published public var config: StageDockConfig {
        didSet {
            onConfigChanged(config)
        }
    }
    @Published public var selectedSection: SettingsSection = .generalDisplay
    @Published public var launchAtLogin: Bool = false

    public let moduleHost: ModuleHostService
    public let moduleRegistry: ModuleRegistryService
    public let shelfService: ShelfClipboardService
    public let nativeDockController: NativeDockController
    public let onConfigChanged: (StageDockConfig) -> Void

    public init(
        config: StageDockConfig,
        moduleHost: ModuleHostService,
        moduleRegistry: ModuleRegistryService,
        shelfService: ShelfClipboardService,
        nativeDockController: NativeDockController,
        onConfigChanged: @escaping (StageDockConfig) -> Void
    ) {
        self.config = config
        self.moduleHost = moduleHost
        self.moduleRegistry = moduleRegistry
        self.shelfService = shelfService
        self.nativeDockController = nativeDockController
        self.onConfigChanged = onConfigChanged
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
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

    public func connectedDisplays() -> [(uuid: String, name: String)] {
        NSScreen.screens.enumerated().map { idx, screen in
            let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            let uuid = DisplayGeometry.persistentDisplayUUID(for: screenID)
            let name = screen.localizedName.isEmpty ? "Monitor \(idx + 1)" : screen.localizedName
            return (uuid, name)
        }
    }

    public func resetToDefaults() {
        config = .default()
    }
}
