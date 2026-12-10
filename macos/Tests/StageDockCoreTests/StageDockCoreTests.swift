import LocalIPCKit
import StageDockModules
import XCTest
@testable import StageDockCore

final class StageDockCoreTests: XCTestCase {
    func testSchemaVersionIsPositive() {
        XCTAssertEqual(StageDockInfo.schemaVersion, 1)
    }

    func testConfigJSONRoundTripAndMigration() throws {
        let original = StageDockConfig.default()
        let data = try original.exportJSON()
        let decoded = try StageDockConfig.importJSON(data)
        XCTAssertEqual(decoded, original)

        var legacy = original
        legacy.schemaVersion = 0
        let legacyData = try legacy.exportJSON()
        let migrated = try StageDockConfig.importJSON(legacyData)
        XCTAssertEqual(migrated.schemaVersion, StageDockConfig.currentSchemaVersion)
    }

    func testConfigStoreRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("stagedock-core-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ConfigStore(baseDirectory: tempDir)
        var config = StageDockConfig.default()
        config.appearance.monochromeMode = true
        try store.save(config)

        let loaded = store.loadOrDefault()
        XCTAssertEqual(loaded, config)
    }

    func testLayoutEngineAutoShrink() {
        let fits = LayoutEngine.effectiveIconSize(
            requestedSize: 48,
            itemCount: 5,
            spacing: 6,
            padding: 10,
            availableLength: 800,
            overflowBehavior: .autoShrink
        )
        XCTAssertEqual(fits, 48)

        let shrunk = LayoutEngine.effectiveIconSize(
            requestedSize: 48,
            itemCount: 10,
            spacing: 6,
            padding: 10,
            availableLength: 374,
            overflowBehavior: .autoShrink
        )
        XCTAssertEqual(shrunk, 30)

        let clamped = LayoutEngine.effectiveIconSize(
            requestedSize: 48,
            itemCount: 30,
            spacing: 6,
            padding: 10,
            availableLength: 300,
            overflowBehavior: .autoShrink
        )
        XCTAssertEqual(clamped, LayoutEngine.minimumAutoShrinkIconSize)

        let scroll = LayoutEngine.effectiveIconSize(
            requestedSize: 48,
            itemCount: 30,
            spacing: 6,
            padding: 10,
            availableLength: 300,
            overflowBehavior: .scroll
        )
        XCTAssertEqual(scroll, 48)
    }

    func testLayoutEngineMagnificationCurve() {
        let peak = LayoutEngine.magnificationScale(distanceFromCursor: 0, maxRadius: 100, intensity: 0.5, enabled: true)
        let mid = LayoutEngine.magnificationScale(distanceFromCursor: 50, maxRadius: 100, intensity: 0.5, enabled: true)
        let edge = LayoutEngine.magnificationScale(distanceFromCursor: 100, maxRadius: 100, intensity: 0.5, enabled: true)
        let disabled = LayoutEngine.magnificationScale(distanceFromCursor: 0, maxRadius: 100, intensity: 0.5, enabled: false)

        XCTAssertEqual(peak, 1.5, accuracy: 0.0001)
        XCTAssertEqual(mid, 1.375, accuracy: 0.0001)
        XCTAssertEqual(edge, 1.0, accuracy: 0.0001)
        XCTAssertEqual(disabled, 1.0, accuracy: 0.0001)
    }

    func testLayoutEngineHasEdgeIndicatorsAndContrast() {
        XCTAssertTrue(LayoutEngine.hasEdgeIndicators(for: .dots))
        XCTAssertTrue(LayoutEngine.hasEdgeIndicators(for: .pills))
        XCTAssertTrue(LayoutEngine.hasEdgeIndicators(for: .underline))
        XCTAssertFalse(LayoutEngine.hasEdgeIndicators(for: .windowsBackground))
        XCTAssertFalse(LayoutEngine.hasEdgeIndicators(for: .none))

        XCTAssertTrue(LayoutEngine.isLightBackground(hex: "#F5F7FA"))
        XCTAssertFalse(LayoutEngine.isLightBackground(hex: "#16181D"))
    }

