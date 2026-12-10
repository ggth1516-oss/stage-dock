import Foundation
import LocalIPCKit

// MARK: - Workspaces

public enum WorkspaceLayoutMode: String, Codable, Sendable, Equatable, CaseIterable {
    case autoGrid5050
    case autoGrid6040
    case autoGrid3Cols
    case savedFrames
}

public enum WorkspaceIconStyle: String, Codable, Sendable, Equatable, CaseIterable {
    case none
    case mosaic
    case custom
}

public struct WorkspaceDefinition: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var colorHex: String
    public var iconStyle: WorkspaceIconStyle
    public var customIconName: String?
    public var layoutMode: WorkspaceLayoutMode
    public var soloMode: Bool
    public var appBundleIds: [String]
    public var savedFrames: [String: IPCRect]

    public init(
        id: String,
        name: String,
        colorHex: String = "#3B82F6",
        iconStyle: WorkspaceIconStyle = .mosaic,
        customIconName: String? = nil,
        layoutMode: WorkspaceLayoutMode = .autoGrid5050,
        soloMode: Bool = false,
        appBundleIds: [String] = [],
        savedFrames: [String: IPCRect] = [:]
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.iconStyle = iconStyle
        self.customIconName = customIconName
        self.layoutMode = layoutMode
        self.soloMode = soloMode
        self.appBundleIds = appBundleIds
        self.savedFrames = savedFrames
    }
}

public struct WorkspacePillConfig: Codable, Sendable, Equatable {
    public var wsShowBorderGlow: Bool
    public var wsShowColorDot: Bool
    public var wsShowLabels: Bool
    public var wsPillRadius: Double
    public var groupFocusEnabled: Bool

    public init(
        wsShowBorderGlow: Bool = true,
        wsShowColorDot: Bool = true,
        wsShowLabels: Bool = true,
        wsPillRadius: Double = 10,
        groupFocusEnabled: Bool = true
    ) {
        self.wsShowBorderGlow = wsShowBorderGlow
        self.wsShowColorDot = wsShowColorDot
        self.wsShowLabels = wsShowLabels
        self.wsPillRadius = wsPillRadius
        self.groupFocusEnabled = groupFocusEnabled
    }
}

// MARK: - Folders, Shelf & Modules

public enum FolderDisplayMode: String, Codable, Sendable, Equatable, CaseIterable {
    case list
    case grid
}

public struct AppFolderConfig: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var colorHex: String
    public var glyphName: String
    public var customImagePath: String?
    public var appBundleIds: [String]

    public init(
        id: String,
        name: String,
        colorHex: String = "#6366F1",
        glyphName: String = "folder",
        customImagePath: String? = nil,
        appBundleIds: [String] = []
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.glyphName = glyphName
        self.customImagePath = customImagePath
        self.appBundleIds = appBundleIds
    }
}

public struct DiskFolderConfig: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var directoryPath: String
    public var colorHex: String
    public var glyphName: String
    public var customImagePath: String?
    public var displayMode: FolderDisplayMode

    public init(
        id: String,
        name: String,
        directoryPath: String,
        colorHex: String = "#0EA5E9",
        glyphName: String = "folder",
        customImagePath: String? = nil,
        displayMode: FolderDisplayMode = .grid
    ) {
        self.id = id
        self.name = name
        self.directoryPath = directoryPath
        self.colorHex = colorHex
        self.glyphName = glyphName
        self.customImagePath = customImagePath
        self.displayMode = displayMode
    }
}

public struct ShelfClipboardConfig: Codable, Sendable, Equatable {
    public var openFoldersOnHover: Bool
    public var hoverIntentDelayMs: Int
    public var clipboardHistoryLimit: Int
    public var shelfMaxItems: Int

    public init(
        openFoldersOnHover: Bool = false,
        hoverIntentDelayMs: Int = 140,
        clipboardHistoryLimit: Int = 50,
        shelfMaxItems: Int = 50
    ) {
        self.openFoldersOnHover = openFoldersOnHover
        self.hoverIntentDelayMs = hoverIntentDelayMs
        self.clipboardHistoryLimit = clipboardHistoryLimit
        self.shelfMaxItems = shelfMaxItems
    }
}

public struct InstalledModuleRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var version: String
    public var kind: ModuleKind
    public var executablePath: String
    public var enabled: Bool
    public var sha256: String

    public init(
        id: String,
        name: String,
        version: String,
        kind: ModuleKind,
        executablePath: String,
        enabled: Bool = true,
        sha256: String
    ) {
        self.id = id
        self.name = name
        self.version = version
        self.kind = kind
        self.executablePath = executablePath
        self.enabled = enabled
        self.sha256 = sha256
    }
}
