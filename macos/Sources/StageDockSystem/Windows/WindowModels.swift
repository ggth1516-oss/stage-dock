import CoreGraphics
import Foundation
import StageDockCore

public struct TrackedWindow: Identifiable, Sendable, Equatable {
    public let id: CGWindowID
    public let pid: pid_t
    public let bundleIdentifier: String
    public let title: String
    public let frame: CGRect
    public let displayUUID: String
    public let isMinimized: Bool
    public let isFullScreen: Bool

    public init(
        id: CGWindowID,
        pid: pid_t,
        bundleIdentifier: String,
        title: String,
        frame: CGRect,
        displayUUID: String,
        isMinimized: Bool = false,
        isFullScreen: Bool = false
    ) {
        self.id = id
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.title = title
        self.frame = frame
        self.displayUUID = displayUUID
        self.isMinimized = isMinimized
        self.isFullScreen = isFullScreen
    }
}

public struct TrackedApp: Identifiable, Sendable, Equatable {
    public let id: String
    public let pid: pid_t
    public let name: String
    public let bundleURL: URL?
    public let isActive: Bool
    public let isHidden: Bool
    public let windows: [TrackedWindow]

    public init(
        id: String,
        pid: pid_t,
        name: String,
        bundleURL: URL?,
        isActive: Bool,
        isHidden: Bool,
        windows: [TrackedWindow]
    ) {
        self.id = id
        self.pid = pid
        self.name = name
        self.bundleURL = bundleURL
        self.isActive = isActive
        self.isHidden = isHidden
        self.windows = windows
    }
}

public struct ReservedDockArea: Sendable, Equatable {
    public let rect: CGRect
    public let edge: DisplayEdge
    public let displayUUID: String

    public init(rect: CGRect, edge: DisplayEdge, displayUUID: String) {
        self.rect = rect
        self.edge = edge
        self.displayUUID = displayUUID
    }
}
