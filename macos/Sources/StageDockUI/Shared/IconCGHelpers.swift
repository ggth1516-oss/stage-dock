import AppKit
import CoreImage
import ImageIO
import StageDockCore

extension IconPipeline {
    // MARK: CoreGraphics Rendering Helpers

    func store(_ image: CGImage, forKey key: CacheKey) {
        if cgCache.count >= maxEntries {
            cgCache.removeAll(keepingCapacity: true)
        }
        cgCache[key] = image
    }

    static func isDarkAppearance(_ appearance: NSAppearance?) -> Bool {
        guard let appearance else { return false }
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    public static func wrapExactNSImage(_ cgImage: CGImage, displayScale: CGFloat) -> NSImage {
        let scale = max(1.0, displayScale)
        let pointSize = NSSize(
            width: CGFloat(cgImage.width) / scale,
            height: CGFloat(cgImage.height) / scale
        )
        let image = NSImage(size: pointSize)
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = pointSize
        image.addRepresentation(rep)
        return image
    }

    static func renderExactCGImage(
        from source: NSImage,
        pointSize: CGFloat,
        displayScale: CGFloat,
        appearance: NSAppearance?
    ) -> CGImage? {
        let pixels = IconRenditionChoice.pixels(points: pointSize, displayScale: displayScale)
        let reps = source.representations
        let renditions = reps.map { IconRenditionChoice.Rendition(points: $0.size.width, pixels: $0.pixelsWide) }

        var sourceCG: CGImage?
        if let idx = IconRenditionChoice.sourceIndex(in: renditions, points: pointSize, displayScale: displayScale) {
            let rep = reps[idx]
            var proposed = NSRect(origin: .zero, size: rep.size)
            let repScale = max(1.0, renditions[idx].scale)
            let hints: [NSImageRep.HintKey: Any] = [.ctm: AffineTransform(scale: repScale)]
            let extract = {
                sourceCG = rep.cgImage(forProposedRect: &proposed, context: nil, hints: hints)
            }
            if let appearance {
                appearance.performAsCurrentDrawingAppearance(extract)
            } else {
                extract()
            }
        }

        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: pixels,
                  height: pixels,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else {
            return sourceCG
        }

        ctx.interpolationQuality = .high

        if let sourceCG {
            ctx.draw(sourceCG, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
            return ctx.makeImage()
        }

        // Fallback: stamp nominal 256pt size before NSImage drawing so LaunchServices never picks 32pt.
        let drawCopy = (source.copy() as? NSImage) ?? source
        drawCopy.size = NSSize(width: 256, height: 256)
        let drawFallback = {
            NSGraphicsContext.saveGraphicsState()
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.current = nsCtx
            drawCopy.draw(
                in: NSRect(x: 0, y: 0, width: pixels, height: pixels),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            nsCtx.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
        }
        if let appearance {
            appearance.performAsCurrentDrawingAppearance(drawFallback)
        } else {
            drawFallback()
        }
        return ctx.makeImage()
    }

    public nonisolated static func decodeRawImageCGImage(at url: URL, maxPixelSize: Int = 512) -> CGImage? {
        if url.pathExtension.lowercased() == "svg" {
            guard let svgImage = NSImage(contentsOf: url) else { return nil }
            let side = max(64, maxPixelSize)
            guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
                  let ctx = CGContext(
                      data: nil,
                      width: side,
                      height: side,
                      bitsPerComponent: 8,
                      bytesPerRow: 0,
                      space: srgb,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                  )
            else { return nil }
            ctx.interpolationQuality = .high
            NSGraphicsContext.saveGraphicsState()
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: false)
            NSGraphicsContext.current = nsCtx
            svgImage.draw(
                in: NSRect(x: 0, y: 0, width: side, height: side),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            nsCtx.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
            return ctx.makeImage()
        }

        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(64, maxPixelSize)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    public nonisolated static func decodeAndFrameCustomImage(
        at url: URL,
        pixels: Int,
        paddingFraction: Double = 0.0,
        tintHex: String? = nil
    ) -> CGImage? {
        let targetSide = max(1, pixels)
        guard let decoded = decodeRawImageCGImage(at: url, maxPixelSize: max(targetSide, 512)),
              let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: targetSide,
                  height: targetSide,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else {
            return nil
        }

        ctx.interpolationQuality = .high
        let side = CGFloat(targetSide)
        // Frame inside Apple HIG 82% optical squircle (`body = side * 0.82`)
        let clampedPad = min(0.14, max(0.0, paddingFraction))
        let bodySide = side * (0.82 - clampedPad)
        let inset = (side - bodySide) * 0.5
        let bodyRect = CGRect(x: inset, y: inset, width: bodySide, height: bodySide)
        let cornerRadius = max(2, bodySide * 0.235)
        let clipPath = CGPath(roundedRect: bodyRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        ctx.saveGState()
        ctx.addPath(clipPath)
        ctx.clip()

        let imgW = CGFloat(decoded.width)
        let imgH = CGFloat(decoded.height)
        let fillScale = max(bodyRect.width / max(1, imgW), bodyRect.height / max(1, imgH))
        let drawW = imgW * fillScale
        let drawH = imgH * fillScale
        let drawRect = CGRect(
            x: bodyRect.midX - drawW * 0.5,
            y: bodyRect.midY - drawH * 0.5,
            width: drawW,
            height: drawH
        )
        ctx.draw(decoded, in: drawRect)

        if let tintHex, !tintHex.isEmpty, let tintNS = nsColor(fromHex: tintHex) {
            ctx.setBlendMode(.color)
            ctx.setFillColor(tintNS.withAlphaComponent(0.75).cgColor)
            ctx.fill(bodyRect)
        }
        ctx.restoreGState()

        return ctx.makeImage()
    }

    private nonisolated static func nsColor(fromHex hex: String) -> NSColor? {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else { return nil }
        let r = CGFloat((value >> 16) & 0xFF) / 255.0
        let g = CGFloat((value >> 8) & 0xFF) / 255.0
        let b = CGFloat(value & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}
