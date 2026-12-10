import Foundation

// MARK: - Root Config Schema

public struct StageDockConfig: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1
    public static let defaultRegistryURL = "https://raw.githubusercontent.com/ggth1516-oss/stagedock-modules/main/registry.json"

    public var schemaVersion: Int
    public var blocks: [DockBlock]
    public var systemButtonsPlacement: SystemButtonsPlacement
    public var showLaunchpadButton: Bool
    public var showSpotlightButton: Bool
    public var displayConfigs: [String: DisplayDockConfig]
    public var defaultDisplayConfig: DisplayDockConfig
    public var appearance: DockAppearanceConfig
    public var indicators: DockIndicatorConfig
    public var overflowBehavior: OverflowBehavior
    public var workspaces: [WorkspaceDefinition]
    public var workspacePillConfig: WorkspacePillConfig
    public var appFolders: [AppFolderConfig]
    public var diskFolders: [DiskFolderConfig]
    public var shelfClipboardConfig: ShelfClipboardConfig
    public var registryURL: String
    public var installedModules: [InstalledModuleRecord]

    public init(
        schemaVersion: Int = StageDockConfig.currentSchemaVersion,
        blocks: [DockBlock],
        systemButtonsPlacement: SystemButtonsPlacement = .left,
        showLaunchpadButton: Bool = true,
        showSpotlightButton: Bool = true,
        displayConfigs: [String: DisplayDockConfig] = [:],
        defaultDisplayConfig: DisplayDockConfig = .init(),
        appearance: DockAppearanceConfig = .init(),
        indicators: DockIndicatorConfig = .init(),
        overflowBehavior: OverflowBehavior = .autoShrink,
        workspaces: [WorkspaceDefinition] = [],
        workspacePillConfig: WorkspacePillConfig = .init(),
        appFolders: [AppFolderConfig] = [],
        diskFolders: [DiskFolderConfig] = [],
        shelfClipboardConfig: ShelfClipboardConfig = .init(),
        registryURL: String = StageDockConfig.defaultRegistryURL,
        installedModules: [InstalledModuleRecord] = []
    ) {
        self.schemaVersion = schemaVersion
        self.blocks = blocks
        self.systemButtonsPlacement = systemButtonsPlacement
        self.showLaunchpadButton = showLaunchpadButton
        self.showSpotlightButton = showSpotlightButton
        self.displayConfigs = displayConfigs
        self.defaultDisplayConfig = defaultDisplayConfig
        self.appearance = appearance
        self.indicators = indicators
        self.overflowBehavior = overflowBehavior
        self.workspaces = workspaces
        self.workspacePillConfig = workspacePillConfig
        self.appFolders = appFolders
        self.diskFolders = diskFolders
        self.shelfClipboardConfig = shelfClipboardConfig
        self.registryURL = registryURL
        self.installedModules = installedModules
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.blocks = try c.decodeIfPresent([DockBlock].self, forKey: .blocks) ?? Self.default().blocks
        self.systemButtonsPlacement = try c.decodeIfPresent(SystemButtonsPlacement.self, forKey: .systemButtonsPlacement) ?? .left
        self.showLaunchpadButton = try c.decodeIfPresent(Bool.self, forKey: .showLaunchpadButton) ?? true
        self.showSpotlightButton = try c.decodeIfPresent(Bool.self, forKey: .showSpotlightButton) ?? true
        self.displayConfigs = try c.decodeIfPresent([String: DisplayDockConfig].self, forKey: .displayConfigs) ?? [:]
        self.defaultDisplayConfig = try c.decodeIfPresent(DisplayDockConfig.self, forKey: .defaultDisplayConfig) ?? .init()
        self.appearance = try c.decodeIfPresent(DockAppearanceConfig.self, forKey: .appearance) ?? .init()
        self.indicators = try c.decodeIfPresent(DockIndicatorConfig.self, forKey: .indicators) ?? .init()
        self.overflowBehavior = try c.decodeIfPresent(OverflowBehavior.self, forKey: .overflowBehavior) ?? .autoShrink
        self.workspaces = try c.decodeIfPresent([WorkspaceDefinition].self, forKey: .workspaces) ?? []
        self.workspacePillConfig = try c.decodeIfPresent(WorkspacePillConfig.self, forKey: .workspacePillConfig) ?? .init()
        self.appFolders = try c.decodeIfPresent([AppFolderConfig].self, forKey: .appFolders) ?? []
        self.diskFolders = try c.decodeIfPresent([DiskFolderConfig].self, forKey: .diskFolders) ?? []
        self.shelfClipboardConfig = try c.decodeIfPresent(ShelfClipboardConfig.self, forKey: .shelfClipboardConfig) ?? .init()
        self.registryURL = try c.decodeIfPresent(String.self, forKey: .registryURL) ?? Self.defaultRegistryURL
        self.installedModules = try c.decodeIfPresent([InstalledModuleRecord].self, forKey: .installedModules) ?? []
    }

    public static func `default`() -> StageDockConfig {
        let downloadsPath = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?.path
            ?? (NSHomeDirectory() + "/Downloads")

        return StageDockConfig(
            blocks: [
                .zone(
                    DockZone(
                        id: "pinned-apps",
                        name: "Pinned",
                        pinned: true,
                        collapsed: false,
                        islandBackground: false,
                        gap: 6,
                        items: [
                            .app(bundleId: "com.apple.finder"),
                            .app(bundleId: "com.apple.Safari"),
                            .app(bundleId: "com.apple.Terminal"),
                            .app(bundleId: "com.apple.systempreferences")
                        ]
                    )
                ),
                .spacer(DockSpacer(id: "spacer-running", mode: .fixed(10))),
                .zone(
                    DockZone(
                        id: "running-apps",
                        name: "Running",
                        pinned: false,
                        collapsed: false,
                        islandBackground: false,
                        gap: 6,
                        items: [.runningApps]
                    )
                ),
                .spacer(DockSpacer(id: "spacer-end", mode: .fixed(10))),
                .zone(
                    DockZone(
                        id: "utilities",
                        name: "Utilities",
                        pinned: true,
                        collapsed: false,
                        islandBackground: true,
                        gap: 6,
                        items: [
                            .workspaces,
                            .diskFolder(id: "downloads"),
                            .shelf,
                            .trash
                        ]
                    )
                )
            ],
            workspaces: [
                WorkspaceDefinition(
                    id: "ws-focus",
                    name: "Focus",
                    colorHex: "#3B82F6",
                    iconStyle: .mosaic,
                    layoutMode: .autoGrid5050,
                    appBundleIds: ["com.apple.Safari", "com.apple.Terminal"]
                )
            ],
            appFolders: [
                AppFolderConfig(
                    id: "dev-tools",
                    name: "Dev",
                    colorHex: "#8B5CF6",
                    glyphName: "terminal",
                    appBundleIds: ["com.apple.Terminal"]
                )
            ],
            diskFolders: [
                DiskFolderConfig(
                    id: "downloads",
                    name: "Downloads",
                    directoryPath: downloadsPath,
                    colorHex: "#0EA5E9",
                    glyphName: "download",
                    displayMode: .grid
                )
            ]
        )
    }

    public func displayConfig(for displayUUID: String) -> DisplayDockConfig {
        displayConfigs[displayUUID] ?? defaultDisplayConfig
    }

    public func exportJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func importJSON(_ data: Data) throws -> StageDockConfig {
        let decoder = JSONDecoder()
        var decoded = try decoder.decode(StageDockConfig.self, from: data)
        if decoded.schemaVersion < 1 {
            decoded.schemaVersion = currentSchemaVersion
        }
        return decoded
    }
}

