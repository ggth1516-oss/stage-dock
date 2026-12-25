import LocalIPCKit
import StageDockModules
import StageDockSystem
import StageDockUI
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

        var selectedConfig = original
        selectedConfig.showOnAllDisplays = false
        selectedConfig.enabledDisplayUUIDs = ["disp-1"]
        XCTAssertTrue(selectedConfig.isDisplayEnabled("disp-1"))
        XCTAssertFalse(selectedConfig.isDisplayEnabled("disp-2"))

        let minimalJSON = Data("{}".utf8)
        let decodedMinimal = try StageDockConfig.importJSON(minimalJSON)
        XCTAssertTrue(decodedMinimal.showOnAllDisplays)
        XCTAssertTrue(decodedMinimal.shelfClipboardConfig.clipboardMonitorEnabled)
        XCTAssertTrue(decodedMinimal.shelfClipboardConfig.captureScreenshotsToClipboard)
        XCTAssertEqual(decodedMinimal.defaultDisplayConfig.autoHideRevealDelayMs, 80)
        XCTAssertTrue(decodedMinimal.appearance.showWindowPreviewOnHover)
        XCTAssertEqual(decodedMinimal.appearance.windowPreviewDelayMs, 220)
        XCTAssertTrue(decodedMinimal.appearance.showHoverLabels)
        XCTAssertEqual(decodedMinimal.appearance.blurRadius, 20)
        XCTAssertEqual(DockAppearanceConfig(blurRadius: 99).blurRadius, 40)
        XCTAssertEqual(DockAppearanceConfig(blurRadius: -5).blurRadius, 0)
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

        let normalizedSaved = WorkspaceEngine.computeFrames(
            for: ["a", "b"],
            in: CGRect(x: 100, y: 50, width: 1000, height: 800),
            mode: .savedFrames,
            savedFrames: ["a": CGRect(x: 0.0, y: 0.0, width: 0.5, height: 1.0)]
        )
        XCTAssertEqual(normalizedSaved["a"]!.minX, 100, accuracy: 0.5)
        XCTAssertEqual(normalizedSaved["a"]!.width, 500, accuracy: 0.5)
        XCTAssertNotNil(normalizedSaved["b"])
    }

    func testCustomIconSpecRoundTrip() throws {
        var config = StageDockConfig.default()
        config.customAppIcons["com.apple.Safari"] = CustomIconSpec(
            kind: .image,
            glyphName: "globe",
            colorHex: "#3B82F6",
            imageFileName: "test.png",
            tintEnabled: true,
            padding: 0.08
        )
        let data = try config.exportJSON()
        let decoded = try StageDockConfig.importJSON(data)
        XCTAssertEqual(decoded.customAppIcons["com.apple.Safari"]?.imageFileName, "test.png")
        XCTAssertEqual(decoded.customAppIcons["com.apple.Safari"]?.tintEnabled, true)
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

    @MainActor
    func testModuleHostBidirectionalActionAndDisconnectCleanup() async throws {
        let shortID = String(UUID().uuidString.prefix(8))
        let sockPath = "/tmp/sd-bidir-\(shortID).sock"
        defer { try? FileManager.default.removeItem(atPath: sockPath) }

        let host = ModuleHostService(socketPath: sockPath)
        try await host.start()

        let client = try StageDockSocketClient(socketPath: sockPath)
        try await client.connect()

        let tileData = try JSONEncoder().encode(
            ModuleTileState(moduleId: "git-helper", iconName: "cube", badgeText: "2", activityState: .active)
        )
        let tileParam = try JSONDecoder().decode(JSONValue.self, from: tileData)
        let tileResp = try await client.send(IPCRequest(id: "t1", method: .updateTile, params: tileParam))
        XCTAssertNil(tileResp.error)
        XCTAssertNotNil(host.moduleTiles["git-helper"])

        host.triggerActionButton(moduleId: "git-helper", actionId: "sync-now")
        try await Task.sleep(nanoseconds: 120_000_000)

        let note = try await client.readNotification()
        XCTAssertEqual(note?.method, .actionInvoked)
        XCTAssertEqual(
            note?.params,
            .object(["moduleId": .string("git-helper"), "actionId": .string("sync-now")])
        )

        await client.disconnect()
        try await Task.sleep(nanoseconds: 180_000_000)
        XCTAssertNil(host.moduleTiles["git-helper"])
        XCTAssertFalse(host.registeredModuleIDs.contains("git-helper"))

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

    func testLocalizationParityAndResolution() {
        for key in L10nKey.allCases {
            let pl = StageDockL10n.polish[key]
            let en = StageDockL10n.english[key]
            XCTAssertNotNil(pl, "Missing Polish translation for \(key.rawValue)")
            XCTAssertNotNil(en, "Missing English translation for \(key.rawValue)")
            XCTAssertFalse((pl ?? "").isEmpty, "Empty Polish translation for \(key.rawValue)")
            XCTAssertFalse((en ?? "").isEmpty, "Empty English translation for \(key.rawValue)")
            XCTAssertFalse(StageDockL10n.string(key, language: .pl).isEmpty)
            XCTAssertFalse(StageDockL10n.string(key, language: .en).isEmpty)
        }

        XCTAssertEqual(AppLanguage.pl.resolved(preferredLanguages: ["en-US"]), .pl)
        XCTAssertEqual(AppLanguage.en.resolved(preferredLanguages: ["pl-PL"]), .en)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["pl-PL", "en-US"]), .pl)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["de-DE", "en-US"]), .en)
    }

    func testDisplayConfigAutoHideMigration() throws {
        let legacyTrueJSON = Data(#"{"edge":"bottom","intellihide":true,"windowGuard":false}"#.utf8)
        let decodedTrue = try JSONDecoder().decode(DisplayDockConfig.self, from: legacyTrueJSON)
        XCTAssertEqual(decodedTrue.autoHideMode, .smartIntellihide)
        XCTAssertTrue(decodedTrue.intellihide)
        XCTAssertFalse(decodedTrue.windowGuard)

        let legacyFalseJSON = Data(#"{"edge":"top","intellihide":false}"#.utf8)
        let decodedFalse = try JSONDecoder().decode(DisplayDockConfig.self, from: legacyFalseJSON)
        XCTAssertEqual(decodedFalse.autoHideMode, .alwaysVisible)
        XCTAssertFalse(decodedFalse.intellihide)

        let modernJSON = Data(#"{"edge":"left","autoHideMode":"alwaysAutoHide"}"#.utf8)
        let decodedModern = try JSONDecoder().decode(DisplayDockConfig.self, from: modernJSON)
        XCTAssertEqual(decodedModern.autoHideMode, .alwaysAutoHide)
        XCTAssertTrue(decodedModern.intellihide)
    }

    func testNewConfigFieldsRoundTrip() throws {
        var config = StageDockConfig.default()
        config.language = .en
        config.launchpadMode = .systemApps
        config.spotlightMode = .systemSpotlight
        config.showAppBadges = false
        config.protectQuitShortcut = false
        config.shelfClipboardConfig.persistClipboardHistory = false
        config.shelfClipboardConfig.shakeToSummonShelf = true
        config.defaultDisplayConfig.autoHideMode = .alwaysAutoHide

        let data = try config.exportJSON()
        let decoded = try StageDockConfig.importJSON(data)
        XCTAssertEqual(decoded.language, .en)
        XCTAssertEqual(decoded.launchpadMode, .systemApps)
        XCTAssertEqual(decoded.spotlightMode, .systemSpotlight)
        XCTAssertFalse(decoded.showAppBadges)
        XCTAssertFalse(decoded.protectQuitShortcut)
        XCTAssertFalse(decoded.shelfClipboardConfig.persistClipboardHistory)
        XCTAssertTrue(decoded.shelfClipboardConfig.shakeToSummonShelf)
        XCTAssertEqual(decoded.defaultDisplayConfig.autoHideMode, .alwaysAutoHide)
    }

    @MainActor
    func testDockLayoutResolverTrueCenterFlexibleSpacerAndFloatingIslands() {
        var config = StageDockConfig.default()
        config.blocks = [
            .zone(DockZone(id: "z-left", name: "Left", pinned: true, islandBackground: true, items: [
                .app(bundleId: "com.apple.Finder")
            ])),
            .spacer(DockSpacer(id: "sp-flex", mode: .flexible)),
            .zone(DockZone(id: "z-right", name: "Right", pinned: false, islandBackground: true, items: [.trash]))
        ]
        config.systemButtonsPlacement = .trueCenter
        config.appearance.materialStyle = .liquidGlass

        let layout = DockLayoutResolver.computeRestingLayout(
            config: config,
            displayConfig: DisplayDockConfig(edge: .bottom, autoHideMode: .alwaysVisible),
            runningApps: [],
            shelfCount: 0,
            trashCount: 3,
            appBadges: [:],
            activeWorkspaceID: nil,
            moduleTiles: [:],
            ephemeralTiles: [],
            availableLength: 1200,
            isSettingsOpen: false,
            isSettingsActive: false
        )

        XCTAssertTrue(layout.usesFloatingIslands)
        XCTAssertGreaterThan(layout.flexibleSpacerLength, 500)
        XCTAssertGreaterThan(layout.shelfMainLength, 900)
    }

    @MainActor
    func testWindowGuardFittedAllFourEdges() {
        let windowFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)

        let bottomFitted = WindowGuardService.fitted(windowFrame, clearOf: [
            ReservedDockArea(rect: CGRect(x: 0, y: 0, width: 1440, height: 80), edge: .bottom, displayUUID: "main")
        ])
        XCTAssertEqual(bottomFitted, CGRect(x: 0, y: 80, width: 1440, height: 820))

        let topFitted = WindowGuardService.fitted(windowFrame, clearOf: [
            ReservedDockArea(rect: CGRect(x: 0, y: 820, width: 1440, height: 80), edge: .top, displayUUID: "main")
        ])
        XCTAssertEqual(topFitted, CGRect(x: 0, y: 0, width: 1440, height: 820))

        let leftFitted = WindowGuardService.fitted(windowFrame, clearOf: [
            ReservedDockArea(rect: CGRect(x: 0, y: 0, width: 76, height: 900), edge: .left, displayUUID: "main")
        ])
        XCTAssertEqual(leftFitted, CGRect(x: 76, y: 0, width: 1364, height: 900))

        let rightFitted = WindowGuardService.fitted(windowFrame, clearOf: [
            ReservedDockArea(rect: CGRect(x: 1364, y: 0, width: 76, height: 900), edge: .right, displayUUID: "main")
        ])
        XCTAssertEqual(rightFitted, CGRect(x: 0, y: 0, width: 1364, height: 900))
    }

    @MainActor
    func testDockLayoutResolverOverflowRespectsPanelBudgetAndDeduplicatesSlots() {
        var config = StageDockConfig.default()
        config.appearance.iconSize = 56
        config.appearance.magnificationEnabled = true
        config.appearance.magnificationIntensity = 0.5
        config.blocks = [
            .zone(DockZone(
                id: "z-dup",
                name: "Apps",
                pinned: true,
                islandBackground: true,
                items: [
                    .app(bundleId: "com.apple.Finder"),
                    .app(bundleId: "com.apple.Finder"),
                    .app(bundleId: "com.apple.Safari"),
                    .app(bundleId: "com.apple.Terminal"),
                    .app(bundleId: "com.apple.Mail"),
                    .app(bundleId: "com.apple.Notes"),
                    .app(bundleId: "com.apple.TextEdit"),
                    .app(bundleId: "com.apple.Preview"),
                    .shelf,
                    .shelf,
                    .trash
                ]
            ))
        ]

        for behavior in OverflowBehavior.allCases {
            config.overflowBehavior = behavior
            let layout = DockLayoutResolver.computeRestingLayout(
                config: config,
                displayConfig: DisplayDockConfig(edge: .bottom, autoHideMode: .alwaysVisible),
                runningApps: [],
                shelfCount: 0,
                trashCount: 0,
                appBadges: [:],
                activeWorkspaceID: nil,
                moduleTiles: [:],
                ephemeralTiles: [],
                availableLength: 420,
                isSettingsOpen: false,
                isSettingsActive: false
            )

            XCTAssertLessThanOrEqual(layout.panelSize.width, 420.5, "Overflow mode \(behavior) exceeded availableLength")
            let allSlotIDs = layout.blocks.flatMap(\.slots).map(\.id) + layout.overflowSlots.map(\.id)
            XCTAssertEqual(allSlotIDs.count, Set(allSlotIDs).count, "Duplicate slot IDs found in \(behavior)")
            XCTAssertGreaterThanOrEqual(layout.shelfThickness, CGFloat(layout.effectiveIconSize) + 10.0)
        }
    }

    @MainActor
    func testShelfClipboardServiceSkipsAndDeletesPersistedHistoryWhenDisabled() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("stagedock-clip-test-\(UUID().uuidString)", isDirectory: true)
        let appDir = tempDir.appendingPathComponent("StageDock", isDirectory: true)
        try FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sample = ClipboardEntry(contentHash: "abc123", kind: .text("secret"), sourceBundleId: nil)
        let storeURL = appDir.appendingPathComponent("clipboard-history.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode([sample])
        try data.write(to: storeURL, options: .atomic)
        XCTAssertTrue(FileManager.default.fileExists(atPath: storeURL.path))

        let disabledService = ShelfClipboardService(baseDirectory: tempDir, persistClipboardHistory: false)
        XCTAssertTrue(disabledService.clipboardHistory.isEmpty)
        disabledService.persistClipboardHistory = false
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storeURL.path))
        disabledService.stopClipboardMonitor()
    }
}
