import AppKit
import PhosphorSwift
@preconcurrency import QuickLookUI
import StageDockCore
import SwiftUI

@MainActor
private final class QuickLookCoordinator: NSObject, @MainActor QLPreviewPanelDataSource {
    static let shared = QuickLookCoordinator()
    var previewURLs: [URL] = []

    func show(url: URL) {
        previewURLs = [url]
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        previewURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        previewURLs[index] as NSURL
    }
}

public struct DiskFolderPopoverView: View {
    public let folder: DiskFolderConfig
    public let onModeChanged: (FolderDisplayMode) -> Void

    @State private var displayMode: FolderDisplayMode
    @State private var entries: [URL] = []
    @State private var selectedURL: URL?

    public init(folder: DiskFolderConfig, onModeChanged: @escaping (FolderDisplayMode) -> Void) {
        self.folder = folder
        self.onModeChanged = onModeChanged
        self._displayMode = State(initialValue: folder.displayMode)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(folder.name)
                    .font(.headline)
                Spacer()
                Picker("", selection: $displayMode) {
                    Text("Lista").tag(FolderDisplayMode.list)
                    Text("Siatka").tag(FolderDisplayMode.grid)
                }
                .pickerStyle(.segmented)
                .frame(width: 120)
                .onChange(of: displayMode) { newMode in
                    onModeChanged(newMode)
                }

                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: folder.directoryPath))
                } label: {
                    Ph.arrowSquareOut.regular.frame(width: 14, height: 14)
                }
                .buttonStyle(.plain)
                .help("Otwórz w Finder")
            }

            if entries.isEmpty {
                Text("Folder jest pusty")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                ScrollView {
                    if displayMode == .grid {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 10) {
                            ForEach(entries, id: \.self) { url in
                                diskItemTile(url)
                            }
                        }
                    } else {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(entries, id: \.self) { url in
                                diskItemRow(url)
                            }
                        }
                    }
                }
                .frame(maxHeight: 280)
            }
        }
        .padding(12)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .onAppear { loadEntries() }
        .onExitCommand { QuickLookCoordinator.shared.previewURLs = [] }
    }

    @ViewBuilder
    private func diskItemTile(_ url: URL) -> some View {
        let isSelected = selectedURL == url
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 38, height: 38)
            Text(url.lastPathComponent)
                .font(.caption2)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        .onTapGesture(count: 2) {
            NSWorkspace.shared.open(url)
        }
        .onTapGesture {
            selectedURL = url
            QuickLookCoordinator.shared.show(url: url)
        }
        .onDrag {
            NSItemProvider(object: url as NSURL)
        }
    }

    @ViewBuilder
    private func diskItemRow(_ url: URL) -> some View {
        let isSelected = selectedURL == url
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 18, height: 18)
            Text(url.lastPathComponent)
                .font(.caption)
                .lineLimit(1)
            Spacer()
            Button {
                QuickLookCoordinator.shared.show(url: url)
            } label: {
                Ph.eye.regular.frame(width: 12, height: 12)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .onTapGesture(count: 2) {
            NSWorkspace.shared.open(url)
        }
        .onTapGesture {
            selectedURL = url
        }
        .onDrag {
            NSItemProvider(object: url as NSURL)
        }
    }

    private func loadEntries() {
        let dirURL = URL(fileURLWithPath: folder.directoryPath)
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: dirURL,
            includingPropertiesForKeys: [.isHiddenKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        entries = Array(urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }.prefix(60))
    }
}

public struct AppFolderPopoverView: View {
    public let folder: AppFolderConfig
    public let onLaunchApp: (String) -> Void

    public init(folder: AppFolderConfig, onLaunchApp: @escaping (String) -> Void) {
        self.folder = folder
        self.onLaunchApp = onLaunchApp
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(folder.name)
                .font(.headline)

            if folder.appBundleIds.isEmpty {
                Text("Przeciągnij aplikację z paska na ikonę folderu, aby ją dodać.")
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
                                if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
                                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                                        .resizable()
                                        .frame(width: 36, height: 36)
                                    Text(url.deletingPathExtension().lastPathComponent)
                                        .font(.caption2)
                                        .lineLimit(1)
                                } else {
                                    Ph.appWindow.regular.frame(width: 32, height: 32)
                                    Text(bundleId).font(.caption2).lineLimit(1)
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
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }
}
