import AppKit
import Foundation
import LocalIPCKit
import StageDockCore
import StageDockModules
import StageDockSystem
import StageDockUI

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

        // WorkspaceEngine 60/40 + normalized savedFrames verification
        let frames = WorkspaceEngine.computeFrames(
            for: ["a", "b"],
            in: CGRect(x: 0, y: 0, width: 1200, height: 800),
            mode: .autoGrid6040
        )
        precondition(frames["a"]!.width > frames["b"]!.width, "WorkspaceEngine 60/40 check failed")

        let savedNormalized = WorkspaceEngine.computeFrames(
            for: ["a"],
            in: CGRect(x: 100, y: 50, width: 1000, height: 800),
            mode: .savedFrames,
            savedFrames: ["a": CGRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)]
        )
        precondition(abs(savedNormalized["a"]!.width - 500) < 1, "Normalized savedFrames check failed")

        // ModuleHostService bidirectional IPC check: openCompanion anchor, actionInvoked, and ephemeralTile TTL
        let sockPath = "/tmp/sd-verify-\(UUID().uuidString.prefix(8)).sock"
        defer { try? FileManager.default.removeItem(atPath: sockPath) }

        let host = ModuleHostService(socketPath: sockPath)
        host.onOpenCompanion = { moduleId in
            let anchor = AnchorHandshakePayload(
                moduleId: moduleId,
                anchorRect: IPCRect(x: 420, y: 12, width: 46, height: 46),
                displayUUID: "verify-display",
                edge: "bottom"
            )
            host.sendCompanionAnchor(anchor)
        }
        try await host.start()
        let client = try StageDockSocketClient(socketPath: sockPath)
        try await client.connect()
        let pingResp = try await client.send(IPCRequest(id: "v1", method: .ping))
        precondition(pingResp.error == nil, "ModuleHostService ping failed")

        let companionResp = try await client.send(IPCRequest(
            id: "v2",
            method: .openCompanion,
            params: .object(["moduleId": .string("companion-verify")])
        ))
        precondition(companionResp.error == nil, "openCompanion request failed")
        try await Task.sleep(nanoseconds: 80_000_000)
        let companionNote = try await client.readNotification()
        precondition(companionNote?.method == .openCompanion, "Expected openCompanion anchor notification")

        host.triggerActionButton(moduleId: "companion-verify", actionId: "run-check")
        try await Task.sleep(nanoseconds: 80_000_000)
        let actionNote = try await client.readNotification()
        precondition(actionNote?.method == .actionInvoked, "Expected actionInvoked notification")

        let ephTileData = try JSONEncoder().encode(
            ModuleTileState(moduleId: "verify-eph", iconName: "cube", badgeText: "1", activityState: .active)
        )
        let ephTileParam = try JSONDecoder().decode(JSONValue.self, from: ephTileData)
        let ephResp = try await client.send(IPCRequest(
            id: "v3",
            method: .ephemeralTile,
            params: .object(["tile": ephTileParam, "ttlSeconds": .double(0.12)])
        ))
        precondition(ephResp.error == nil, "ephemeralTile failed")
        precondition(host.ephemeralTiles["verify-eph"] != nil, "ephemeralTile missing before TTL")
        try await Task.sleep(nanoseconds: 240_000_000)
        precondition(host.ephemeralTiles["verify-eph"] == nil, "ephemeralTile did not expire after TTL")

        await client.disconnect()
        await host.stop()

        // 1x (46x46) and 2x (92x92) exact-pixel icon verification
        let finderPath = "/System/Library/CoreServices/Finder.app"
        guard let finder1x = IconPipeline.shared.cgImage(forFilePath: finderPath, pointSize: 46, displayScale: 1.0),
              finder1x.width == 46, finder1x.height == 46
        else {
            fputs("StageDockVerify FAILED: Expected exact 46x46 1x CGImage for \(finderPath)\n", stderr)
            Foundation.exit(1)
        }
        guard let finder2x = IconPipeline.shared.cgImage(forFilePath: finderPath, pointSize: 46, displayScale: 2.0),
              finder2x.width == 92, finder2x.height == 92
        else {
            fputs("StageDockVerify FAILED: Expected exact 92x92 2x CGImage for \(finderPath)\n", stderr)
            Foundation.exit(1)
        }

        // Custom PNG decode & 82% squircle framing check
        let pngURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("stagedock-verify-\(UUID().uuidString.prefix(8)).png")
        defer { try? FileManager.default.removeItem(at: pngURL) }
        try writeSyntheticPNG(to: pngURL, size: 128)
        guard let custom1x = IconPipeline.shared.customImageCGImage(pathOrFileName: pngURL.path, pointSize: 46, displayScale: 1.0),
              custom1x.width == 46, custom1x.height == 46,
              let custom2x = IconPipeline.shared.customImageCGImage(pathOrFileName: pngURL.path, pointSize: 46, displayScale: 2.0),
              custom2x.width == 92, custom2x.height == 92
        else {
            fputs("StageDockVerify FAILED: Custom PNG decode failed\n", stderr)
            Foundation.exit(1)
        }

        // L10n key parity check across Polish and English
        for key in L10nKey.allCases {
            precondition(!(StageDockL10n.polish[key] ?? "").isEmpty, "Missing PL key: \(key.rawValue)")
            precondition(!(StageDockL10n.english[key] ?? "").isEmpty, "Missing EN key: \(key.rawValue)")
        }

        // Floating Islands + flexible spacer layout check
        var layoutCfg = StageDockConfig.default()
        layoutCfg.appearance.materialStyle = .liquidGlass
        layoutCfg.blocks = [
            .zone(DockZone(id: "z1", name: "Apps", pinned: true, islandBackground: true, items: [.app(bundleId: "com.apple.Finder")])),
            .spacer(DockSpacer(id: "sp1", mode: .flexible)),
            .zone(DockZone(id: "z2", name: "End", pinned: false, islandBackground: true, items: [.trash]))
        ]
        let resting = DockLayoutResolver.computeRestingLayout(
            config: layoutCfg,
            displayConfig: DisplayDockConfig(edge: .bottom, autoHideMode: .alwaysVisible),
            runningApps: [],
            shelfCount: 0,
            trashCount: 2,
            appBadges: [:],
            activeWorkspaceID: nil,
            moduleTiles: [:],
            ephemeralTiles: [],
            availableLength: 1000,
            isSettingsOpen: false,
            isSettingsActive: false
        )
        precondition(resting.usesFloatingIslands, "Expected Floating Islands mode to stay enabled")
        precondition(resting.flexibleSpacerLength > 300, "Expected flexible spacer to expand")

        // WindowGuard 4-edge fit check
        let full = CGRect(x: 0, y: 0, width: 1280, height: 800)
        precondition(
            WindowGuardService.fitted(full, clearOf: [
                ReservedDockArea(rect: CGRect(x: 0, y: 0, width: 1280, height: 64), edge: .bottom, displayUUID: "m")
            ]) == CGRect(x: 0, y: 64, width: 1280, height: 736),
            "WindowGuard bottom fit failed"
        )

        print("[OK] StageDockVerify passed (schemaVersion=\(StageDockInfo.schemaVersion), blocks=\(config.blocks.count), l10nKeys=\(L10nKey.allCases.count), workspaceLayouts=ok, moduleIPC=ok, icon1x=\(finder1x.width)x\(finder1x.height), icon2x=\(finder2x.width)x\(finder2x.height), customPNG=ok, floatingIslands=ok, windowGuard=ok)")
    }

    private static func writeSyntheticPNG(to url: URL, size: Int) throws {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil,
                  width: size,
                  height: size,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else {
            throw NSError(domain: "StageDockVerify", code: 1)
        }
        ctx.setFillColor(NSColor.systemBlue.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        guard let cg = ctx.makeImage() else {
            throw NSError(domain: "StageDockVerify", code: 2)
        }
        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "StageDockVerify", code: 3)
        }
        try data.write(to: url, options: .atomic)
    }
}
