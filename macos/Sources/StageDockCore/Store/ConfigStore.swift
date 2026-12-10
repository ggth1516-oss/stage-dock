import Foundation
import LocalIPCKit

/// Persists `StageDockConfig` atomically to `~/Library/Application Support/StageDock/config.json`.
public final class ConfigStore: Sendable {
    private let store: AtomicJSONStore<StageDockConfig>

    public init(baseDirectory: URL? = nil) {
        self.store = AtomicJSONStore<StageDockConfig>(
            appName: "StageDock",
            fileName: "config.json",
            baseDirectory: baseDirectory
        )
    }

    public var fileURL: URL {
        store.fileURL
    }

    public func loadOrDefault() -> StageDockConfig {
        do {
            if let loaded = try store.load() {
                return loaded
            }
        } catch {
            // Fall back to default config if the file is unreadable or corrupt.
        }
        return .default()
    }

    public func save(_ config: StageDockConfig) throws {
        try store.save(config)
    }

    public func exportJSON(_ config: StageDockConfig) throws -> Data {
        try config.exportJSON()
    }

    public func importJSON(_ data: Data) throws -> StageDockConfig {
        let imported = try StageDockConfig.importJSON(data)
        try save(imported)
        return imported
    }
}
