import Foundation

// MARK: - Root Config Schema

public enum LaunchpadActionMode: String, Codable, Sendable, Equatable, CaseIterable {
    case stageDockGrid
    case systemApps
}

public enum SpotlightActionMode: String, Codable, Sendable, Equatable, CaseIterable {
    case stageDockCommandPalette
    case systemSpotlight
}

public struct StageDockConfig: Codable, Sendable, Equatable {
    public static let currentSchemaVersion = 1
    public static let defaultRegistryURL = "https://raw.githubusercontent.com/ggth1516-oss/stagedock-modules/main/registry.json"

    public var schemaVersion: Int
    public var hasCompletedOnboarding: Bool
    public var language: AppLanguage
    public var blocks: [DockBlock]
    public var systemButtonsPlacement: SystemButtonsPlacement
    public var showLaunchpadButton: Bool
    public var launchpadMode: LaunchpadActionMode
    public var showSpotlightButton: Bool
    public var spotlightMode: SpotlightActionMode
    public var showAppBadges: Bool
    public var protectQuitShortcut: Bool
    public var displayConfigs: [String: DisplayDockConfig]
    public var defaultDisplayConfig: DisplayDockConfig
    public var showOnAllDisplays: Bool
    public var enabledDisplayUUIDs: [String]
    public var appearance: DockAppearanceConfig
    public var indicators: DockIndicatorConfig
    public var overflowBehavior: OverflowBehavior
    public var workspaces: [WorkspaceDefinition]
    public var workspacePillConfig: WorkspacePillConfig
    public var appFolders: [AppFolderConfig]
    public var diskFolders: [DiskFolderConfig]
    public var customAppIcons: [String: CustomIconSpec]
    public var shelfClipboardConfig: ShelfClipboardConfig
    public var registryURL: String
    public var installedModules: [InstalledModuleRecord]