// MARK: - Blocks, Zones, Spacers & Items

public enum DockBlock: Codable, Sendable, Equatable, Identifiable {
    case zone(DockZone)
    case spacer(DockSpacer)

    public var id: String {
        switch self {
        case let .zone(zone): "zone-\(zone.id)"
        case let .spacer(spacer): "spacer-\(spacer.id)"
        }
    }
}

public struct DockZone: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var pinned: Bool
    public var collapsed: Bool
    public var islandBackground: Bool
    public var gap: Double
    public var items: [DockItemRef]

    public init(
        id: String,
        name: String,
        pinned: Bool = true,
        collapsed: Bool = false,
        islandBackground: Bool = false,
        gap: Double = 6,
        items: [DockItemRef] = []
    ) {
        self.id = id
        self.name = name
        self.pinned = pinned
        self.collapsed = collapsed
        self.islandBackground = islandBackground
        self.gap = gap
        self.items = items
    }
}

public enum SpacerMode: Codable, Sendable, Equatable {
    case flexible
    case fixed(Double)
}

public struct DockSpacer: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var mode: SpacerMode

    public init(id: String, mode: SpacerMode = .flexible) {
        self.id = id
        self.mode = mode
    }
}

public enum DockItemRef: Codable, Sendable, Equatable, Hashable {
    case app(bundleId: String)
    case runningApps
    case workspaces
    case appFolder(id: String)
    case diskFolder(id: String)
    case shelf
    case trash
    case module(id: String)
}

