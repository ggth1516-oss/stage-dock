import AppKit
import Foundation
import MacSystemKit
import ScreenCaptureKit

/// On-demand window thumbnail capture with a 2s TTL cache and pre-minimization retention.
/// Never opens continuous background ScreenCaptureKit streams.
@MainActor
public final class WindowThumbnailService: ObservableObject {
    private struct CachedEntry {
        let image: NSImage
        let expiresAt: Date
    }

    @Published public private(set) var isScreenRecordingGranted: Bool

    private let cacheTTL: TimeInterval = 2.0
    private var cache: [CGWindowID: CachedEntry] = [:]
    private var lastKnownFrames: [CGWindowID: NSImage] = [:]

    public init() {
        self.isScreenRecordingGranted = PermissionChecker.isScreenRecordingGranted()
    }

    public func refreshPermission() {
        isScreenRecordingGranted = PermissionChecker.isScreenRecordingGranted()
    }

    public func cachedOrLastKnown(for windowID: CGWindowID) -> NSImage? {
        if let entry = cache[windowID], entry.expiresAt > Date() {
            return entry.image
        }
        return lastKnownFrames[windowID]
    }

    /// Captures a single frame on demand via `SCScreenshotManager`. Returns the last-known frame if minimized or cached.
    public func captureThumbnail(
        windowID: CGWindowID,
        isMinimized: Bool = false,
        targetSize: CGSize = CGSize(width: 260, height: 170)
    ) async -> NSImage? {
        guard windowID != 0 else { return nil }

        pruneExpired()
        if let entry = cache[windowID], entry.expiresAt > Date() {
            return entry.image
        }
        if isMinimized, let retained = lastKnownFrames[windowID] {
            return retained
        }

        let granted = PermissionChecker.isScreenRecordingGranted()
        isScreenRecordingGranted = granted
        guard granted else {
            return lastKnownFrames[windowID]
        }

        guard let content = try? await SCShareableContent.current,
              let scWindow = content.windows.first(where: { $0.windowID == windowID })
        else {
            return lastKnownFrames[windowID]
        }

        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let config = SCStreamConfiguration()
        config.width = max(1, Int(targetSize.width * 2))
        config.height = max(1, Int(targetSize.height * 2))
        config.scalesToFit = true
        config.showsCursor = false

        guard #available(macOS 14.0, *),
              let cgImage = try? await SCScreenshotManager.captureImage(
                  contentFilter: filter,
                  configuration: config
              )
        else {
            return lastKnownFrames[windowID]
        }

        let image = NSImage(cgImage: cgImage, size: targetSize)
        cache[windowID] = CachedEntry(image: image, expiresAt: Date().addingTimeInterval(cacheTTL))
        lastKnownFrames[windowID] = image
        return image
    }

    private func pruneExpired() {
        let now = Date()
        cache = cache.filter { $0.value.expiresAt > now }
    }
}
