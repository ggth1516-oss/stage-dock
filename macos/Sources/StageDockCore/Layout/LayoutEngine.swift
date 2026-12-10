import Foundation

/// Pure layout, magnification, and contrast calculations for StageDock.
public enum LayoutEngine: Sendable {
    public static let minimumAutoShrinkIconSize: Double = 20.0

    /// Computes effective icon size, scaling smoothly down to `20pt` minimum in `autoShrink` mode
    /// when the required dock length exceeds `availableLength`.
    public static func effectiveIconSize(
        requestedSize: Double,
        itemCount: Int,
        fixedSpacerTotal: Double = 0,
        spacing: Double,
        padding: Double,
        availableLength: Double,
        overflowBehavior: OverflowBehavior
    ) -> Double {
        let clampedRequested = max(minimumAutoShrinkIconSize, requestedSize)
        guard overflowBehavior == .autoShrink, itemCount > 0, availableLength > 0 else {
            return clampedRequested
        }

        let totalGaps = Double(max(itemCount - 1, 0)) * spacing
        let fixedOverhead = (padding * 2.0) + totalGaps + fixedSpacerTotal
        let usableForIcons = availableLength - fixedOverhead
        guard usableForIcons > 0 else {
            return minimumAutoShrinkIconSize
        }

        let maxPerIcon = floor(usableForIcons / Double(itemCount))
        return max(minimumAutoShrinkIconSize, min(clampedRequested, maxPerIcon))
    }

    /// Parabolic wave magnification curve across dock slots.
    /// Returns a scale factor in `[1.0, 1.0 + intensity]`.
    public static func magnificationScale(
        distanceFromCursor: Double,
        maxRadius: Double,
        intensity: Double,
        enabled: Bool
    ) -> Double {
        guard enabled, intensity > 0, maxRadius > 0 else {
            return 1.0
        }
        let absDist = abs(distanceFromCursor)
        guard absDist < maxRadius else {
            return 1.0
        }
        let normalized = absDist / maxRadius
        // Smooth parabolic falloff: 1 at center, 0 at edge.
        let falloff = (1.0 - normalized * normalized)
        return 1.0 + (intensity * falloff)
    }

    /// Computes WCAG relative luminance in `[0.0, 1.0]` for a `#RRGGBB` hex color.
    public static func relativeLuminance(hex: String) -> Double {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            return 0.0
        }

        func linearize(_ channel: Double) -> Double {
            channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }

        let r = linearize(Double((value >> 16) & 0xFF) / 255.0)
        let g = linearize(Double((value >> 8) & 0xFF) / 255.0)
        let b = linearize(Double(value & 0xFF) / 255.0)
        return (0.2126 * r) + (0.7152 * g) + (0.0722 * b)
    }

    /// Returns `true` when the bar background is light enough to require dark foreground contrast.
    public static func isLightBackground(hex: String) -> Bool {
        relativeLuminance(hex: hex) > 0.45
    }

    /// Returns `true` only for indicator modes that reserve an edge strip (`dots`, `pills`, `underline`).
    /// `windowsBackground` and `none` return `false` so icons remain symmetrically centered.
    public static func hasEdgeIndicators(for mode: IndicatorMode) -> Bool {
        switch mode {
        case .dots, .pills, .underline:
            true
        case .windowsBackground, .none:
            false
        }
    }
}
