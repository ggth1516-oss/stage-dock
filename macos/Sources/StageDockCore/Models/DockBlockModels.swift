import Foundation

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

public enum DockAutoHideMode: String, Codable, Sendable, Equatable, CaseIterable {
    case alwaysVisible
    case smartIntellihide
    case alwaysAutoHide
}

public struct DisplayDockConfig: Codable, Sendable, Equatable {
    public var edge: DisplayEdge
    public var autoHideMode: DockAutoHideMode
    public var autoHideRevealDelayMs: Int
    public var windowGuard: Bool
    public var filterWindowsPerMonitor: Bool
    public var defaultLockMode: WindowLockMode

    public var intellihide: Bool {
        get { autoHideMode != .alwaysVisible }
        set { autoHideMode = newValue ? .smartIntellihide : .alwaysVisible }
    }

    enum CodingKeys: String, CodingKey {
        case edge
        case autoHideMode
        case autoHideRevealDelayMs
        case intellihide
        case windowGuard
        case filterWindowsPerMonitor
        case defaultLockMode
    }

    public init(
        edge: DisplayEdge = .bottom,
        intellihide: Bool = false,
        autoHideMode: DockAutoHideMode? = nil,
        autoHideRevealDelayMs: Int = 80,
        windowGuard: Bool = true,
        filterWindowsPerMonitor: Bool = false,
        defaultLockMode: WindowLockMode = .lockPosition
    ) {
        self.edge = edge
        self.autoHideMode = autoHideMode ?? (intellihide ? .smartIntellihide : .alwaysVisible)
        self.autoHideRevealDelayMs = min(500, max(0, autoHideRevealDelayMs))
        self.windowGuard = windowGuard
        self.filterWindowsPerMonitor = filterWindowsPerMonitor
        self.defaultLockMode = defaultLockMode
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.edge = try c.decodeIfPresent(DisplayEdge.self, forKey: .edge) ?? .bottom
        if let explicitMode = try c.decodeIfPresent(DockAutoHideMode.self, forKey: .autoHideMode) {
            self.autoHideMode = explicitMode
        } else {
            let legacyIntellihide = try c.decodeIfPresent(Bool.self, forKey: .intellihide) ?? false
            self.autoHideMode = legacyIntellihide ? .smartIntellihide : .alwaysVisible
        }
        let rawRevealDelay = try c.decodeIfPresent(Int.self, forKey: .autoHideRevealDelayMs) ?? 80
        self.autoHideRevealDelayMs = min(500, max(0, rawRevealDelay))
        self.windowGuard = try c.decodeIfPresent(Bool.self, forKey: .windowGuard) ?? true
        self.filterWindowsPerMonitor = try c.decodeIfPresent(Bool.self, forKey: .filterWindowsPerMonitor) ?? false
        self.defaultLockMode = try c.decodeIfPresent(WindowLockMode.self, forKey: .defaultLockMode) ?? .lockPosition
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(edge, forKey: .edge)
        try c.encode(autoHideMode, forKey: .autoHideMode)
        try c.encode(autoHideRevealDelayMs, forKey: .autoHideRevealDelayMs)
        try c.encode(intellihide, forKey: .intellihide)
        try c.encode(windowGuard, forKey: .windowGuard)
        try c.encode(filterWindowsPerMonitor, forKey: .filterWindowsPerMonitor)
        try c.encode(defaultLockMode, forKey: .defaultLockMode)
    }
}
