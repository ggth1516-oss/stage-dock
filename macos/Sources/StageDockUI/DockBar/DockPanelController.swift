import AppKit
import Combine
import MacSystemKit
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI

private final class DockPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Manages one borderless, non-activating `NSPanel` per connected `NSScreen`.
@MainActor
public final class DockPanelController {
    private let configStore: ConfigStore
    private let windowTracker: WindowTracker
    private let shelfService: ShelfClipboardService
    private let moduleHost: ModuleHostService
    private let actions: DockBarActions

    public private(set) var config: StageDockConfig
    public private(set) var isDockHidden = false

    private var panelsByDisplayUUID: [String: DockPanel] = [:]
    private var hostingByDisplayUUID: [String: NSHostingView<DockBarView>] = [:]
    private var unmagnifiedFramesByDisplayUUID: [String: NSRect] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var screenObserver: NSObjectProtocol?
    private var pointerTimer: Timer?
    private var revealedDisplayUUIDs: Set<String> = []

    public init(
        configStore: ConfigStore,
        windowTracker: WindowTracker,
        shelfService: ShelfClipboardService,
        moduleHost: ModuleHostService,
        actions: DockBarActions
    ) {
        self.configStore = configStore
        self.windowTracker = windowTracker
        self.shelfService = shelfService
        self.moduleHost = moduleHost
        self.actions = actions
        self.config = configStore.loadOrDefault()
    }