// MARK: - System Buttons & Display Config

public enum SystemButtonsPlacement: String, Codable, Sendable, Equatable, CaseIterable {
    case left
    case trueCenter
    case right
    case hidden
}

public enum DisplayEdge: String, Codable, Sendable, Equatable, CaseIterable {
    case bottom
    case top
    case left
    case right

    public var isVertical: Bool {
        self == .left || self == .right
    }
}

public enum WindowLockMode: String, Codable, Sendable, Equatable, CaseIterable {
    case lockPosition
    case softPin
    case livePiP
}

public struct DisplayDockConfig: Codable, Sendable, Equatable {
    public var edge: DisplayEdge
    public var intellihide: Bool
    public var windowGuard: Bool
    public var filterWindowsPerMonitor: Bool
    public var defaultLockMode: WindowLockMode

    public init(
        edge: DisplayEdge = .bottom,
        intellihide: Bool = false,
        windowGuard: Bool = true,
        filterWindowsPerMonitor: Bool = false,
        defaultLockMode: WindowLockMode = .lockPosition
    ) {
        self.edge = edge
        self.intellihide = intellihide
        self.windowGuard = windowGuard
        self.filterWindowsPerMonitor = filterWindowsPerMonitor
        self.defaultLockMode = defaultLockMode
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.edge = try c.decodeIfPresent(DisplayEdge.self, forKey: .edge) ?? .bottom
        self.intellihide = try c.decodeIfPresent(Bool.self, forKey: .intellihide) ?? false
        self.windowGuard = try c.decodeIfPresent(Bool.self, forKey: .windowGuard) ?? true
        self.filterWindowsPerMonitor = try c.decodeIfPresent(Bool.self, forKey: .filterWindowsPerMonitor) ?? false
        self.defaultLockMode = try c.decodeIfPresent(WindowLockMode.self, forKey: .defaultLockMode) ?? .lockPosition
    }
}

// MARK: - Appearance, Indicators & Overflow

public enum MaterialStyle: String, Codable, Sendable, Equatable, CaseIterable {
    case liquidGlass
    case solid
    case oled
}

public enum WindowGroupingMode: String, Codable, Sendable, Equatable, CaseIterable {
    case byApp
    case perWindow
}

public struct DockAppearanceConfig: Codable, Sendable, Equatable {
    public var materialStyle: MaterialStyle
    public var monochromeMode: Bool
    public var monochromeColorOnHover: Bool
    public var barColorHex: String
    public var autoContrast: Bool
    public var opacity: Double
    public var cornerRadius: Double
    public var edgeMargin: Double
    public var iconSize: Double
    public var padding: Double
    public var magnificationEnabled: Bool
    public var magnificationIntensity: Double
    public var windowGrouping: WindowGroupingMode
    public var clickToMinimize: Bool
    public var dimMinimizedApps: Bool