    func testWorkspaceEngineGridLayouts() {
        let screen = CGRect(x: 0, y: 0, width: 1200, height: 800)

        let f5050 = WorkspaceEngine.computeFrames(for: ["a", "b"], in: screen, mode: .autoGrid5050, gap: 10)
        XCTAssertEqual(f5050.count, 2)
        XCTAssertEqual(f5050["a"]!.width, f5050["b"]!.width, accuracy: 2)

        let f6040 = WorkspaceEngine.computeFrames(for: ["a", "b"], in: screen, mode: .autoGrid6040, gap: 10)
        XCTAssertEqual(f6040.count, 2)
        XCTAssertGreaterThan(f6040["a"]!.width, f6040["b"]!.width)

        let f3Cols = WorkspaceEngine.computeFrames(for: ["a", "b", "c"], in: screen, mode: .autoGrid3Cols, gap: 10)
        XCTAssertEqual(f3Cols.count, 3)
        XCTAssertLessThan(f3Cols["a"]!.maxX, f3Cols["b"]!.minX)
        XCTAssertLessThan(f3Cols["b"]!.maxX, f3Cols["c"]!.minX)
    }

    @MainActor
    func testModuleHostLiveIPCRoundTripAndEphemeralTTL() async throws {
        let shortID = String(UUID().uuidString.prefix(8))
        let sockPath = "/tmp/sd-test-\(shortID).sock"
        defer { try? FileManager.default.removeItem(atPath: sockPath) }

        let host = ModuleHostService(socketPath: sockPath)
        try await host.start()

        let client = try StageDockSocketClient(socketPath: sockPath)
        try await client.connect()

        let regResp = try await client.send(IPCRequest(
            id: "1",
            method: .registerModule,
            params: .object(["moduleId": .string("docker-mini")])
        ))
        XCTAssertNil(regResp.error)
        XCTAssertTrue(host.registeredModuleIDs.contains("docker-mini"))

        let tileData = try JSONEncoder().encode(
            ModuleTileState(moduleId: "docker-mini", iconName: "cube", badgeText: "3", activityState: .active)
        )
        let tileParam = try JSONDecoder().decode(JSONValue.self, from: tileData)
        let tileResp = try await client.send(IPCRequest(id: "2", method: .updateTile, params: tileParam))
        XCTAssertNil(tileResp.error)
        XCTAssertEqual(host.moduleTiles["docker-mini"]?.badgeText, "3")

        let ephTileData = try JSONEncoder().encode(
            ModuleTileState(moduleId: "ephemeral-build", iconName: "hammer", badgeText: "1", activityState: .attention)
        )
        let ephTileParam = try JSONDecoder().decode(JSONValue.self, from: ephTileData)
        let ephResp = try await client.send(IPCRequest(
            id: "3",
            method: .ephemeralTile,
            params: .object(["tile": ephTileParam, "ttlSeconds": .double(0.15)])
        ))
        XCTAssertNil(ephResp.error)
        XCTAssertNotNil(host.ephemeralTiles["ephemeral-build"])

        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertNil(host.ephemeralTiles["ephemeral-build"])

        await client.disconnect()
        await host.stop()
    }

    func testModuleRegistryManifestParsingAndSHA256() throws {
        let payload = Data("stagedock-binary-bytes".utf8)
        let digest = ModuleRegistryService.sha256Hex(for: payload)
        XCTAssertTrue(ModuleRegistryService.verifySHA256(data: payload, expectedHex: digest))
        XCTAssertFalse(ModuleRegistryService.verifySHA256(data: payload, expectedHex: "deadbeef"))

        let json = """
        {
          "modules": [
            {
              "id": "docker-bar",
              "name": "Docker Bar",
              "version": "1.0.0",
              "kind": "lightweight",
              "executable": "docker-bar",
              "sha256": "\(digest)",
              "homebrewDependencies": [
                { "formula": "docker", "binaryName": "docker" }
              ]
            }
          ]
        }
        """
        let manifests = try ModuleRegistryService.parseRegistry(Data(json.utf8))
        XCTAssertEqual(manifests.count, 1)
        XCTAssertEqual(manifests[0].id, "docker-bar")
        XCTAssertEqual(manifests[0].homebrewDependencies.first?.formula, "docker")
    }
}
