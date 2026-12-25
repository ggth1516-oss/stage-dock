import AppKit
import LocalIPCKit
import StageDockCore
import StageDockModules
import StageDockSystem

// MARK: - Resolved Dock Slot & Actions

public enum ResolvedDockSlot: Identifiable, Sendable {
    case app(
        bundleId: String,
        name: String,
        windowID: CGWindowID?,
        windowTitle: String?,
        bundleURL: URL?,
        isRunning: Bool,
        isActive: Bool,
        isDimmed: Bool,
        pid: pid_t?,
        isPinned: Bool,
        badgeText: String?,
        zoneID: String?
    )
    case systemLaunchpad
    case systemSpotlight
    case systemSettings(isActive: Bool)
    case workspace(WorkspaceDefinition, isActive: Bool)
    case appFolder(AppFolderConfig, zoneID: String?)
    case diskFolder(DiskFolderConfig, zoneID: String?)
    case shelf(count: Int, zoneID: String?)
    case trash(itemCount: Int, zoneID: String?)
    case module(ModuleTileState, zoneID: String?)

    public var id: String {
        switch self {
        case let .app(bundleId, _, windowID, _, _, _, _, _, _, _, _, _):
            windowID.map { "app-\(bundleId)-win-\($0)" } ?? "app-\(bundleId)"
        case .systemLaunchpad: "sys-launchpad"
        case .systemSpotlight: "sys-spotlight"
        case .systemSettings: "sys-settings"
        case let .workspace(ws, _): "ws-\(ws.id)"
        case let .appFolder(folder, _): "app-folder-\(folder.id)"
        case let .diskFolder(folder, _): "disk-folder-\(folder.id)"
        case .shelf: "item-shelf"
        case .trash: "item-trash"
        case let .module(tile, _): "module-\(tile.moduleId)"
        }
    }

    public var zoneID: String? {
        switch self {
        case let .app(_, _, _, _, _, _, _, _, _, _, _, zoneID): zoneID
        case let .appFolder(_, zoneID): zoneID
        case let .diskFolder(_, zoneID): zoneID
        case let .shelf(_, zoneID): zoneID
        case let .trash(_, zoneID): zoneID
        case let .module(_, zoneID): zoneID
        default: nil
        }
    }

    public var itemRef: DockItemRef? {
        switch self {
        case let .app(bundleId, _, _, _, _, _, _, _, _, isPinned, _, _):
            return isPinned ? .app(bundleId: bundleId) : nil
        case let .appFolder(folder, _): return .appFolder(id: folder.id)
        case let .diskFolder(folder, _): return .diskFolder(id: folder.id)
        case .shelf: return .shelf
        case .trash: return .trash
        case let .module(tile, _): return .module(id: tile.moduleId)
        default: return nil
        }
    }
}

public struct DockBarActions {
    public var onActivateApp: (String, Bool) -> Void
    public var onActivateWindow: (pid_t, CGWindowID) -> Void
    public var onMinimizeApp: (pid_t) -> Void
    public var onQuitApp: (pid_t, Bool) -> Void
    public var onTogglePin: (String) -> Void
    public var onPinExternalApp: (String, String?, String?) -> Void
    public var onReorderPinnedItem: (DockItemRef, DockItemRef, String) -> Void
    public var onCreateZone: () -> Void
    public var onOpenSettings: () -> Void
    public var onQuitStageDock: () -> Void
    public var onLaunchpad: () -> Void
    public var onSpotlight: () -> Void
    public var onShowWindowPreview: (TrackedApp, String?) -> Void
    public var onHoverWindowPreview: ((TrackedApp, String?) -> Void)?
    public var onHoverSlotChanged: (String, Bool) -> Void
    public var onShowHoverLabel: (String, String) -> Void
    public var onHideHoverLabel: () -> Void
    public var onActivateWorkspace: (WorkspaceDefinition) -> Void
    public var onAddAppToWorkspace: (String, String?) -> Void
    public var onOpenAppFolder: (AppFolderConfig, String) -> Void
    public var onOpenDiskFolder: (DiskFolderConfig, String) -> Void
    public var onAddAppToFolder: (String, String) -> Void
    public var onOpenShelf: (String) -> Void
    public var onDropFilesToShelf: ([URL]) -> Void
    public var onOpenFilesWithApp: ([URL], String) -> Void
    public var onTrashFiles: ([URL]) -> Void
    public var onEmptyTrash: () -> Void
    public var onOpenModule: (String, String) -> Void
    public var onEditCustomIcon: (ResolvedDockSlot) -> Void
    public var onShowInFinder: (URL) -> Void
    public var onScrollOffsetChanged: ((CGFloat) -> Void)?
    public var onToggleDefaultLock: ((TrackedApp, WindowLockMode) -> Void)?

