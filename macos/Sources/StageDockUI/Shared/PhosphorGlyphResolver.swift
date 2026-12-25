import PhosphorSwift
import SwiftUI

// MARK: - PhosphorSwift Curated Glyph Resolver

public enum PhosphorGlyphResolver {
    public struct GlyphOption: Identifiable, Hashable, Sendable {
        public var id: String { rawName }
        public let rawName: String
        public let label: String
    }

    public static let curatedGlyphs: [GlyphOption] = [
        GlyphOption(rawName: "folder", label: "Folder"),
        GlyphOption(rawName: "squares-four", label: "Grid"),
        GlyphOption(rawName: "terminal", label: "Terminal"),
        GlyphOption(rawName: "code", label: "Code"),
        GlyphOption(rawName: "rocket-launch", label: "Rocket"),
        GlyphOption(rawName: "briefcase", label: "Work"),
        GlyphOption(rawName: "globe", label: "Web"),
        GlyphOption(rawName: "music-notes", label: "Music"),
        GlyphOption(rawName: "camera", label: "Photo"),
        GlyphOption(rawName: "book-open", label: "Notes"),
        GlyphOption(rawName: "star", label: "Favorites"),
        GlyphOption(rawName: "lightning", label: "Quick"),
        GlyphOption(rawName: "hammer", label: "Tools"),
        GlyphOption(rawName: "stack", label: "Stack"),
        GlyphOption(rawName: "tray", label: "Shelf"),
        GlyphOption(rawName: "download", label: "Downloads"),
        GlyphOption(rawName: "desktop", label: "Display"),
        GlyphOption(rawName: "cpu", label: "System"),
        GlyphOption(rawName: "cube", label: "Module"),
        GlyphOption(rawName: "game-controller", label: "Games")
    ]

    public static func normalizedRawName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("-") {
            return trimmed.lowercased()
        }
        var out = ""
        for ch in trimmed {
            if ch.isUppercase {
                if !out.isEmpty { out.append("-") }
                out.append(ch.lowercased())
            } else {
                out.append(ch)
            }
        }
        return out
    }

    public static func image(named name: String, weight: Ph.IconWeight = .fill) -> Image? {
        let normalized = normalizedRawName(name)
        if let ph = Ph(rawValue: normalized) {
            return ph.weight(weight)
        }
        return nil
    }
}
