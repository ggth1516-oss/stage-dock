import AppKit
import CryptoKit
import Foundation

public struct ShelfFileItem: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let url: URL
    public let addedAt: Date

    public init(id: UUID = UUID(), url: URL, addedAt: Date = Date()) {
        self.id = id
        self.url = url
        self.addedAt = addedAt
    }

    public var fileName: String {
        url.lastPathComponent
    }
}

public struct ClipboardEntry: Identifiable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case text(String)
        case image(Data)
    }

    public let id: UUID
    public let contentHash: String
    public let kind: Kind
    public let sourceBundleId: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        contentHash: String,
        kind: Kind,
        sourceBundleId: String?,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.contentHash = contentHash
        self.kind = kind
        self.sourceBundleId = sourceBundleId
        self.createdAt = createdAt
    }

    public var previewText: String {
        switch kind {
        case let .text(str):
            return str.trimmingCharacters(in: .whitespacesAndNewlines)
        case let .image(data):
            return "Image (\(data.count / 1024) KB)"
        }
    }
}

/// Manages the Drag-and-Drop File Shelf and deduplicated Clipboard History.
@MainActor
public final class ShelfClipboardService: ObservableObject {
    @Published public private(set) var shelfItems: [ShelfFileItem] = []
    @Published public private(set) var clipboardHistory: [ClipboardEntry] = []

    public var maxClipboardItems = 50
    public var maxShelfItems = 50

    private let ignoredBundleIDs: Set<String> = [
        "com.agilebits.onepassword7",
        "com.agilebits.onepassword-osx",
        "com.bitwarden.desktop",
        "com.lastpass.LastPass",
        "com.dashlane.dashlanephonefinal",
        "org.keepassxc.keepassxc"
    ]

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var pollTimer: Timer?

    public init() {
        self.lastChangeCount = NSPasteboard.general.changeCount
    }

    public func startClipboardMonitor() {
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollPasteboard()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.pollTimer = timer
    }

    public func stopClipboardMonitor() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    // MARK: - Shelf Operations

    public func addShelfURLs(_ urls: [URL]) {
        for url in urls {
            guard !shelfItems.contains(where: { $0.url == url }) else { continue }
            shelfItems.insert(ShelfFileItem(url: url), at: 0)
        }
        if shelfItems.count > maxShelfItems {
            shelfItems = Array(shelfItems.prefix(maxShelfItems))
        }
    }

    public func removeShelfItem(id: UUID) {
        shelfItems.removeAll { $0.id == id }
    }

    public func clearShelf() {
        shelfItems.removeAll()
    }

    // MARK: - Clipboard Operations

    public func copyEntryToPasteboard(_ entry: ClipboardEntry) {
        pasteboard.clearContents()
        switch entry.kind {
        case let .text(str):
            pasteboard.setString(str, forType: .string)
        case let .image(data):
            pasteboard.setData(data, forType: .png)
        }
        lastChangeCount = pasteboard.changeCount
    }

    public func clearClipboardHistory() {
        clipboardHistory.removeAll()
    }

    private func pollPasteboard() {
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        let sourceBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        if let sourceBundle, ignoredBundleIDs.contains(sourceBundle) {
            return
        }

        if let text = pasteboard.string(forType: .string), !text.isEmpty, text.count <= 256_000 {
            let hash = sha256Hex(Data(text.utf8))
            insertClipboardEntry(ClipboardEntry(contentHash: hash, kind: .text(text), sourceBundleId: sourceBundle))
            return
        }

        if let tiffData = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]),
           pngData.count <= 8 * 1024 * 1024
        {
            let hash = sha256Hex(pngData)
            insertClipboardEntry(ClipboardEntry(contentHash: hash, kind: .image(pngData), sourceBundleId: sourceBundle))
        }
    }

    private func insertClipboardEntry(_ entry: ClipboardEntry) {
        clipboardHistory.removeAll { $0.contentHash == entry.contentHash }
        clipboardHistory.insert(entry, at: 0)
        if clipboardHistory.count > maxClipboardItems {
            clipboardHistory = Array(clipboardHistory.prefix(maxClipboardItems))
        }
    }

    private func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
