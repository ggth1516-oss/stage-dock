import CryptoKit
import Foundation
import LocalIPCKit
import StageDockCore

public enum ModuleRegistryError: Error, Sendable, CustomStringConvertible {
    case invalidRegistryURL
    case downloadFailed(String)
    case sha256Mismatch(expected: String, actual: String)
    case executableMissing(String)

    public var description: String {
        switch self {
        case .invalidRegistryURL:
            "Invalid module registry URL"
        case let .downloadFailed(reason):
            "Module download failed: \(reason)"
        case let .sha256Mismatch(expected, actual):
            "SHA-256 verification failed (expected \(expected), got \(actual))"
        case let .executableMissing(path):
            "Module executable missing at \(path)"
        }
    }
}

/// Fetches `registry.json`, verifies SHA-256 checksums, detects Homebrew deps, and manages child module processes.
@MainActor
public final class ModuleRegistryService: ObservableObject {
    private struct RegistryCatalogEnvelope: Codable {
        let modules: [ModuleManifest]
    }

    @Published public private(set) var availableManifests: [ModuleManifest] = []
    @Published public private(set) var runningModuleIDs: Set<String> = []
    @Published public private(set) var lastError: String?
    @Published public private(set) var isRefreshing = false

    public let modulesRootDirectory: URL
    private var runningProcesses: [String: Process] = [:]

    public init(modulesRootDirectory: URL? = nil) {
        if let modulesRootDirectory {
            self.modulesRootDirectory = modulesRootDirectory
        } else {
            self.modulesRootDirectory = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/StageDock/Modules", isDirectory: true)
        }
    }

    // MARK: - Registry Parsing & SHA-256

    public nonisolated static func parseRegistry(_ data: Data) throws -> [ModuleManifest] {
        let decoder = JSONDecoder()
        if let envelope = try? decoder.decode(RegistryCatalogEnvelope.self, from: data) {
            return envelope.modules
        }
        return try decoder.decode([ModuleManifest].self, from: data)
    }

    public nonisolated static func sha256Hex(for data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public nonisolated static func verifySHA256(data: Data, expectedHex: String) -> Bool {
        sha256Hex(for: data).lowercased() == expectedHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public func fetchRegistry(from urlString: String) async {
        guard let url = URL(string: urlString) else {
            lastError = ModuleRegistryError.invalidRegistryURL.description
            return
        }
        isRefreshing = true
        lastError = nil
        defer { isRefreshing = false }

        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            availableManifests = try Self.parseRegistry(data)
        } catch {
            lastError = error.localizedDescription
        }
    }

    // MARK: - Install & Homebrew Detection

    public func installModule(
        manifest: ModuleManifest,
        downloadURL: URL
    ) async throws -> InstalledModuleRecord {
        let (data, _) = try await URLSession.shared.data(from: downloadURL)
        let actualHash = Self.sha256Hex(for: data)
        guard actualHash.lowercased() == manifest.sha256.lowercased() else {
            throw ModuleRegistryError.sha256Mismatch(expected: manifest.sha256, actual: actualHash)
        }

        let moduleDir = modulesRootDirectory.appendingPathComponent(manifest.id, isDirectory: true)
        try FileManager.default.createDirectory(at: moduleDir, withIntermediateDirectories: true)

        let binaryName = URL(fileURLWithPath: manifest.executable).lastPathComponent
        let destURL = moduleDir.appendingPathComponent(binaryName.isEmpty ? manifest.id : binaryName)
        try data.write(to: destURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destURL.path)

        return InstalledModuleRecord(
            id: manifest.id,
            name: manifest.name,
            version: manifest.version,
            kind: manifest.kind,
            executablePath: destURL.path,
            enabled: true,
            sha256: actualHash
        )
    }

    public nonisolated static func isHomebrewBinaryInstalled(_ binaryName: String) -> Bool {
        let candidates = [
            "/opt/homebrew/bin/\(binaryName)",
            "/usr/local/bin/\(binaryName)"
        ]
        return candidates.contains { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public func installHomebrewDependency(_ spec: HomebrewDependencySpec) async -> Bool {
        let brewPath = FileManager.default.isExecutableFile(atPath: "/opt/homebrew/bin/brew")
            ? "/opt/homebrew/bin/brew"
            : "/usr/local/bin/brew"
        guard FileManager.default.isExecutableFile(atPath: brewPath) else {
            lastError = "Homebrew not found at /opt/homebrew/bin/brew"
            return false
        }

        return await Task.detached(priority: .utility) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: brewPath)
            proc.arguments = ["install", spec.formula]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
                return proc.terminationStatus == 0
            } catch {
                return false
            }
        }.value
    }

    // MARK: - Child Process Lifecycle (0% RAM/CPU when OFF)

    public func setModuleEnabled(_ record: InstalledModuleRecord, enabled: Bool, socketPath: String) {
        if enabled {
            launchModule(record, socketPath: socketPath)
        } else {
            terminateModule(id: record.id)
        }
    }

    public func launchModule(_ record: InstalledModuleRecord, socketPath: String) {
        guard runningProcesses[record.id] == nil else { return }
        guard FileManager.default.isExecutableFile(atPath: record.executablePath) else {
            lastError = ModuleRegistryError.executableMissing(record.executablePath).description
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: record.executablePath)
        var env = ProcessInfo.processInfo.environment
        env["STAGEDOCK_IPC_SOCKET"] = socketPath
        proc.environment = env
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice

        proc.terminationHandler = { [weak self, weak proc] _ in
            Task { @MainActor [weak self, weak proc] in
                guard let self, let proc, self.runningProcesses[record.id] === proc else { return }
                self.runningProcesses.removeValue(forKey: record.id)
                self.runningModuleIDs.remove(record.id)
            }
        }

        do {
            try proc.run()
            runningProcesses[record.id] = proc
            runningModuleIDs.insert(record.id)
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func terminateModule(id: String) {
        guard let proc = runningProcesses.removeValue(forKey: id) else {
            runningModuleIDs.remove(id)
            return
        }
        if proc.isRunning {
            proc.terminate()
        }
        runningModuleIDs.remove(id)
    }

    public func terminateAll() {
        for id in Array(runningProcesses.keys) {
            terminateModule(id: id)
        }
    }

    public func uninstallModule(id: String) {
        terminateModule(id: id)
        let moduleDir = modulesRootDirectory.appendingPathComponent(id, isDirectory: true)
        try? FileManager.default.removeItem(at: moduleDir)
    }
}
