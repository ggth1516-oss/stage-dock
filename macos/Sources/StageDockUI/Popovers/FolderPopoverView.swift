import AppKit
import PhosphorSwift
import QuickLookThumbnailing
@preconcurrency import QuickLookUI
import StageDockCore
import SwiftUI

@MainActor
final class QuickLookCoordinator: NSObject, @MainActor QLPreviewPanelDataSource {
    static let shared = QuickLookCoordinator()
    var previewURLs: [URL] = []

    func show(url: URL) {
        previewURLs = [url]
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func toggle(url: URL) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible, previewURLs == [url] {
            panel.orderOut(nil)
        } else {
            show(url: url)
        }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        previewURLs[index] as NSURL
    }
}

public struct DiskFolderPopoverView: View {
    private enum SortMode: String, CaseIterable {
        case name
        case dateModified
        case kind
    }

    public let folder: DiskFolderConfig
    public let appearance: DockAppearanceConfig
    public let onModeChanged: (FolderDisplayMode) -> Void

    @ObservedObject private var l10n = AppLocalization.shared
    @State private var displayMode: FolderDisplayMode
    @State private var sortMode: SortMode = .dateModified
    @State private var filterQuery = ""
    @State private var currentDirectoryURL: URL
    @State private var entries: [URL] = []
    @State private var thumbnails: [URL: CGImage] = [:]
    @State private var selectedURL: URL?
    @State private var spaceKeyMonitor: Any?

    public init(folder: DiskFolderConfig, appearance: DockAppearanceConfig = DockAppearanceConfig(), onModeChanged: @escaping (FolderDisplayMode) -> Void) {
        self.folder = folder
        self.appearance = appearance
        self.onModeChanged = onModeChanged
        self._displayMode = State(initialValue: folder.displayMode)
        self._currentDirectoryURL = State(initialValue: URL(fileURLWithPath: folder.directoryPath))
    }

    private var isInsideSubfolder: Bool {
        currentDirectoryURL.standardizedFileURL.path != URL(fileURLWithPath: folder.directoryPath).standardizedFileURL.path
    }

