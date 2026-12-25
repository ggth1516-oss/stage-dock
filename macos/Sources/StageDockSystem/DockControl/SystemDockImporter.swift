import AppKit
import Foundation
import StageDockCore

public struct SystemDockSnapshot: Sendable, Equatable {
    public let edge: DisplayEdge
    public let iconSize: Double
    public let magnificationEnabled: Bool
    public let magnificationIntensity: Double
    public let nativeAutohide: Bool
    public let pinnedAppBundleIds: [String]
    public let pinnedDiskFolders: [DiskFolderConfig]

    public init(
        edge: DisplayEdge,
        iconSize: Double,
        magnificationEnabled: Bool,
        magnificationIntensity: Double,
        nativeAutohide: Bool,
        pinnedAppBundleIds: [String],
        pinnedDiskFolders: [DiskFolderConfig]
    ) {
        self.edge = edge
        self.iconSize = iconSize
        self.magnificationEnabled = magnificationEnabled
        self.magnificationIntensity = magnificationIntensity
        self.nativeAutohide = nativeAutohide
        self.pinnedAppBundleIds = pinnedAppBundleIds
        self.pinnedDiskFolders = pinnedDiskFolders
    }
}

/// Reads the user's existing macOS Dock preferences (`com.apple.dock`) to seed StageDock cleanly during onboarding.
public enum SystemDockImporter {
    private static var domain: CFString { "com.apple.dock" as CFString }

