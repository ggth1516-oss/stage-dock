import AppKit
import Foundation
import MacSystemKit
@preconcurrency import ScreenCaptureKit

/// On-demand window thumbnail capture with a 2s TTL cache, pre-minimization retention,
/// single-snapshot capture sessions, and host-display scale accuracy.
@MainActor
public final class WindowThumbnailService: ObservableObject {
    public struct CaptureSession: @unchecked Sendable {
        fileprivate let windowsByID: [CGWindowID: SCWindow]
    }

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

    /// Fetches `SCShareableContent.current` once per hover batch.
    /// Never triggers a permission prompt (`CGPreflightScreenCaptureAccess` gate).
    public func makeCaptureSession() async -> CaptureSession? {
        let granted = PermissionChecker.isScreenRecordingGranted()
        isScreenRecordingGranted = granted
        guard granted else { return nil }
        guard let content = try? await SCShareableContent.current else { return nil }
        var map: [CGWindowID: SCWindow] = [:]
        for win in content.windows where map[win.windowID] == nil {
            map[win.windowID] = win
        }
        return CaptureSession(windowsByID: map)
    }

    public func captureThumbnail(
        windowID: CGWindowID,
        isMinimized: Bool = false,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        maxBounds: CGSize = CGSize(width: 320, height: 240),
        session: CaptureSession? = nil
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

        let scWindow: SCWindow?
        if let session {
            scWindow = session.windowsByID[windowID]
        } else if let fresh = await makeCaptureSession() {
            scWindow = fresh.windowsByID[windowID]
        } else {
            scWindow = nil
        }

        guard let scWindow else {
            return lastKnownFrames[windowID]
        }

        let scale = max(1.0, displayScale)
        let sourceSize = scWindow.frame.size
        let fittedLogical = Self.aspectFittedSize(for: sourceSize, within: maxBounds)

        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let config = SCStreamConfiguration()
        config.width = max(1, Int(round(fittedLogical.width * scale)))
        config.height = max(1, Int(round(fittedLogical.height * scale)))
        config.scalesToFit = true
        config.showsCursor = false

        guard #available(macOS 14.0, *),
              let cgImage = try? await SCScreenshotManager.captureImage(
                  contentFilter: filter,
                  configuration: config
              ),
              cgImage.width > 1,
              cgImage.height > 1,
              !Self.isLikelyTransparent(cgImage)
        else {
            return lastKnownFrames[windowID]
        }

        let logicalSize = NSSize(
            width: max(1, CGFloat(cgImage.width) / scale),
            height: max(1, CGFloat(cgImage.height) / scale)
        )
        let image = NSImage(size: logicalSize)
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = logicalSize
        image.addRepresentation(rep)

        cache[windowID] = CachedEntry(image: image, expiresAt: Date().addingTimeInterval(cacheTTL))
        lastKnownFrames[windowID] = image
        return image
    }

    public static func displayScale(for displayUUID: String) -> CGFloat {
        for screen in NSScreen.screens {
            let sid = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
            if DisplayGeometry.persistentDisplayUUID(for: sid) == displayUUID {
                return max(1.0, screen.backingScaleFactor)
            }
        }
        return max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)
    }

    public static func aspectFittedSize(for source: CGSize, within maxBounds: CGSize) -> CGSize {
        guard source.width > 1, source.height > 1 else {
            return CGSize(width: min(240, maxBounds.width), height: min(150, maxBounds.height))
        }
        let scale = min(maxBounds.width / source.width, maxBounds.height / source.height)
        return CGSize(
            width: max(1, round(source.width * scale)),
            height: max(1, round(source.height * scale))
        )
    }

    private nonisolated static func isLikelyTransparent(_ cgImage: CGImage) -> Bool {
        guard let dataProvider = cgImage.dataProvider,
              let data = dataProvider.data,
              let bytes = CFDataGetBytePtr(data)
        else { return false }
        let length = CFDataGetLength(data)
        let bpp = max(4, cgImage.bitsPerPixel / 8)
        let stride = max(bpp, (length / 64))
        var offset = bpp - 1
        while offset < length {
            if bytes[offset] > 2 { return false }
            offset += stride
        }
        return true
    }

    private func pruneExpired() {
        let now = Date()
        cache = cache.filter { $0.value.expiresAt > now }
    }
}
