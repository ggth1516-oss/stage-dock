import Foundation
import LocalIPCKit

// MARK: - Custom Icons

public enum CustomIconKind: String, Codable, Sendable, Equatable, CaseIterable {
    case `default`
    case phosphor
    case image
}

public struct CustomIconSpec: Codable, Sendable, Equatable {
    public var kind: CustomIconKind
    public var glyphName: String?
    public var colorHex: String?
    public var imageFileName: String?
    public var tintEnabled: Bool
    public var padding: Double

    public init(
        kind: CustomIconKind = .default,
        glyphName: String? = nil,
        colorHex: String? = nil,
        imageFileName: String? = nil,
        tintEnabled: Bool = false,
        padding: Double = 0.0
    ) {
        self.kind = kind
        self.glyphName = glyphName
        self.colorHex = colorHex
        self.imageFileName = imageFileName
        self.tintEnabled = tintEnabled
        self.padding = min(0.14, max(0.0, padding))
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try c.decodeIfPresent(CustomIconKind.self, forKey: .kind) ?? .default
        self.glyphName = try c.decodeIfPresent(String.self, forKey: .glyphName)
        self.colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex)
        self.imageFileName = try c.decodeIfPresent(String.self, forKey: .imageFileName)
        self.tintEnabled = try c.decodeIfPresent(Bool.self, forKey: .tintEnabled) ?? false
        let rawPadding = try c.decodeIfPresent(Double.self, forKey: .padding) ?? 0.0
        self.padding = min(0.14, max(0.0, rawPadding))
    }
}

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
    public var customImagePath: String?
    public var customIcon: CustomIconSpec?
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
        customImagePath: String? = nil,
        customIcon: CustomIconSpec? = nil,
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
        self.customImagePath = customImagePath
        self.customIcon = customIcon
        self.layoutMode = layoutMode
        self.soloMode = soloMode
        self.appBundleIds = appBundleIds
        self.savedFrames = savedFrames
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#3B82F6"
        self.iconStyle = try c.decodeIfPresent(WorkspaceIconStyle.self, forKey: .iconStyle) ?? .mosaic
        self.customIconName = try c.decodeIfPresent(String.self, forKey: .customIconName)
        self.customImagePath = try c.decodeIfPresent(String.self, forKey: .customImagePath)
        self.customIcon = try c.decodeIfPresent(CustomIconSpec.self, forKey: .customIcon)
        self.layoutMode = try c.decodeIfPresent(WorkspaceLayoutMode.self, forKey: .layoutMode) ?? .autoGrid5050
        self.soloMode = try c.decodeIfPresent(Bool.self, forKey: .soloMode) ?? false
        self.appBundleIds = try c.decodeIfPresent([String].self, forKey: .appBundleIds) ?? []
        self.savedFrames = try c.decodeIfPresent([String: IPCRect].self, forKey: .savedFrames) ?? [:]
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
    public var customIcon: CustomIconSpec?
    public var appBundleIds: [String]

    public init(
        id: String,
        name: String,
        colorHex: String = "#6366F1",
        glyphName: String = "folder",
        customImagePath: String? = nil,
        customIcon: CustomIconSpec? = nil,
        appBundleIds: [String] = []
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.glyphName = glyphName
        self.customImagePath = customImagePath
        self.customIcon = customIcon
        self.appBundleIds = appBundleIds
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#6366F1"
        self.glyphName = try c.decodeIfPresent(String.self, forKey: .glyphName) ?? "folder"
        self.customImagePath = try c.decodeIfPresent(String.self, forKey: .customImagePath)
        self.customIcon = try c.decodeIfPresent(CustomIconSpec.self, forKey: .customIcon)
        self.appBundleIds = try c.decodeIfPresent([String].self, forKey: .appBundleIds) ?? []
    }
}

public struct DiskFolderConfig: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    public var directoryPath: String
    public var colorHex: String
    public var glyphName: String
    public var customImagePath: String?
    public var customIcon: CustomIconSpec?
    public var displayMode: FolderDisplayMode

    public init(
        id: String,
        name: String,
        directoryPath: String,
        colorHex: String = "#0EA5E9",
        glyphName: String = "folder",
        customImagePath: String? = nil,
        customIcon: CustomIconSpec? = nil,
        displayMode: FolderDisplayMode = .grid
    ) {
        self.id = id
        self.name = name
        self.directoryPath = directoryPath
        self.colorHex = colorHex
        self.glyphName = glyphName
        self.customImagePath = customImagePath
        self.customIcon = customIcon
        self.displayMode = displayMode
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.directoryPath = try c.decode(String.self, forKey: .directoryPath)
        self.colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? "#0EA5E9"
        self.glyphName = try c.decodeIfPresent(String.self, forKey: .glyphName) ?? "folder"
        self.customImagePath = try c.decodeIfPresent(String.self, forKey: .customImagePath)
        self.customIcon = try c.decodeIfPresent(CustomIconSpec.self, forKey: .customIcon)
        self.displayMode = try c.decodeIfPresent(FolderDisplayMode.self, forKey: .displayMode) ?? .grid
    }
}

public struct ShelfClipboardConfig: Codable, Sendable, Equatable {
    public var openFoldersOnHover: Bool
    public var hoverIntentDelayMs: Int
    public var clipboardMonitorEnabled: Bool
    public var persistClipboardHistory: Bool
    public var captureScreenshotsToClipboard: Bool
    public var shakeToSummonShelf: Bool
    public var clipboardHistoryLimit: Int
    public var shelfMaxItems: Int

    public init(
        openFoldersOnHover: Bool = false,
        hoverIntentDelayMs: Int = 140,
        clipboardMonitorEnabled: Bool = true,
        persistClipboardHistory: Bool = true,
        captureScreenshotsToClipboard: Bool = true,
        shakeToSummonShelf: Bool = true,
        clipboardHistoryLimit: Int = 50,
        shelfMaxItems: Int = 50
    ) {
        self.openFoldersOnHover = openFoldersOnHover
        self.hoverIntentDelayMs = min(500, max(60, hoverIntentDelayMs))
        self.clipboardMonitorEnabled = clipboardMonitorEnabled
        self.persistClipboardHistory = persistClipboardHistory
        self.captureScreenshotsToClipboard = captureScreenshotsToClipboard
        self.shakeToSummonShelf = shakeToSummonShelf
        self.clipboardHistoryLimit = clipboardHistoryLimit
        self.shelfMaxItems = shelfMaxItems
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.openFoldersOnHover = try c.decodeIfPresent(Bool.self, forKey: .openFoldersOnHover) ?? false
        let rawDelay = try c.decodeIfPresent(Int.self, forKey: .hoverIntentDelayMs) ?? 140
        self.hoverIntentDelayMs = min(500, max(60, rawDelay))
        self.clipboardMonitorEnabled = try c.decodeIfPresent(Bool.self, forKey: .clipboardMonitorEnabled) ?? true
        self.persistClipboardHistory = try c.decodeIfPresent(Bool.self, forKey: .persistClipboardHistory) ?? true
        self.captureScreenshotsToClipboard = try c.decodeIfPresent(Bool.self, forKey: .captureScreenshotsToClipboard) ?? true
        self.shakeToSummonShelf = try c.decodeIfPresent(Bool.self, forKey: .shakeToSummonShelf) ?? true
        self.clipboardHistoryLimit = try c.decodeIfPresent(Int.self, forKey: .clipboardHistoryLimit) ?? 50
        self.shelfMaxItems = try c.decodeIfPresent(Int.self, forKey: .shelfMaxItems) ?? 50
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