    public init(
        onActivateApp: @escaping (String, Bool) -> Void,
        onActivateWindow: @escaping (pid_t, CGWindowID) -> Void = { _, _ in },
        onMinimizeApp: @escaping (pid_t) -> Void,
        onQuitApp: @escaping (pid_t, Bool) -> Void = { _, _ in },
        onTogglePin: @escaping (String) -> Void,
        onPinExternalApp: @escaping (String, String?, String?) -> Void = { _, _, _ in },
        onReorderPinnedItem: @escaping (DockItemRef, DockItemRef, String) -> Void = { _, _, _ in },
        onCreateZone: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onQuitStageDock: @escaping () -> Void,
        onLaunchpad: @escaping () -> Void,
        onSpotlight: @escaping () -> Void,
        onShowWindowPreview: @escaping (TrackedApp, String?) -> Void = { _, _ in },
        onHoverWindowPreview: ((TrackedApp, String?) -> Void)? = nil,
        onHoverSlotChanged: @escaping (String, Bool) -> Void = { _, _ in },
        onShowHoverLabel: @escaping (String, String) -> Void = { _, _ in },
        onHideHoverLabel: @escaping () -> Void = {},
        onActivateWorkspace: @escaping (WorkspaceDefinition) -> Void = { _ in },
        onAddAppToWorkspace: @escaping (String, String?) -> Void = { _, _ in },
        onOpenAppFolder: @escaping (AppFolderConfig, String) -> Void = { _, _ in },
        onOpenDiskFolder: @escaping (DiskFolderConfig, String) -> Void = { _, _ in },
        onAddAppToFolder: @escaping (String, String) -> Void = { _, _ in },
        onOpenShelf: @escaping (String) -> Void = { _ in },
        onDropFilesToShelf: @escaping ([URL]) -> Void = { _ in },
        onOpenFilesWithApp: @escaping ([URL], String) -> Void = { _, _ in },
        onTrashFiles: @escaping ([URL]) -> Void = { _ in },
        onEmptyTrash: @escaping () -> Void = {},
        onOpenModule: @escaping (String, String) -> Void = { _, _ in },
        onEditCustomIcon: @escaping (ResolvedDockSlot) -> Void = { _ in },
        onShowInFinder: @escaping (URL) -> Void = { _ in },
        onScrollOffsetChanged: ((CGFloat) -> Void)? = nil,
        onToggleDefaultLock: ((TrackedApp, WindowLockMode) -> Void)? = nil
    ) {
        self.onActivateApp = onActivateApp
        self.onActivateWindow = onActivateWindow
        self.onMinimizeApp = onMinimizeApp
        self.onQuitApp = onQuitApp
        self.onTogglePin = onTogglePin
        self.onPinExternalApp = onPinExternalApp
        self.onReorderPinnedItem = onReorderPinnedItem
        self.onCreateZone = onCreateZone
        self.onOpenSettings = onOpenSettings
        self.onQuitStageDock = onQuitStageDock
        self.onLaunchpad = onLaunchpad
        self.onSpotlight = onSpotlight
        self.onShowWindowPreview = onShowWindowPreview
        self.onHoverWindowPreview = onHoverWindowPreview
        self.onHoverSlotChanged = onHoverSlotChanged
        self.onShowHoverLabel = onShowHoverLabel
        self.onHideHoverLabel = onHideHoverLabel
        self.onActivateWorkspace = onActivateWorkspace
        self.onAddAppToWorkspace = onAddAppToWorkspace
        self.onOpenAppFolder = onOpenAppFolder
        self.onOpenDiskFolder = onOpenDiskFolder
        self.onAddAppToFolder = onAddAppToFolder
        self.onOpenShelf = onOpenShelf
        self.onDropFilesToShelf = onDropFilesToShelf
        self.onOpenFilesWithApp = onOpenFilesWithApp
        self.onTrashFiles = onTrashFiles
        self.onEmptyTrash = onEmptyTrash
        self.onOpenModule = onOpenModule
        self.onEditCustomIcon = onEditCustomIcon
        self.onShowInFinder = onShowInFinder
        self.onScrollOffsetChanged = onScrollOffsetChanged
        self.onToggleDefaultLock = onToggleDefaultLock
    }
}

// MARK: - Deterministic Layout Model

public struct ResolvedDockBlock {
    public let id: String
    public let zoneID: String?
    public let isSpacer: Bool
    public let spacerMode: SpacerMode?
    public let island: Bool
    public let gap: Double
    public let slots: [ResolvedDockSlot]
}

public struct DockRestingLayout {
    public let blocks: [ResolvedDockBlock]
    public let overflowSlots: [ResolvedDockSlot]
    public let effectiveIconSize: Double
    public let flexibleSpacerLength: CGFloat
    public let restingCenters: [String: CGFloat]
    public let slotRectsInPanel: [String: CGRect]
    public let shelfMainLength: CGFloat
    public let shelfThickness: CGFloat
    public let shelfRectInPanel: CGRect
    public let panelSize: CGSize
    public let innerHeadroom: CGFloat
    public let sideHeadroom: CGFloat
    public let usesFloatingIslands: Bool
}
