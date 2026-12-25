import StageDockCore
import SwiftUI

/// Applies StageDock's active `DockAppearanceConfig` (material, color, opacity, corner radius) to popovers.
public struct StageDockPopoverSurface: ViewModifier {
    public let appearance: DockAppearanceConfig
    public var cornerRadiusOverride: CGFloat?

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    public init(appearance: DockAppearanceConfig, cornerRadiusOverride: CGFloat? = nil) {
        self.appearance = appearance
        self.cornerRadiusOverride = cornerRadiusOverride
    }

    public func body(content: Content) -> some View {
        let radius = cornerRadiusOverride ?? max(12, min(22, CGFloat(appearance.cornerRadius)))
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        content
            .foregroundStyle(foregroundColor)
            .background {
                if reduceTransparency {
                    shape.fill(Color(NSColor.windowBackgroundColor).opacity(0.97))
                } else {
                    switch appearance.materialStyle {
                    case .liquidGlass:
                        let tintColor = Color(stageHex: appearance.barColorHex)
                        let tintOpacity = max(0.03, appearance.opacity * 0.45)
                        if #available(macOS 26.0, *) {
                            shape.fill(Color.clear).glassEffect(.regular.tint(tintColor.opacity(tintOpacity)), in: shape)
                        } else {
                            shape.fill(.ultraThinMaterial.opacity(max(0.75, appearance.opacity)))
                                .overlay(shape.fill(tintColor.opacity(tintOpacity)))
                        }
                    case .solid:
                        shape.fill(Color(stageHex: appearance.barColorHex).opacity(max(0.75, appearance.opacity)))
                    case .oled:
                        shape.fill(Color.black.opacity(max(0.75, appearance.opacity)))
                    }
                }
            }
            .overlay(
                shape.strokeBorder(borderColor, lineWidth: 0.85)
            )
    }

    private var foregroundColor: Color {
        guard appearance.autoContrast else { return .white }
        switch appearance.materialStyle {
        case .solid:
            return LayoutEngine.isLightBackground(hex: appearance.barColorHex) ? .black : .white
        case .oled:
            return .white
        case .liquidGlass:
            if appearance.opacity > 0.65 && LayoutEngine.isLightBackground(hex: appearance.barColorHex) {
                return .black
            }
            return .primary
        }
    }

    private var borderColor: Color {
        switch appearance.materialStyle {
        case .solid:
            return LayoutEngine.isLightBackground(hex: appearance.barColorHex)
                ? Color.black.opacity(0.14)
                : Color.white.opacity(0.16)
        case .oled, .liquidGlass:
            return Color.white.opacity(0.18)
        }
    }
}

public extension View {
    func stageDockPopoverSurface(appearance: DockAppearanceConfig, cornerRadius: CGFloat? = nil) -> some View {
        modifier(StageDockPopoverSurface(appearance: appearance, cornerRadiusOverride: cornerRadius))
    }
}