    public init(
        materialStyle: MaterialStyle = .liquidGlass,
        monochromeMode: Bool = false,
        monochromeColorOnHover: Bool = true,
        barColorHex: String = "#16181D",
        autoContrast: Bool = true,
        opacity: Double = 0.86,
        cornerRadius: Double = 18,
        edgeMargin: Double = 8,
        iconSize: Double = 46,
        padding: Double = 10,
        magnificationEnabled: Bool = true,
        magnificationIntensity: Double = 0.45,
        windowGrouping: WindowGroupingMode = .byApp,
        clickToMinimize: Bool = true,
        dimMinimizedApps: Bool = true
    ) {
        self.materialStyle = materialStyle
        self.monochromeMode = monochromeMode
        self.monochromeColorOnHover = monochromeColorOnHover
        self.barColorHex = barColorHex
        self.autoContrast = autoContrast
        self.opacity = opacity
        self.cornerRadius = cornerRadius
        self.edgeMargin = edgeMargin
        self.iconSize = min(64, max(24, iconSize))
        self.padding = padding
        self.magnificationEnabled = magnificationEnabled
        self.magnificationIntensity = magnificationIntensity
        self.windowGrouping = windowGrouping
        self.clickToMinimize = clickToMinimize
        self.dimMinimizedApps = dimMinimizedApps
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.materialStyle = try c.decodeIfPresent(MaterialStyle.self, forKey: .materialStyle) ?? .liquidGlass
        self.monochromeMode = try c.decodeIfPresent(Bool.self, forKey: .monochromeMode) ?? false
        self.monochromeColorOnHover = try c.decodeIfPresent(Bool.self, forKey: .monochromeColorOnHover) ?? true
        self.barColorHex = try c.decodeIfPresent(String.self, forKey: .barColorHex) ?? "#16181D"
        self.autoContrast = try c.decodeIfPresent(Bool.self, forKey: .autoContrast) ?? true
        self.opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.86
        self.cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 18
        self.edgeMargin = try c.decodeIfPresent(Double.self, forKey: .edgeMargin) ?? 8
        let rawSize = try c.decodeIfPresent(Double.self, forKey: .iconSize) ?? 46
        self.iconSize = min(64, max(24, rawSize))
        self.padding = try c.decodeIfPresent(Double.self, forKey: .padding) ?? 10
        self.magnificationEnabled = try c.decodeIfPresent(Bool.self, forKey: .magnificationEnabled) ?? true
        self.magnificationIntensity = try c.decodeIfPresent(Double.self, forKey: .magnificationIntensity) ?? 0.45
        self.windowGrouping = try c.decodeIfPresent(WindowGroupingMode.self, forKey: .windowGrouping) ?? .byApp
        self.clickToMinimize = try c.decodeIfPresent(Bool.self, forKey: .clickToMinimize) ?? true
        self.dimMinimizedApps = try c.decodeIfPresent(Bool.self, forKey: .dimMinimizedApps) ?? true
    }
}

public enum IndicatorMode: String, Codable, Sendable, Equatable, CaseIterable {
    case dots
    case pills
    case underline
    case windowsBackground
    case none
}

public enum ActiveAppHighlight: String, Codable, Sendable, Equatable, CaseIterable {
    case none
    case pill
    case border
    case glow
    case lift
}

public struct DockIndicatorConfig: Codable, Sendable, Equatable {
    public var mode: IndicatorMode
    public var activeAppHighlight: ActiveAppHighlight

    public init(
        mode: IndicatorMode = .dots,
        activeAppHighlight: ActiveAppHighlight = .pill
    ) {
        self.mode = mode
        self.activeAppHighlight = activeAppHighlight
    }
}

public enum OverflowBehavior: String, Codable, Sendable, Equatable, CaseIterable {
    case autoShrink
    case scroll
    case chevron
}