    public init(
        schemaVersion: Int = StageDockConfig.currentSchemaVersion,
        hasCompletedOnboarding: Bool = false,
        language: AppLanguage = .system,
        blocks: [DockBlock],
        systemButtonsPlacement: SystemButtonsPlacement = .left,
        showLaunchpadButton: Bool = true,
        launchpadMode: LaunchpadActionMode = .stageDockGrid,
        showSpotlightButton: Bool = true,
        spotlightMode: SpotlightActionMode = .stageDockCommandPalette,
        showAppBadges: Bool = true,
        protectQuitShortcut: Bool = false,
        displayConfigs: [String: DisplayDockConfig] = [:],
        defaultDisplayConfig: DisplayDockConfig = .init(),
        showOnAllDisplays: Bool = true,
        enabledDisplayUUIDs: [String] = [],
        appearance: DockAppearanceConfig = .init(),
        indicators: DockIndicatorConfig = .init(),
        overflowBehavior: OverflowBehavior = .autoShrink,
        workspaces: [WorkspaceDefinition] = [],
        workspacePillConfig: WorkspacePillConfig = .init(),
        appFolders: [AppFolderConfig] = [],
        diskFolders: [DiskFolderConfig] = [],
        customAppIcons: [String: CustomIconSpec] = [:],
        shelfClipboardConfig: ShelfClipboardConfig = .init(),
        registryURL: String = StageDockConfig.defaultRegistryURL,
        installedModules: [InstalledModuleRecord] = []
    ) {
        self.schemaVersion = schemaVersion
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.language = language
        self.blocks = blocks
        self.systemButtonsPlacement = systemButtonsPlacement
        self.showLaunchpadButton = showLaunchpadButton
        self.launchpadMode = launchpadMode
        self.showSpotlightButton = showSpotlightButton
        self.spotlightMode = spotlightMode
        self.showAppBadges = showAppBadges
        self.protectQuitShortcut = protectQuitShortcut
        self.displayConfigs = displayConfigs
        self.defaultDisplayConfig = defaultDisplayConfig
        self.showOnAllDisplays = showOnAllDisplays
        self.enabledDisplayUUIDs = enabledDisplayUUIDs
        self.appearance = appearance
        self.indicators = indicators
        self.overflowBehavior = overflowBehavior
        self.workspaces = workspaces
        self.workspacePillConfig = workspacePillConfig
        self.appFolders = appFolders
        self.diskFolders = diskFolders
        self.customAppIcons = customAppIcons
        self.shelfClipboardConfig = shelfClipboardConfig
        self.registryURL = registryURL
        self.installedModules = installedModules
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        self.hasCompletedOnboarding = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? true
        self.language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        self.blocks = try c.decodeIfPresent([DockBlock].self, forKey: .blocks) ?? Self.default().blocks
        self.systemButtonsPlacement = try c.decodeIfPresent(SystemButtonsPlacement.self, forKey: .systemButtonsPlacement) ?? .left
        self.showLaunchpadButton = try c.decodeIfPresent(Bool.self, forKey: .showLaunchpadButton) ?? true
        self.launchpadMode = try c.decodeIfPresent(LaunchpadActionMode.self, forKey: .launchpadMode) ?? .stageDockGrid
        self.showSpotlightButton = try c.decodeIfPresent(Bool.self, forKey: .showSpotlightButton) ?? true
        self.spotlightMode = try c.decodeIfPresent(SpotlightActionMode.self, forKey: .spotlightMode) ?? .stageDockCommandPalette
        self.showAppBadges = try c.decodeIfPresent(Bool.self, forKey: .showAppBadges) ?? true
        self.protectQuitShortcut = try c.decodeIfPresent(Bool.self, forKey: .protectQuitShortcut) ?? false
        self.displayConfigs = try c.decodeIfPresent([String: DisplayDockConfig].self, forKey: .displayConfigs) ?? [:]
        self.defaultDisplayConfig = try c.decodeIfPresent(DisplayDockConfig.self, forKey: .defaultDisplayConfig) ?? .init()
        self.showOnAllDisplays = try c.decodeIfPresent(Bool.self, forKey: .showOnAllDisplays) ?? true
        self.enabledDisplayUUIDs = try c.decodeIfPresent([String].self, forKey: .enabledDisplayUUIDs) ?? []
        self.appearance = try c.decodeIfPresent(DockAppearanceConfig.self, forKey: .appearance) ?? .init()
        self.indicators = try c.decodeIfPresent(DockIndicatorConfig.self, forKey: .indicators) ?? .init()
        self.overflowBehavior = try c.decodeIfPresent(OverflowBehavior.self, forKey: .overflowBehavior) ?? .autoShrink
        self.workspaces = try c.decodeIfPresent([WorkspaceDefinition].self, forKey: .workspaces) ?? []
        self.workspacePillConfig = try c.decodeIfPresent(WorkspacePillConfig.self, forKey: .workspacePillConfig) ?? .init()
        self.appFolders = try c.decodeIfPresent([AppFolderConfig].self, forKey: .appFolders) ?? []
        self.diskFolders = try c.decodeIfPresent([DiskFolderConfig].self, forKey: .diskFolders) ?? []
        self.customAppIcons = try c.decodeIfPresent([String: CustomIconSpec].self, forKey: .customAppIcons) ?? [:]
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
                        name: "Open",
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
                        islandBackground: false,
                        gap: 6,
                        items: [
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
                    name: "Work",
                    colorHex: "#3B82F6",
                    iconStyle: .mosaic,
                    layoutMode: .autoGrid5050,
                    appBundleIds: ["com.apple.Safari", "com.apple.Terminal"]
                )
            ],
            appFolders: [
                AppFolderConfig(
                    id: "dev-tools",
                    name: "Dev Tools",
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

    public func isDisplayEnabled(_ displayUUID: String) -> Bool {
        showOnAllDisplays || enabledDisplayUUIDs.contains(displayUUID)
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