    private var filteredEntries: [URL] {
        let trimmed = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return entries }
        return entries.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(trimmed) }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                if isInsideSubfolder {
                    Button {
                        currentDirectoryURL = currentDirectoryURL.deletingLastPathComponent()
                    } label: {
                        HStack(spacing: 3) {
                            Ph.caretLeft.bold.frame(width: 11, height: 11)
                            Text(l10n.t(.backFolder)).font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Text(isInsideSubfolder ? currentDirectoryURL.lastPathComponent : folder.name)
                    .font(.headline)
                    .lineLimit(1)

                Spacer()

                Picker("", selection: $displayMode) {
                    Text(l10n.t(.folderList)).tag(FolderDisplayMode.list)
                    Text(l10n.t(.folderGrid)).tag(FolderDisplayMode.grid)
                }
                .pickerStyle(.segmented)
                .frame(width: 110)
                .onChange(of: displayMode) { newMode in
                    onModeChanged(newMode)
                }

                Button {
                    NSWorkspace.shared.open(currentDirectoryURL)
                } label: {
                    Ph.arrowSquareOut.regular.frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .help(l10n.t(.openInFinder))
            }

            HStack(spacing: 6) {
                TextField(l10n.t(.filterFilesPlaceholder), text: $filterQuery)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)

                Picker("", selection: $sortMode) {
                    Text(l10n.t(.sortByDate)).tag(SortMode.dateModified)
                    Text(l10n.t(.sortByName)).tag(SortMode.name)
                    Text(l10n.t(.sortByKind)).tag(SortMode.kind)
                }
                .labelsHidden()
                .frame(width: 98)
                .controlSize(.small)
            }

            if filteredEntries.isEmpty {
                Text(l10n.t(.folderEmpty))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 110)
            } else {
                ScrollView {
                    if displayMode == .grid {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 10) {
                            ForEach(filteredEntries, id: \.self) { url in
                                diskItemTile(url)
                            }
                        }
                    } else {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(filteredEntries, id: \.self) { url in
                                diskItemRow(url)
                            }
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
        }
        .padding(12)
        .frame(width: 360)
        .stageDockPopoverSurface(appearance: appearance)
        .task(id: "\(currentDirectoryURL.path)::\(sortMode.rawValue)") {
            await loadEntriesAsync()
        }
        .onAppear {
            installSpaceMonitor()
        }
        .onDisappear {
            removeSpaceMonitor()
        }
        .onExitCommand {
            QuickLookCoordinator.shared.previewURLs = []
        }
    }

    private func openOrDrillDown(_ url: URL) {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
           isDir.boolValue,
           url.pathExtension.lowercased() != "app"
        {
            filterQuery = ""
            currentDirectoryURL = url
        } else {
            NSWorkspace.shared.open(url)
        }
    }

    @ViewBuilder
    private func diskItemTile(_ url: URL) -> some View {
        let isSelected = selectedURL == url
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0

        AppKitFileDragContainer(urls: [url]) {
            VStack(spacing: 4) {
                if let thumb = thumbnails[url] {
                    TrilinearIconView(cgImage: thumb, displayScale: scale)
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                } else if let cg = IconPipeline.shared.cgImage(forFilePath: url.path, pointSize: 38, displayScale: scale) {
                    TrilinearIconView(cgImage: cg, displayScale: scale)
                        .frame(width: 38, height: 38)
                }
                Text(url.lastPathComponent)
                    .font(.caption2)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .padding(6)
            .frame(maxWidth: .infinity)
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                openOrDrillDown(url)
            }
            .onTapGesture {
                selectedURL = url
            }
        }
    }

    @ViewBuilder
    private func diskItemRow(_ url: URL) -> some View {
        let isSelected = selectedURL == url
        let scale = NSScreen.main?.backingScaleFactor ?? 2.0

        AppKitFileDragContainer(urls: [url]) {
            HStack(spacing: 8) {
                if let cg = IconPipeline.shared.cgImage(forFilePath: url.path, pointSize: 18, displayScale: scale) {
                    TrilinearIconView(cgImage: cg, displayScale: scale)
                        .frame(width: 18, height: 18)
                }
                Text(url.lastPathComponent)
                    .font(.caption)
                    .lineLimit(1)
                Spacer()
                Button {
                    selectedURL = url
                    QuickLookCoordinator.shared.show(url: url)
                } label: {
                    Ph.eye.regular.frame(width: 12, height: 12)
                }
                .buttonStyle(.plain)
                .help(l10n.t(.quickLookHint))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                openOrDrillDown(url)
            }
            .onTapGesture {
                selectedURL = url
            }
        }
    }

    private func installSpaceMonitor() {
        removeSpaceMonitor()
        spaceKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let isTypingInTextField = (NSApp.keyWindow?.firstResponder is NSTextView) || (NSApp.keyWindow?.firstResponder is NSText)
            if event.keyCode == 49, modifiers.isEmpty, !isTypingInTextField, let selectedURL {
                QuickLookCoordinator.shared.toggle(url: selectedURL)
                return nil
            }
            return event
        }
    }

    private func removeSpaceMonitor() {
        if let spaceKeyMonitor {
            NSEvent.removeMonitor(spaceKeyMonitor)
            self.spaceKeyMonitor = nil
        }
    }

    private func loadEntriesAsync() async {
        let dirURL = currentDirectoryURL
        let mode = sortMode
        let loaded: [URL] = await Task.detached(priority: .userInitiated) {
            let keys: [URLResourceKey] = [.isHiddenKey, .contentModificationDateKey, .isDirectoryKey]
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: dirURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )) ?? []

            let sorted: [URL] = urls.sorted { a, b in
                switch mode {
                case .name:
                    return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
                case .dateModified:
                    let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return da > db
                case .kind:
                    let ea = a.pathExtension.lowercased()
                    let eb = b.pathExtension.lowercased()
                    if ea != eb { return ea < eb }
                    return a.lastPathComponent.localizedStandardCompare(b.lastPathComponent) == .orderedAscending
                }
            }
            return Array(sorted.prefix(120))
        }.value

        entries = loaded
        thumbnails.removeAll()
        selectedURL = loaded.first

        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        for url in loaded.prefix(36) {
            guard !Task.isCancelled else { break }
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: 48, height: 48),
                scale: scale,
                representationTypes: .thumbnail
            )
            if let rep = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                thumbnails[url] = rep.cgImage
            }
        }
    }
}

public struct AppFolderPopoverView: View {
    public let folder: AppFolderConfig
    public let appearance: DockAppearanceConfig
    public let onLaunchApp: (String) -> Void

    @ObservedObject private var l10n = AppLocalization.shared

    public init(folder: AppFolderConfig, appearance: DockAppearanceConfig = DockAppearanceConfig(), onLaunchApp: @escaping (String) -> Void) {
        self.folder = folder
        self.appearance = appearance
        self.onLaunchApp = onLaunchApp
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(folder.name)
                .font(.headline)

            if folder.appBundleIds.isEmpty {
                Text(l10n.t(.appFolderEmptyHint))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 240, height: 64)
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 10) {
                    ForEach(folder.appBundleIds, id: \.self) { bundleId in
                        Button {
                            onLaunchApp(bundleId)
                        } label: {
                            VStack(spacing: 4) {
                                let scale = NSScreen.main?.backingScaleFactor ?? 2.0
                                if let cg = IconPipeline.shared.cgImage(forBundleId: bundleId, bundleURL: nil, pointSize: 36, displayScale: scale) {
                                    TrilinearIconView(cgImage: cg, displayScale: scale)
                                        .frame(width: 36, height: 36)
                                    Text(NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId)?.deletingPathExtension().lastPathComponent ?? bundleId)
                                        .font(.caption2)
                                        .lineLimit(1)
                                } else {
                                    Ph.appWindow.regular.frame(width: 32, height: 32)
                                    Text(bundleId.components(separatedBy: ".").last ?? bundleId).font(.caption2).lineLimit(1)
                                }
                            }
                            .frame(width: 64)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 280)
            }
        }
        .padding(12)
        .stageDockPopoverSurface(appearance: appearance)
    }
}
