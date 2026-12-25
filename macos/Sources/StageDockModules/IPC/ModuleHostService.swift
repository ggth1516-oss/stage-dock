import Combine
import Foundation
import LocalIPCKit
import StageDockCore

public struct IPCLogEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestamp: Date
    public let direction: String
    public let method: String
    public let summary: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        direction: String,
        method: String,
        summary: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.direction = direction
        self.method = method
        self.summary = summary
    }
}

public struct EphemeralTileEntry: Identifiable, Sendable, Equatable {
    public var id: String { tile.moduleId }
    public let tile: ModuleTileState
    public let expiresAt: Date

    public init(tile: ModuleTileState, expiresAt: Date) {
        self.tile = tile
        self.expiresAt = expiresAt
    }
}

/// Hosts the local Unix Domain Socket (`0600`) for out-of-process StageDock micro-apps and companion modules.
@MainActor
public final class ModuleHostService: ObservableObject {
    @Published public private(set) var isRunning = false
    @Published public private(set) var registeredModuleIDs: Set<String> = []
    @Published public private(set) var moduleTiles: [String: ModuleTileState] = [:]
    @Published public private(set) var ephemeralTiles: [String: EphemeralTileEntry] = [:]
    @Published public private(set) var modulePopovers: [String: DeclarativePopoverModel] = [:]
    @Published public private(set) var spotlightItemsByModule: [String: [SpotlightItem]] = [:]
    @Published public private(set) var ipcLogs: [IPCLogEntry] = []

    public let socketPath: String
    public var onPresentPopover: ((String, DeclarativePopoverModel) -> Void)?
    public var onOpenCompanion: ((String) -> Void)?
    public var onActionCallback: ((String, String) -> Void)?

    private var server: StageDockSocketServer?
    private var ephemeralExpiryTasks: [String: Task<Void, Never>] = [:]
    private let maxLogEntries = 200
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(socketPath: String = StageDockSocketServer.defaultSocketPath()) {
        self.socketPath = socketPath
    }

    public func start() async throws {
        guard !isRunning else { return }

        let server = try StageDockSocketServer(
            socketPath: socketPath,
            onClientDisconnected: { [weak self] moduleIDs in
                await self?.handleClientDisconnected(moduleIDs: moduleIDs)
            },
            contextualHandler: { [weak self] clientID, request in
                guard let self else {
                    return IPCResponse(id: request.id, error: IPCError(code: -32000, message: "Host unavailable"))
                }
                return await self.handleRequest(request, clientID: clientID)
            }
        )
        try await server.start()
        self.server = server
        self.isRunning = true
        appendLog(direction: "SYS", method: "start", summary: "Listening on \(socketPath)")
    }

    public func stop() async {
        for task in ephemeralExpiryTasks.values {
            task.cancel()
        }
        ephemeralExpiryTasks.removeAll()
        await server?.stop()
        server = nil
        isRunning = false
        appendLog(direction: "SYS", method: "stop", summary: "Stopped IPC server")
    }

    public var allSpotlightItems: [SpotlightItem] {
        spotlightItemsByModule.values.flatMap { $0 }
    }

    public func clearLogs() {
        ipcLogs.removeAll()
    }

    public func sendCompanionAnchor(_ payload: AnchorHandshakePayload) {
        appendLog(
            direction: "OUT",
            method: "openCompanion",
            summary: "module=\(payload.moduleId) edge=\(payload.edge) rect=\(Int(payload.anchorRect.x)),\(Int(payload.anchorRect.y))"
        )
        guard let data = try? encoder.encode(payload),
              let params = try? decoder.decode(JSONValue.self, from: data)
        else { return }

        let notification = IPCNotification(method: .openCompanion, params: params)
        let activeServer = server
        Task { [weak self] in
            let delivered = await activeServer?.sendNotification(notification, toModule: payload.moduleId) ?? false
            if !delivered {
                self?.appendLog(direction: "SYS", method: "openCompanion", summary: "module=\(payload.moduleId) nie jest połączony")
            }
        }
    }

    public func triggerActionButton(moduleId: String, actionId: String) {
        appendLog(direction: "OUT", method: "actionInvoked", summary: "module=\(moduleId) action=\(actionId)")
        onActionCallback?(moduleId, actionId)

        let notification = IPCNotification(
            method: .actionInvoked,
            params: .object([
                "moduleId": .string(moduleId),
                "actionId": .string(actionId)
            ])
        )
        let activeServer = server
        Task { [weak self] in
            let delivered = await activeServer?.sendNotification(notification, toModule: moduleId) ?? false
            if !delivered {
                self?.appendLog(direction: "SYS", method: "actionInvoked", summary: "module=\(moduleId) not connected (local callback only)")
            }
        }
    }

    private func handleClientDisconnected(moduleIDs: Set<String>) {
        guard !moduleIDs.isEmpty else { return }
        for moduleId in moduleIDs {
            registeredModuleIDs.remove(moduleId)
            moduleTiles.removeValue(forKey: moduleId)
            ephemeralTiles.removeValue(forKey: moduleId)
            ephemeralExpiryTasks.removeValue(forKey: moduleId)?.cancel()
            modulePopovers.removeValue(forKey: moduleId)
            spotlightItemsByModule.removeValue(forKey: moduleId)
        }
        let sorted = moduleIDs.sorted().joined(separator: ", ")
        appendLog(direction: "SYS", method: "disconnect", summary: "Cleaned disconnected modules: \(sorted)")
    }

    // MARK: - RPC Dispatch

