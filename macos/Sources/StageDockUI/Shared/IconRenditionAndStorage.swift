import AppKit
import CoreImage
import ImageIO
import PhosphorSwift
import QuartzCore
import StageDockCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Rendition Selection Math

public enum IconRenditionChoice: Sendable {
    public struct Rendition: Equatable, Sendable {
        public let points: CGFloat
        public let pixels: Int

        public var scale: CGFloat {
            points > 0 ? CGFloat(pixels) / points : 0
        }

        public init(points: CGFloat, pixels: Int) {
            self.points = points
            self.pixels = pixels
        }
    }

    public static func pixels(points: CGFloat, displayScale: CGFloat) -> Int {
        max(1, Int((points * max(1.0, displayScale)).rounded()))
    }

    /// Selects the smallest nominal point size >= `points` whose bitmap also covers `targetPixels`,
    /// preferring representations authored for the target `displayScale`.
    public static func sourceIndex(in renditions: [Rendition], points: CGFloat, displayScale: CGFloat) -> Int? {
        guard !renditions.isEmpty else { return nil }
        let targetPixels = pixels(points: points, displayScale: displayScale)
        let covering = renditions.indices.filter {
            renditions[$0].points >= points && renditions[$0].pixels >= targetPixels
        }
        guard let smallestPoints = covering.map({ renditions[$0].points }).min() else {
            return renditions.indices.max { renditions[$0].pixels < renditions[$1].pixels }
        }
        let atThatSize = covering.filter { renditions[$0].points == smallestPoints }
        let sameScale = atThatSize.filter { abs(renditions[$0].scale - displayScale) < 0.01 }
        let pool = sameScale.isEmpty ? atThatSize : sameScale
        return pool.max { renditions[$0].pixels < renditions[$1].pixels }
    }
}

// MARK: - Persistent Custom Icon Storage

public enum CustomIconStorage {
    public static var directoryURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/Application Support/StageDock/custom-icons", isDirectory: true)
    }

    public static func importImage(from sourceURL: URL) throws -> String {
        let fm = FileManager.default
        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let ext = sourceURL.pathExtension.isEmpty ? "png" : sourceURL.pathExtension.lowercased()
        let fileName = "\(UUID().uuidString.lowercased()).\(ext)"
        let destination = directoryURL.appendingPathComponent(fileName)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: sourceURL, to: destination)
        return fileName
    }

    public static func resolveURL(for pathOrFileName: String?) -> URL? {
        guard let pathOrFileName, !pathOrFileName.isEmpty else { return nil }
        if pathOrFileName.hasPrefix("/") {
            let url = URL(fileURLWithPath: pathOrFileName)
            return FileManager.default.fileExists(atPath: url.path) ? url : nil
        }
        let url = directoryURL.appendingPathComponent(pathOrFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}


