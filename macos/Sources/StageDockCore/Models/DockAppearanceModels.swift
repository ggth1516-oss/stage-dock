import Foundation

// MARK: - Appearance, Indicators & Overflow

public enum MaterialStyle: String, Codable, Sendable, Equatable, CaseIterable {
    case liquidGlass
    case solid
    case oled
}

public enum WindowGroupingMode: String, Codable, Sendable, Equatable, CaseIterable {
    case byApp
    case perWindow
}

public enum WindowMinimizeEffect: String, Codable, Sendable, Equatable, CaseIterable {
    case scale
    case genie
}

public struct DockAppearanceConfig: Codable, Sendable, Equatable {
    public var materialStyle: MaterialStyle
    public var monochromeMode: Bool
    public var monochromeColorOnHover: Bool
    public var barColorHex: String
    public var autoContrast: Bool
    public var opacity: Double
    public var blurRadius: Double
    public var cornerRadius: Double
    public var edgeMargin: Double
    public var iconSize: Double
    public var padding: Double
    public var magnificationEnabled: Bool
    public var magnificationIntensity: Double
    public var windowGrouping: WindowGroupingMode
    public var clickToMinimize: Bool
    public var dimMinimizedApps: Bool
    public var windowAnimationsEnabled: Bool
    public var minimizeEffect: WindowMinimizeEffect
    public var showWindowPreviewOnHover: Bool
    public var windowPreviewDelayMs: Int
    public var showHoverLabels: Bool

    public init(
        materialStyle: MaterialStyle = .liquidGlass,
        monochromeMode: Bool = false,
        monochromeColorOnHover: Bool = true,
        barColorHex: String = "#16181D",
        autoContrast: Bool = true,
        opacity: Double = 0.86,
        blurRadius: Double = 20,
        cornerRadius: Double = 18,
        edgeMargin: Double = 8,
        iconSize: Double = 46,
        padding: Double = 10,
        magnificationEnabled: Bool = true,
        magnificationIntensity: Double = 0.45,
        windowGrouping: WindowGroupingMode = .byApp,
        clickToMinimize: Bool = true,
        dimMinimizedApps: Bool = true,
        windowAnimationsEnabled: Bool = true,
        minimizeEffect: WindowMinimizeEffect = .scale,
        showWindowPreviewOnHover: Bool = true,
        windowPreviewDelayMs: Int = 220,
        showHoverLabels: Bool = true
    ) {
        self.materialStyle = materialStyle
        self.monochromeMode = monochromeMode
        self.monochromeColorOnHover = monochromeColorOnHover
        self.barColorHex = barColorHex
        self.autoContrast = autoContrast
        self.opacity = opacity
        self.blurRadius = min(40, max(0, blurRadius))
        self.cornerRadius = cornerRadius
        self.edgeMargin = edgeMargin
        self.iconSize = min(64, max(24, iconSize))
        self.padding = padding
        self.magnificationEnabled = magnificationEnabled
        self.magnificationIntensity = magnificationIntensity
        self.windowGrouping = windowGrouping
        self.clickToMinimize = clickToMinimize
        self.dimMinimizedApps = dimMinimizedApps
        self.windowAnimationsEnabled = windowAnimationsEnabled
        self.minimizeEffect = minimizeEffect
        self.showWindowPreviewOnHover = showWindowPreviewOnHover
        self.windowPreviewDelayMs = min(600, max(80, windowPreviewDelayMs))
        self.showHoverLabels = showHoverLabels
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.materialStyle = try c.decodeIfPresent(MaterialStyle.self, forKey: .materialStyle) ?? .liquidGlass
        self.monochromeMode = try c.decodeIfPresent(Bool.self, forKey: .monochromeMode) ?? false
        self.monochromeColorOnHover = try c.decodeIfPresent(Bool.self, forKey: .monochromeColorOnHover) ?? true
        self.barColorHex = try c.decodeIfPresent(String.self, forKey: .barColorHex) ?? "#16181D"
        self.autoContrast = try c.decodeIfPresent(Bool.self, forKey: .autoContrast) ?? true
        self.opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.86
        let rawBlur = try c.decodeIfPresent(Double.self, forKey: .blurRadius) ?? 20
        self.blurRadius = min(40, max(0, rawBlur))
        self.cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 18
        self.edgeMargin = try c.decodeIfPresent(Double.self, forKey: .edgeMargin) ?? 8
        let rawSize = try c.decodeIfPresent(Double.self, forKey: .iconSize) ?? 46
        self.iconSize = min(64, max(24, rawSize))
        self.padding = try c.decodeIfPresent(Double.self, forKey: .padding) ?? 10
        self.magnificationEnabled = try c.decodeIfPresent(Bool.self, forKey: .magnificationEnabled) ?? true
        self.magnificationIntensity = try c.decodeIfPresent(Double.self, forKey: .magnificationIntensity) ?? 0.45
        self.windowGrouping = try c.decodeIfPresent(WindowGroupingMode.self, forKey: .windowGrouping) ?? .byApp
        self.clickToMinimize = try c.decodeIfPresent(Bool.self, forKey: .clickToMinimize) ?? true
        self.dimMinimizedApps = try c.decodeIfPresent(Bool.self, forKey: .dimMinimizedApps) ?? true
        self.windowAnimationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .windowAnimationsEnabled) ?? true
        self.minimizeEffect = try c.decodeIfPresent(WindowMinimizeEffect.self, forKey: .minimizeEffect) ?? .scale
        self.showWindowPreviewOnHover = try c.decodeIfPresent(Bool.self, forKey: .showWindowPreviewOnHover) ?? true
        let rawPreviewDelay = try c.decodeIfPresent(Int.self, forKey: .windowPreviewDelayMs) ?? 220
        self.windowPreviewDelayMs = min(600, max(80, rawPreviewDelay))
        self.showHoverLabels = try c.decodeIfPresent(Bool.self, forKey: .showHoverLabels) ?? true
    }
}

public enum IndicatorMode: String, Codable, Sendable, Equatable, CaseIterable {
    case dots
    case pills
    case underline
    case windowsBackground
    case none
}

public enum ActiveAppHighlight: String, Codable, Sendable, Equatable, CaseIterable {
    case none
    case pill
    case border
    case glow
    case lift
}

public struct DockIndicatorConfig: Codable, Sendable, Equatable {
    public var mode: IndicatorMode
    public var activeAppHighlight: ActiveAppHighlight

    public init(
        mode: IndicatorMode = .dots,
        activeAppHighlight: ActiveAppHighlight = .none
    ) {
        self.mode = mode
        self.activeAppHighlight = activeAppHighlight
    }
}

public enum OverflowBehavior: String, Codable, Sendable, Equatable, CaseIterable {
    case autoShrink
    case scroll
    case chevron
}