    public func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncScreens()
            }
        }

        windowTracker.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        shelfService.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        moduleHost.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        syncScreens()
    }

    public func stop() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        cancellables.removeAll()
        pointerTimer?.invalidate()
        pointerTimer = nil

        for panel in panelsByDisplayUUID.values {
            panel.orderOut(nil)
        }
        panelsByDisplayUUID.removeAll()
        hostingByDisplayUUID.removeAll()
    }

    public func updateConfig(_ newConfig: StageDockConfig) {
        self.config = newConfig
        try? configStore.save(newConfig)
        syncScreens()
    }

    public func setDockHidden(_ hidden: Bool) {
        isDockHidden = hidden
        syncScreens()
    }

    /// Returns the stable unmagnified dock frame and edge for anchoring popovers without jump.
    public func primaryAnchor() -> (frame: NSRect, edge: DisplayEdge) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        if let screen {
            let uuid = displayUUID(for: screen)
            let edge = config.displayConfig(for: uuid).edge
            if let stableFrame = unmagnifiedFramesByDisplayUUID[uuid] {
                return (stableFrame, edge)
            }
        }
        return (NSRect(x: 500, y: 20, width: 400, height: 72), config.defaultDisplayConfig.edge)
    }

    public func reservedAreas() -> [ReservedDockArea] {
        guard !isDockHidden else { return [] }
        var areas: [ReservedDockArea] = []

        for screen in NSScreen.screens {
            let uuid = displayUUID(for: screen)
            let dConfig = config.displayConfig(for: uuid)
            let isFullScreen = windowTracker.fullScreenDisplayUUIDs.contains(uuid)
            guard dConfig.windowGuard, !dConfig.intellihide, !isFullScreen else { continue }
            guard let panel = panelsByDisplayUUID[uuid], panel.alphaValue > 0.1 else { continue }

            let bandThickness = CGFloat(config.appearance.iconSize + config.appearance.padding * 2 + config.appearance.edgeMargin * 2)
            let frame = screen.frame
            let rect: CGRect
            switch dConfig.edge {
            case .bottom:
                rect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: bandThickness)
            case .top:
                let notchInset = screen.safeAreaInsets.top
                rect = CGRect(x: frame.minX, y: frame.maxY - bandThickness - notchInset, width: frame.width, height: bandThickness + notchInset)
            case .left:
                rect = CGRect(x: frame.minX, y: frame.minY, width: bandThickness, height: frame.height)
            case .right:
                rect = CGRect(x: frame.maxX - bandThickness, y: frame.minY, width: bandThickness, height: frame.height)
            }
            areas.append(ReservedDockArea(rect: rect, edge: dConfig.edge, displayUUID: uuid))
        }
        return areas
    }

    public func syncScreens() {
        let screens = NSScreen.screens
        let activeUUIDs = Set(screens.map { displayUUID(for: $0) })

        for uuid in panelsByDisplayUUID.keys where !activeUUIDs.contains(uuid) {
            panelsByDisplayUUID.removeValue(forKey: uuid)?.orderOut(nil)
            hostingByDisplayUUID.removeValue(forKey: uuid)
            unmagnifiedFramesByDisplayUUID.removeValue(forKey: uuid)
        }

        for screen in screens {
            let uuid = displayUUID(for: screen)
            let dConfig = config.displayConfig(for: uuid)
            let appsForScreen = filteredApps(for: uuid, filterPerMonitor: dConfig.filterWindowsPerMonitor)
            let availableLength = Double((dConfig.edge.isVertical ? screen.visibleFrame.height : screen.frame.width) - CGFloat(config.appearance.edgeMargin * 2))

            let view = DockBarView(
                config: config,
                displayConfig: dConfig,
                runningApps: appsForScreen,
                shelfCount: shelfService.shelfItems.count,
                moduleTiles: moduleHost.moduleTiles,
                ephemeralTiles: Array(moduleHost.ephemeralTiles.values),
                availableLength: availableLength,
                actions: actions
            )

            let panel: DockPanel
            if let existing = panelsByDisplayUUID[uuid] {
                panel = existing
                hostingByDisplayUUID[uuid]?.rootView = view
            } else {
                panel = DockPanel()
                let hosting = NSHostingView(rootView: view)
                panel.contentView = hosting
                panelsByDisplayUUID[uuid] = panel
                hostingByDisplayUUID[uuid] = hosting
            }

            let fitting = hostingByDisplayUUID[uuid]?.fittingSize ?? NSSize(width: 480, height: 84)
            let panelFrame = computePanelFrame(for: screen, edge: dConfig.edge, contentSize: fitting)
            panel.setFrame(panelFrame, display: true)

            // Record stable unmagnified band rect for popover anchoring
            unmagnifiedFramesByDisplayUUID[uuid] = computeStableAnchorBand(for: panelFrame, edge: dConfig.edge)

            let shouldAutoHide = dConfig.intellihide || windowTracker.fullScreenDisplayUUIDs.contains(uuid)
            let isRevealed = !shouldAutoHide || revealedDisplayUUIDs.contains(uuid)
            let shouldShow = !isDockHidden && isRevealed

            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            panel.ignoresMouseEvents = !shouldShow
            panel.alphaValue = shouldShow ? 1.0 : 0.0
        }
        updatePointerTimer()
    }

    private func updatePointerTimer() {
        let needsIntellihide = !isDockHidden && NSScreen.screens.contains { screen in
            let uuid = displayUUID(for: screen)
            return config.displayConfig(for: uuid).intellihide || windowTracker.fullScreenDisplayUUIDs.contains(uuid)
        }
        if needsIntellihide && pointerTimer == nil {
            pointerTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.checkIntellihidePointer()
                }
            }
        } else if !needsIntellihide && pointerTimer != nil {
            pointerTimer?.invalidate()
            pointerTimer = nil
        }
    }

    private func computeStableAnchorBand(for panelFrame: NSRect, edge: DisplayEdge) -> NSRect {
        // Subtract the 18pt magnification headroom on the inner edge
        switch edge {
        case .bottom:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY, width: panelFrame.width, height: max(40, panelFrame.height - 18))
        case .top:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY + 18, width: panelFrame.width, height: max(40, panelFrame.height - 18))
        case .left:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY, width: max(40, panelFrame.width - 18), height: panelFrame.height)
        case .right:
            return NSRect(x: panelFrame.minX + 18, y: panelFrame.minY, width: max(40, panelFrame.width - 18), height: panelFrame.height)
        }
    }

    private func computePanelFrame(for screen: NSScreen, edge: DisplayEdge, contentSize: NSSize) -> NSRect {
        let frame = screen.frame
        let margin = CGFloat(config.appearance.edgeMargin)
        let notchClearance = screen.safeAreaInsets.top

        let width = min(contentSize.width, frame.width - margin * 2)
        let height = min(contentSize.height, frame.height - margin * 2)

        switch edge {
        case .bottom:
            return NSRect(x: frame.midX - width / 2, y: frame.minY + margin, width: width, height: height)
        case .top:
            return NSRect(x: frame.midX - width / 2, y: frame.maxY - height - margin - notchClearance, width: width, height: height)
        case .left:
            return NSRect(x: frame.minX + margin, y: frame.midY - height / 2, width: width, height: height)
        case .right:
            return NSRect(x: frame.maxX - width - margin, y: frame.midY - height / 2, width: width, height: height)
        }
    }

    private func checkIntellihidePointer() {
        let needsIntellihide = NSScreen.screens.contains { screen in
            let uuid = displayUUID(for: screen)
            return config.displayConfig(for: uuid).intellihide || windowTracker.fullScreenDisplayUUIDs.contains(uuid)
        }
        guard needsIntellihide else {
            if !revealedDisplayUUIDs.isEmpty {
                revealedDisplayUUIDs.removeAll()
                syncScreens()
            }
            return
        }

        let mouseLocation = NSEvent.mouseLocation
        var changed = false

        for screen in NSScreen.screens {
            let uuid = displayUUID(for: screen)
            let dConfig = config.displayConfig(for: uuid)
            let shouldAutoHide = dConfig.intellihide || windowTracker.fullScreenDisplayUUIDs.contains(uuid)
            guard shouldAutoHide, let panel = panelsByDisplayUUID[uuid] else {
                if revealedDisplayUUIDs.remove(uuid) != nil { changed = true }
                continue
            }

            let strip = edgeTriggerStrip(for: screen, edge: dConfig.edge)
            let isCurrentlyRevealed = revealedDisplayUUIDs.contains(uuid)

            if !isCurrentlyRevealed && strip.contains(mouseLocation) {
                revealedDisplayUUIDs.insert(uuid)
                changed = true
            } else if isCurrentlyRevealed && !panel.frame.insetBy(dx: -24, dy: -24).union(strip).contains(mouseLocation) {
                revealedDisplayUUIDs.remove(uuid)
                changed = true
            }
        }

        if changed {
            syncScreens()
        }
    }

    private func edgeTriggerStrip(for screen: NSScreen, edge: DisplayEdge) -> NSRect {
        let f = screen.frame
        let depth: CGFloat = 3
        switch edge {
        case .bottom: return NSRect(x: f.minX, y: f.minY, width: f.width, height: depth)
        case .top: return NSRect(x: f.minX, y: f.maxY - depth, width: f.width, height: depth)
        case .left: return NSRect(x: f.minX, y: f.minY, width: depth, height: f.height)
        case .right: return NSRect(x: f.maxX - depth, y: f.minY, width: depth, height: f.height)
        }
    }

    private func filteredApps(for displayUUID: String, filterPerMonitor: Bool) -> [TrackedApp] {
        guard filterPerMonitor else { return windowTracker.runningApps }
        return windowTracker.runningApps.filter { app in
            app.windows.contains { $0.displayUUID == displayUUID }
        }
    }

    private func displayUUID(for screen: NSScreen) -> String {
        let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        return DisplayGeometry.persistentDisplayUUID(for: screenID)
    }
}