    public static func readCurrentSystemDock() -> SystemDockSnapshot {
        CFPreferencesAppSynchronize(domain)

        let rawOrientation = (CFPreferencesCopyAppValue("orientation" as CFString, domain) as? String ?? "bottom").lowercased()
        let edge: DisplayEdge = switch rawOrientation {
        case "left": .left
        case "right": .right
        case "top": .top
        default: .bottom
        }

        let rawTileSize = (CFPreferencesCopyAppValue("tilesize" as CFString, domain) as? NSNumber)?.doubleValue ?? 48.0
        let iconSize = min(64.0, max(28.0, rawTileSize))

        let magEnabled = (CFPreferencesCopyAppValue("magnification" as CFString, domain) as? NSNumber)?.boolValue ?? true
        let rawLargeSize = (CFPreferencesCopyAppValue("largesize" as CFString, domain) as? NSNumber)?.doubleValue ?? (iconSize * 1.45)
        let ratio = iconSize > 0 ? max(0.15, min(1.0, (rawLargeSize - iconSize) / iconSize)) : 0.45

        let autohide = (CFPreferencesCopyAppValue("autohide" as CFString, domain) as? NSNumber)?.boolValue ?? false

        var bundleIds: [String] = []
        if let persistentApps = CFPreferencesCopyAppValue("persistent-apps" as CFString, domain) as? [[String: Any]] {
            for entry in persistentApps {
                guard let tileData = entry["tile-data"] as? [String: Any] else { continue }
                if let bid = tileData["bundle-identifier"] as? String, !bid.isEmpty {
                    if !bundleIds.contains(bid) {
                        bundleIds.append(bid)
                    }
                    continue
                }
                if let fileData = tileData["file-data"] as? [String: Any],
                   let urlString = fileData["_CFURLString"] as? String,
                   let url = resolvedURL(from: urlString),
                   let bundleId = Bundle(url: url)?.bundleIdentifier,
                   !bundleIds.contains(bundleId)
                {
                    bundleIds.append(bundleId)
                }
            }
        }

        var diskFolders: [DiskFolderConfig] = []
        var seenPaths: Set<String> = []
        if let persistentOthers = CFPreferencesCopyAppValue("persistent-others" as CFString, domain) as? [[String: Any]] {
            for (idx, entry) in persistentOthers.enumerated() {
                let tileType = (entry["tile-type"] as? String ?? "").lowercased()
                guard tileType.isEmpty || tileType.contains("directory") else { continue }
                guard let tileData = entry["tile-data"] as? [String: Any],
                      let fileData = tileData["file-data"] as? [String: Any],
                      let urlString = fileData["_CFURLString"] as? String,
                      let url = resolvedURL(from: urlString),
                      FileManager.default.fileExists(atPath: url.path)
                else { continue }

                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
                    continue
                }
                let normalizedPath = url.standardizedFileURL.path
                guard !seenPaths.contains(normalizedPath) else { continue }
                seenPaths.insert(normalizedPath)

                let rawLabel = (tileData["file-label"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let label = (rawLabel?.isEmpty == false ? rawLabel! : url.lastPathComponent)
                let showAs = (tileData["showas"] as? NSNumber)?.intValue ?? 0
                let displayMode: FolderDisplayMode = (showAs == 2 || showAs == 1) ? .grid : .list

                diskFolders.append(
                    DiskFolderConfig(
                        id: idx == 0 && normalizedPath.hasSuffix("/Downloads") ? "downloads" : "sys-df-\(idx + 1)",
                        name: label,
                        directoryPath: normalizedPath,
                        colorHex: "#0EA5E9",
                        glyphName: normalizedPath.hasSuffix("/Downloads") ? "download" : "folder",
                        displayMode: displayMode
                    )
                )
            }
        }

        if !bundleIds.isEmpty && !bundleIds.contains("com.apple.finder") {
            bundleIds.insert("com.apple.finder", at: 0)
        }

        return SystemDockSnapshot(
            edge: edge,
            iconSize: iconSize,
            magnificationEnabled: magEnabled,
            magnificationIntensity: ratio,
            nativeAutohide: autohide,
            pinnedAppBundleIds: bundleIds,
            pinnedDiskFolders: diskFolders
        )
    }

    public static func buildConfig(
        from snapshot: SystemDockSnapshot,
        importAppsAndFolders: Bool,
        importSystemGeometry: Bool,
        edgeOverride: DisplayEdge? = nil,
        materialStyle: MaterialStyle = .liquidGlass,
        monochromeMode: Bool = false,
        cornerRadius: Double = 18,
        edgeMargin: Double = 8,
        windowGuard: Bool = true,
        intellihide: Bool = false
    ) -> StageDockConfig {
        var cfg = StageDockConfig.default()
        cfg.hasCompletedOnboarding = true

        if importAppsAndFolders && !snapshot.pinnedAppBundleIds.isEmpty {
            let appItems = snapshot.pinnedAppBundleIds.map { DockItemRef.app(bundleId: $0) }
            if let pinnedIdx = cfg.blocks.firstIndex(where: {
                if case let .zone(z) = $0 { return z.id == "pinned-apps" }
                return false
            }), case var .zone(zone) = cfg.blocks[pinnedIdx] {
                zone.items = appItems
                cfg.blocks[pinnedIdx] = .zone(zone)
            }
        }

        if importAppsAndFolders && !snapshot.pinnedDiskFolders.isEmpty {
            cfg.diskFolders = snapshot.pinnedDiskFolders
            if let utilIdx = cfg.blocks.firstIndex(where: {
                if case let .zone(z) = $0 { return z.id == "utilities" }
                return false
            }), case var .zone(utilZone) = cfg.blocks[utilIdx] {
                utilZone.items.removeAll {
                    if case .diskFolder = $0 { return true }
                    return false
                }
                let folderRefs = snapshot.pinnedDiskFolders.map { DockItemRef.diskFolder(id: $0.id) }
                let insertPos = utilZone.items.firstIndex(of: .shelf) ?? utilZone.items.count
                utilZone.items.insert(contentsOf: folderRefs, at: insertPos)
                cfg.blocks[utilIdx] = .zone(utilZone)
            }
        }

        let targetEdge = edgeOverride ?? (importSystemGeometry ? snapshot.edge : cfg.defaultDisplayConfig.edge)
        cfg.defaultDisplayConfig.edge = targetEdge
        cfg.defaultDisplayConfig.windowGuard = windowGuard
        cfg.defaultDisplayConfig.intellihide = intellihide

        if importSystemGeometry {
            cfg.appearance.iconSize = snapshot.iconSize
            cfg.appearance.magnificationEnabled = snapshot.magnificationEnabled
            cfg.appearance.magnificationIntensity = snapshot.magnificationIntensity
        }

        cfg.appearance.materialStyle = materialStyle
        cfg.appearance.monochromeMode = monochromeMode
        cfg.appearance.cornerRadius = cornerRadius
        cfg.appearance.edgeMargin = edgeMargin
        if materialStyle == .solid {
            cfg.appearance.barColorHex = "#1E222A"
            cfg.appearance.opacity = 0.96
        } else if materialStyle == .oled {
            cfg.appearance.opacity = 0.98
        }

        return cfg
    }

    private static func resolvedURL(from rawString: String) -> URL? {
        if rawString.hasPrefix("file://"), let url = URL(string: rawString) {
            return url
        }
        return URL(fileURLWithPath: rawString)
    }
}
