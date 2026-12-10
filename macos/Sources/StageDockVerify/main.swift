import Foundation
import LocalIPCKit
import StageDockCore
import StageDockModules

@main
struct StageDockVerify {
    @MainActor
    static func main() async throws {
        let config = StageDockConfig.default()
        let json = try config.exportJSON()
        let roundTripped = try StageDockConfig.importJSON(json)
        precondition(roundTripped == config, "StageDockConfig round-trip failed")

        let shrunk = LayoutEngine.effectiveIconSize(
            requestedSize: 48,
            itemCount: 10,
            spacing: 6,
            padding: 10,
            availableLength: 374,
            overflowBehavior: .autoShrink
        )
        precondition(shrunk == 30, "LayoutEngine autoShrink mismatch: \(shrunk)")
        precondition(!LayoutEngine.hasEdgeIndicators(for: .windowsBackground), "hasEdgeIndicators mismatch")
        precondition(LayoutEngine.hasEdgeIndicators(for: .dots), "hasEdgeIndicators mismatch")

        // WorkspaceEngine 60/40 verification
        let frames = WorkspaceEngine.computeFrames(
            for: ["a", "b"],
            in: CGRect(x: 0, y: 0, width: 1200, height: 800),
            mode: .autoGrid6040
        )
        precondition(frames["a"]!.width > frames["b"]!.width, "WorkspaceEngine 60/40 check failed")

        // ModuleHostService live IPC check
        let sockPath = "/tmp/sd-verify-\(UUID().uuidString.prefix(8)).sock"
        defer { try? FileManager.default.removeItem(atPath: sockPath) }

        let host = ModuleHostService(socketPath: sockPath)
        try await host.start()
        let client = try StageDockSocketClient(socketPath: sockPath)
        try await client.connect()
        let pingResp = try await client.send(IPCRequest(id: "v1", method: .ping))
        precondition(pingResp.error == nil, "ModuleHostService ping failed")
        await client.disconnect()
        await host.stop()

        print("[OK] StageDockVerify passed (schemaVersion=\(StageDockInfo.schemaVersion), blocks=\(config.blocks.count), workspaceLayouts=ok, moduleIPC=ok)")
    }
}
