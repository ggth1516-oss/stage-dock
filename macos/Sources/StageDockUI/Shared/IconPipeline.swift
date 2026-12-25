import AppKit
import CoreImage
import ImageIO
import PhosphorSwift
import QuartzCore
import StageDockCore
import SwiftUI
import UniformTypeIdentifiers


/// Exact-pixel (`1x` and `2x`) icon extraction, pre-downsampling, and custom image decoding pipeline.
@MainActor
public final class IconPipeline: ObservableObject {
    public static let shared = IconPipeline()
    @Published public private(set) var asyncDecodeRevision: Int = 0

    struct CacheKey: Hashable {
        let id: String
        let pixels: Int
        let isDark: Bool
    }

    var cgCache: [CacheKey: CGImage] = [:]
    private var pendingCustomDecodes: Set<CacheKey> = []
    let maxEntries = 640

    private init() {}

    public func invalidateAll() {
        cgCache.removeAll(keepingCapacity: true)
    }

    // MARK: Native App, File & Trash Icons

    public func cgImage(
        forBundleId bundleId: String?,
        bundleURL: URL?,
        pointSize: CGFloat = 64,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        appearance: NSAppearance? = NSApp?.effectiveAppearance
    ) -> CGImage? {
        let resolvedURL = bundleURL
            ?? bundleId.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0).first?.bundleURL }
            ?? bundleId.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        guard let url = resolvedURL else {
            return nil
        }

        let isDark = Self.isDarkAppearance(appearance)
        let pixels = IconRenditionChoice.pixels(points: pointSize, displayScale: displayScale)
        let key = CacheKey(id: "app::\(bundleId ?? "")::\(url.path)", pixels: pixels, isDark: isDark)
        if let cached = cgCache[key] {
            return cached
        }

        let sourceImage: NSImage
        if let bundleId,
           let runningIcon = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first?.icon
        {
            sourceImage = runningIcon
        } else {
            sourceImage = NSWorkspace.shared.icon(forFile: url.path)
        }

        guard let cg = Self.renderExactCGImage(
            from: sourceImage,
            pointSize: pointSize,
            displayScale: displayScale,
            appearance: appearance
        ) else {
            return nil
        }
        store(cg, forKey: key)
        return cg
    }

    public func cgImage(
        forFilePath path: String,
        pointSize: CGFloat = 64,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        cacheKey: String? = nil,
        appearance: NSAppearance? = NSApp?.effectiveAppearance
    ) -> CGImage? {
        let isDark = Self.isDarkAppearance(appearance)
        let pixels = IconRenditionChoice.pixels(points: pointSize, displayScale: displayScale)
        let key = CacheKey(id: cacheKey ?? "file::\(path)", pixels: pixels, isDark: isDark)
        if let cached = cgCache[key] {
            return cached
        }

        let nsImage: NSImage
        if FileManager.default.fileExists(atPath: path) {
            nsImage = NSWorkspace.shared.icon(forFile: path)
        } else {
            nsImage = NSWorkspace.shared.icon(for: .folder)
        }

        guard let cg = Self.renderExactCGImage(
            from: nsImage,
            pointSize: pointSize,
            displayScale: displayScale,
            appearance: appearance
        ) else {
            return nil
        }
        store(cg, forKey: key)
        return cg
    }

    public func trashCGImage(
        pointSize: CGFloat = 64,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        isFull: Bool = false,
        appearance: NSAppearance? = NSApp?.effectiveAppearance
    ) -> CGImage? {
        let isDark = Self.isDarkAppearance(appearance)
        let pixels = IconRenditionChoice.pixels(points: pointSize, displayScale: displayScale)
        let key = CacheKey(id: isFull ? "__system_full_trash_icon__" : "__system_trash_icon__", pixels: pixels, isDark: isDark)
        if let cached = cgCache[key] {
            return cached
        }

        let icnsName = isFull ? "FullTrashIcon.icns" : "TrashIcon.icns"
        let trashICNSPath = "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/\(icnsName)"
        let sourceImage = NSImage(contentsOfFile: trashICNSPath) ?? NSWorkspace.shared.icon(for: .folder)
        guard let cg = Self.renderExactCGImage(
            from: sourceImage,
            pointSize: pointSize,
            displayScale: displayScale,
            appearance: appearance
        ) else {
            return nil
        }
        store(cg, forKey: key)
        return cg
    }

    // MARK: User-Imported Custom Images (PNG / JPG / SVG)

    /// Decodes a custom image synchronously if small/immediate or pre-warms asynchronously off-main-thread.
    /// Never uses `NSWorkspace.shared.icon(forFile:)`.
    public func customImageCGImage(
        pathOrFileName: String,
        pointSize: CGFloat = 64,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        paddingFraction: Double = 0.0,
        tintHex: String? = nil,
        synchronousIfUncached: Bool = true
    ) -> CGImage? {
        guard let url = CustomIconStorage.resolveURL(for: pathOrFileName) else {
            return nil
        }
        let pixels = IconRenditionChoice.pixels(points: pointSize, displayScale: displayScale)
        let padKey = Int((paddingFraction * 100).rounded())
        let tintKey = tintHex ?? "none"
        let key = CacheKey(id: "custom::\(url.path)::\(padKey)::\(tintKey)", pixels: pixels, isDark: false)
        if let cached = cgCache[key] {
            return cached
        }

        if synchronousIfUncached {
            guard let cg = Self.decodeAndFrameCustomImage(
                at: url,
                pixels: pixels,
                paddingFraction: paddingFraction,
                tintHex: tintHex
            ) else {
                return nil
            }
            store(cg, forKey: key)
            return cg
        }

        if !pendingCustomDecodes.contains(key) {
            pendingCustomDecodes.insert(key)
            Task.detached(priority: .userInitiated) { [weak self] in
                let decoded = Self.decodeAndFrameCustomImage(
                    at: url,
                    pixels: pixels,
                    paddingFraction: paddingFraction,
                    tintHex: tintHex
                )
                await MainActor.run {
                    guard let self else { return }
                    self.pendingCustomDecodes.remove(key)
                    if let decoded {
                        self.store(decoded, forKey: key)
                        self.asyncDecodeRevision &+= 1
                    }
                }
            }
        }
        return nil
    }

    /// Exact-pixel `1:1` NSImage wrapper (uses `NSBitmapImageRep` with `size = pixels / displayScale`).
    public func nsImage(
        forBundleId bundleId: String?,
        bundleURL: URL?,
        pointSize: CGFloat = 46,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0
    ) -> NSImage? {
        guard let cg = cgImage(
            forBundleId: bundleId,
            bundleURL: bundleURL,
            pointSize: pointSize,
            displayScale: displayScale
        ) else {
            return nil
        }
        return Self.wrapExactNSImage(cg, displayScale: displayScale)
    }

    public func nsImage(
        forFilePath path: String,
        pointSize: CGFloat = 46,
        displayScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2.0,
        cacheKey: String? = nil
    ) -> NSImage {
        if let cg = cgImage(
            forFilePath: path,
            pointSize: pointSize,
            displayScale: displayScale,
            cacheKey: cacheKey
        ) {
            return Self.wrapExactNSImage(cg, displayScale: displayScale)
        }
        return NSWorkspace.shared.icon(forFile: path)
    }

    // Compatibility wrappers matching legacy callers
    public func icon(forBundleId bundleId: String?, bundleURL: URL?) -> NSImage? {
        nsImage(forBundleId: bundleId, bundleURL: bundleURL, pointSize: 48, displayScale: NSScreen.main?.backingScaleFactor ?? 2.0)
    }

    public func icon(forFilePath path: String, cacheKey: String? = nil) -> NSImage {
        nsImage(forFilePath: path, pointSize: 48, displayScale: NSScreen.main?.backingScaleFactor ?? 2.0, cacheKey: cacheKey)
    }

}

public typealias AppIconCache = IconPipeline