    private func handleRequest(_ request: IPCRequest, clientID: UUID) async -> IPCResponse {
        appendLog(direction: "IN", method: request.method.rawValue, summary: "id=\(request.id)")

        switch request.method {
        case .ping:
            let response = IPCResponse(
                id: request.id,
                result: .object([
                    "pong": .bool(true),
                    "schemaVersion": .int(StageDockInfo.schemaVersion)
                ])
            )
            appendLog(direction: "OUT", method: "ping", summary: "pong=true")
            return response

        case .registerModule:
            guard case let .object(obj) = request.params,
                  case let .string(moduleId) = obj["moduleId"]
            else {
                return invalidParams(id: request.id, message: "Expected { moduleId }")
            }
            registeredModuleIDs.insert(moduleId)
            await server?.bindModule(moduleId, toClient: clientID)
            appendLog(direction: "OUT", method: "registerModule", summary: "registered \(moduleId)")
            return IPCResponse(id: request.id, result: .object(["registered": .bool(true), "moduleId": .string(moduleId)]))

        case .updateTile:
            guard let state: ModuleTileState = decodeParams(request.params) else {
                return invalidParams(id: request.id, message: "Invalid ModuleTileState params")
            }
            moduleTiles[state.moduleId] = state
            registeredModuleIDs.insert(state.moduleId)
            await server?.bindModule(state.moduleId, toClient: clientID)
            appendLog(direction: "OUT", method: "updateTile", summary: "tile=\(state.moduleId) state=\(state.activityState.rawValue)")
            return IPCResponse(id: request.id, result: .object(["updated": .bool(true)]))

        case .presentPopover:
            guard case let .object(obj) = request.params,
                  case let .string(moduleId) = obj["moduleId"],
                  let popoverValue = obj["popover"],
                  let model: DeclarativePopoverModel = decodeParams(popoverValue)
            else {
                return invalidParams(id: request.id, message: "Expected { moduleId, popover }")
            }
            modulePopovers[moduleId] = model
            await server?.bindModule(moduleId, toClient: clientID)
            onPresentPopover?(moduleId, model)
            appendLog(direction: "OUT", method: "presentPopover", summary: "module=\(moduleId) title=\(model.title)")
            return IPCResponse(id: request.id, result: .object(["presented": .bool(true)]))

        case .openCompanion:
            guard case let .object(obj) = request.params,
                  case let .string(moduleId) = obj["moduleId"]
            else {
                return invalidParams(id: request.id, message: "Expected { moduleId }")
            }
            await server?.bindModule(moduleId, toClient: clientID)
            onOpenCompanion?(moduleId)
            appendLog(direction: "OUT", method: "openCompanion", summary: "module=\(moduleId)")
            return IPCResponse(id: request.id, result: .object(["opened": .bool(true)]))

        case .ephemeralTile:
            guard case let .object(obj) = request.params,
                  let tileValue = obj["tile"],
                  let tile: ModuleTileState = decodeParams(tileValue)
            else {
                return invalidParams(id: request.id, message: "Expected { tile, ttlSeconds? }")
            }
            let ttlSeconds: Double
            if case let .double(d) = obj["ttlSeconds"] {
                ttlSeconds = max(0.05, d)
            } else if case let .int(i) = obj["ttlSeconds"] {
                ttlSeconds = max(0.05, Double(i))
            } else {
                ttlSeconds = 10.0
            }

            let expiresAt = Date().addingTimeInterval(ttlSeconds)
            ephemeralTiles[tile.moduleId] = EphemeralTileEntry(tile: tile, expiresAt: expiresAt)
            await server?.bindModule(tile.moduleId, toClient: clientID)
            ephemeralExpiryTasks[tile.moduleId]?.cancel()
            ephemeralExpiryTasks[tile.moduleId] = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(ttlSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.ephemeralTiles.removeValue(forKey: tile.moduleId)
                self?.ephemeralExpiryTasks.removeValue(forKey: tile.moduleId)
                self?.appendLog(direction: "SYS", method: "ephemeralTile", summary: "expired \(tile.moduleId)")
            }
            appendLog(direction: "OUT", method: "ephemeralTile", summary: "id=\(tile.moduleId) ttl=\(ttlSeconds)s")
            return IPCResponse(id: request.id, result: .object(["scheduled": .bool(true)]))

        case .registerSpotlightItems:
            guard case let .object(obj) = request.params,
                  case let .string(moduleId) = obj["moduleId"],
                  let itemsValue = obj["items"],
                  let items: [SpotlightItem] = decodeParams(itemsValue)
            else {
                return invalidParams(id: request.id, message: "Expected { moduleId, items }")
            }
            spotlightItemsByModule[moduleId] = items
            await server?.bindModule(moduleId, toClient: clientID)
            appendLog(direction: "OUT", method: "registerSpotlightItems", summary: "module=\(moduleId) count=\(items.count)")
            return IPCResponse(id: request.id, result: .object(["count": .int(items.count)]))

        case .actionInvoked:
            return invalidParams(id: request.id, message: "actionInvoked is a host-to-module notification")
        }
    }

    private func decodeParams<T: Decodable>(_ value: JSONValue?) -> T? {
        guard let value, let data = try? encoder.encode(value) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private func invalidParams(id: String, message: String) -> IPCResponse {
        appendLog(direction: "ERR", method: "invalidParams", summary: message)
        return IPCResponse(id: id, error: IPCError(code: -32602, message: message))
    }

    private func appendLog(direction: String, method: String, summary: String) {
        ipcLogs.append(IPCLogEntry(direction: direction, method: method, summary: summary))
        if ipcLogs.count > maxLogEntries {
            ipcLogs.removeFirst(ipcLogs.count - maxLogEntries)
        }
    }
}
