import AppKit
import QuartzCore
import SwiftUI

// MARK: - Trilinear Mipmapped CALayer View

private final class NoAnimationActionDelegate: NSObject, CALayerDelegate, Sendable {
    static let shared = NoAnimationActionDelegate()
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)? {
        NSNull()
    }
}

private final class TrilinearIconContainerView: NSView {
    let imageLayer = CALayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        imageLayer.contentsGravity = .resize
        imageLayer.minificationFilter = .trilinear
        imageLayer.magnificationFilter = .trilinear
        imageLayer.minificationFilterBias = 0.0
        imageLayer.shouldRasterize = false
        imageLayer.delegate = NoAnimationActionDelegate.shared
        layer?.addSublayer(imageLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        imageLayer.frame = bounds
    }
}

/// GPU-mipmapped (`minificationFilter = .trilinear`) `CALayer` wrapper for zero-shimmer 1x and 2x icon scaling.
public struct TrilinearIconView: NSViewRepresentable {
    public let cgImage: CGImage
    public let displayScale: CGFloat

    public init(cgImage: CGImage, displayScale: CGFloat = 2.0) {
        self.cgImage = cgImage
        self.displayScale = displayScale
    }

    public func makeNSView(context: Context) -> NSView {
        let view = TrilinearIconContainerView(frame: .zero)
        view.imageLayer.contents = cgImage
        view.imageLayer.contentsScale = max(1.0, displayScale)
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? TrilinearIconContainerView else { return }
        if (view.imageLayer.contents as AnyObject?) !== (cgImage as AnyObject) {
            view.imageLayer.contents = cgImage
        }
        let targetScale = max(1.0, displayScale)
        if abs(view.imageLayer.contentsScale - targetScale) > 0.01 {
            view.imageLayer.contentsScale = targetScale
        }
        if view.imageLayer.frame != view.bounds {
            view.imageLayer.frame = view.bounds
        }
    }
}

// MARK: - Unified Squircle Tile & Color Helpers

/// Cohesive macOS-style squircle tile with Apple HIG 82% optical inset (`size * 0.82`).
public struct SquircleIconTile<Glyph: View>: View {
    public let size: CGFloat
    public let topColor: Color
    public let bottomColor: Color
    public let glyphColor: Color
    public let glyph: Glyph

    public init(
        size: CGFloat,
        topColor: Color = Color(red: 0.24, green: 0.26, blue: 0.30),
        bottomColor: Color = Color(red: 0.13, green: 0.14, blue: 0.17),
        glyphColor: Color = Color.white.opacity(0.92),
        @ViewBuilder glyph: () -> Glyph
    ) {
        self.size = size
        self.topColor = topColor
        self.bottomColor = bottomColor
        self.glyphColor = glyphColor
        self.glyph = glyph()
    }

    public var body: some View {
        let bodySize = max(16, size * 0.82)
        let cornerRadius = max(5, bodySize * 0.235)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            shape.fill(LinearGradient(colors: [topColor, bottomColor], startPoint: .top, endPoint: .bottom))
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.18), Color.clear], startPoint: .top, endPoint: .center))
            shape.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.36), Color.white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 0.75
            )
            glyph.foregroundStyle(glyphColor)
        }
        .frame(width: bodySize, height: bodySize)
        .shadow(color: .black.opacity(0.28), radius: 2.5, y: 1)
        .frame(width: size, height: size)
    }
}

public extension Color {
    init(stageHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = Color(red: 0.09, green: 0.09, blue: 0.11)
            return
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self = Color(red: r, green: g, blue: b)
    }

    func toHexString() -> String {
        let nsColor = NSColor(self).usingColorSpace(.sRGB) ?? NSColor(red: 0.1, green: 0.1, blue: 0.12, alpha: 1)
        let r = max(0, min(255, Int(round(nsColor.redComponent * 255))))
        let g = max(0, min(255, Int(round(nsColor.greenComponent * 255))))
        let b = max(0, min(255, Int(round(nsColor.blueComponent * 255))))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
