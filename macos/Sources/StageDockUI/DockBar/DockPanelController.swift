import AppKit
import Combine
import MacSystemKit
import StageDockCore
import StageDockModules
import StageDockSystem
import SwiftUI

/// Manages one borderless, non-activating `NSPanel` per enabled `NSScreen`.
@MainActor
public final class DockPanelController {
    private let configStore: ConfigStore
    private let windowTracker: WindowTracker
    private let shelfService: ShelfClipboardService
    private let moduleHost: ModuleHostService
    private let badgeMonitor: DockBadgeMonitor
    private let trashMonitor: TrashMonitor
    private let actions: DockBarActions

    public var isPopoverOpenProvider: (() -> Bool)?

    public private(set) var config: StageDockConfig
    public private(set) var isDockHidden = false
    public private(set) var isSettingsOpen = false
    public private(set) var isSettingsActive = false
    public private(set) var activeWorkspaceID: String?

    private var panelsByDisplayUUID: [String: DockPanel] = [:]
    private var containersByDisplayUUID: [String: DockTrackingContainerView] = [:]
    private var pointerStatesByDisplayUUID: [String: DockPointerState] = [:]
    private var unmagnifiedFramesByDisplayUUID: [String: NSRect] = [:]
    private var slotScreenRectsByDisplayUUID: [String: [String: NSRect]] = [:]
    private var scrollOffsetsByDisplayUUID: [String: CGFloat] = [:]
    private var cancellables: Set<AnyCancellable> = []
    private var screenObserver: NSObjectProtocol?
    private var pointerTimer: Timer?
    private var saveDebounceTask: Task<Void, Never>?
    private var revealedDisplayUUIDs: Set<String> = []
    private var edgeHoverEnteredAtByDisplayUUID: [String: Date] = [:]

    public init(
        configStore: ConfigStore,
        windowTracker: WindowTracker,
        shelfService: ShelfClipboardService,
        moduleHost: ModuleHostService,
        badgeMonitor: DockBadgeMonitor = DockBadgeMonitor(),
        trashMonitor: TrashMonitor = TrashMonitor(),
        actions: DockBarActions
    ) {
        self.configStore = configStore
        self.windowTracker = windowTracker
        self.shelfService = shelfService
        self.moduleHost = moduleHost
        self.badgeMonitor = badgeMonitor
        self.trashMonitor = trashMonitor
        self.actions = actions
        let loaded = configStore.loadOrDefault()
        self.config = loaded
        AppLocalization.shared.language = loaded.language
    }

    public func start() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                IconPipeline.shared.invalidateAll()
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

        badgeMonitor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        trashMonitor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        AppLocalization.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncScreens() }
            .store(in: &cancellables)

        badgeMonitor.setEnabled(config.showAppBadges)
        trashMonitor.start()
        syncScreens()
    }

    public func stop() {
        saveDebounceTask?.cancel()
        saveDebounceTask = nil
        try? configStore.save(config)

        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        cancellables.removeAll()
        pointerTimer?.invalidate()
        pointerTimer = nil
        badgeMonitor.stop()
        trashMonitor.stop()

        for state in pointerStatesByDisplayUUID.values {
            state.invalidate()
        }
        for panel in panelsByDisplayUUID.values {
            panel.orderOut(nil)
        }
        panelsByDisplayUUID.removeAll()
        containersByDisplayUUID.removeAll()
        pointerStatesByDisplayUUID.removeAll()
        unmagnifiedFramesByDisplayUUID.removeAll()
        slotScreenRectsByDisplayUUID.removeAll()
        scrollOffsetsByDisplayUUID.removeAll()
    }

    public func updateConfig(_ newConfig: StageDockConfig) {
        self.config = newConfig
        AppLocalization.shared.language = newConfig.language
        badgeMonitor.setEnabled(newConfig.showAppBadges)
        syncScreens()

        saveDebounceTask?.cancel()
        saveDebounceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self else { return }
            try? self.configStore.save(self.config)
        }
    }

    public func setDockHidden(_ hidden: Bool) {
        isDockHidden = hidden
        syncScreens()
    }

    public func setActiveWorkspace(_ workspaceID: String?) {
        activeWorkspaceID = workspaceID
        syncScreens()
    }

    public func setSettingsWindowState(isOpen: Bool, isActive: Bool) {
        guard isSettingsOpen != isOpen || isSettingsActive != isActive else { return }
        isSettingsOpen = isOpen
        isSettingsActive = isActive
        syncScreens()
    }

    /// Returns the exact screen-space rect for a slot (accounting for scroll offset if `.scroll`).
    public func anchorForSlot(slotID: String? = nil, preferredDisplayUUID: String? = nil) -> (frame: NSRect, edge: DisplayEdge, displayUUID: String) {
        let mouse = NSEvent.mouseLocation
        let screen: NSScreen? = {
            if let preferredDisplayUUID,
               let match = NSScreen.screens.first(where: { displayUUID(for: $0) == preferredDisplayUUID })
            {
                return match
            }
            return NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        }()

        if let screen {
            let uuid = displayUUID(for: screen)
            let edge = config.displayConfig(for: uuid).edge
            if let slotID, var slotRect = slotScreenRectsByDisplayUUID[uuid]?[slotID] {
                if config.overflowBehavior == .scroll, let scrollOffset = scrollOffsetsByDisplayUUID[uuid], scrollOffset != 0 {
                    if edge.isVertical {
                        slotRect.origin.y += scrollOffset
                    } else {
                        slotRect.origin.x -= scrollOffset
                    }
                }
                return (slotRect, edge, uuid)
            }
            if let stableFrame = unmagnifiedFramesByDisplayUUID[uuid] {
                return (stableFrame, edge, uuid)
            }
            return (NSRect(x: screen.frame.midX - 200, y: screen.frame.minY + 20, width: 400, height: 72), edge, uuid)
        }
        return (NSRect(x: 500, y: 20, width: 400, height: 72), config.defaultDisplayConfig.edge, "")
    }

    public func primaryAnchor() -> (frame: NSRect, edge: DisplayEdge) {
        let resolved = anchorForSlot(slotID: nil)
        return (resolved.frame, resolved.edge)
    }

    public func reservedAreas() -> [ReservedDockArea] {
        guard !isDockHidden else { return [] }
        var areas: [ReservedDockArea] = []

        for screen in NSScreen.screens {
            let uuid = displayUUID(for: screen)
            guard config.isDisplayEnabled(uuid) else { continue }
            let dConfig = config.displayConfig(for: uuid)
            let isFullScreen = windowTracker.fullScreenDisplayUUIDs.contains(uuid)
            guard dConfig.windowGuard, dConfig.autoHideMode == .alwaysVisible, !isFullScreen else { continue }
            guard let panel = panelsByDisplayUUID[uuid], panel.alphaValue > 0.1 else { continue }

            let bandThickness = CGFloat(config.appearance.iconSize + config.appearance.padding * 2 + config.appearance.edgeMargin * 2)
            let frame = screen.frame
            let rect: CGRect
            switch dConfig.edge {
            case .bottom:
                rect = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: bandThickness)
            case .top:
                let topInset = max(screen.safeAreaInsets.top, max(0, frame.maxY - screen.visibleFrame.maxY))
                rect = CGRect(x: frame.minX, y: frame.maxY - bandThickness - topInset, width: frame.width, height: bandThickness + topInset)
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
        let enabledUUIDs = Set(screens.map { displayUUID(for: $0) }.filter { config.isDisplayEnabled($0) })

        for uuid in panelsByDisplayUUID.keys where !enabledUUIDs.contains(uuid) {
            pointerStatesByDisplayUUID.removeValue(forKey: uuid)?.invalidate()
            panelsByDisplayUUID.removeValue(forKey: uuid)?.orderOut(nil)
            containersByDisplayUUID.removeValue(forKey: uuid)
            unmagnifiedFramesByDisplayUUID.removeValue(forKey: uuid)
            slotScreenRectsByDisplayUUID.removeValue(forKey: uuid)
            scrollOffsetsByDisplayUUID.removeValue(forKey: uuid)
        }

        for screen in screens {
            let uuid = displayUUID(for: screen)
            guard enabledUUIDs.contains(uuid) else { continue }
            let dConfig = config.displayConfig(for: uuid)
            let appsForScreen = filteredApps(for: uuid, filterPerMonitor: dConfig.filterWindowsPerMonitor)
            let availableLength = availableLengthForDock(on: screen, edge: dConfig.edge)
            let screenFPS = max(30, screen.maximumFramesPerSecond)
            let backingScale = max(1.0, screen.backingScaleFactor)

            let pointerState = pointerStatesByDisplayUUID[uuid] ?? {
                let state = DockPointerState(framesPerSecond: screenFPS)
                pointerStatesByDisplayUUID[uuid] = state
                return state
            }()
            pointerState.updateRefreshRate(framesPerSecond: screenFPS)

            var displayActions = actions
            displayActions.onScrollOffsetChanged = { [weak self] offset in
                self?.scrollOffsetsByDisplayUUID[uuid] = offset
            }

            let view = DockBarView(
                config: config,
                displayConfig: dConfig,
                displayScale: backingScale,
                runningApps: appsForScreen,
                shelfCount: shelfService.shelfItems.count,
                trashCount: trashMonitor.itemCount,
                appBadges: badgeMonitor.badgesByBundleId,
                activeWorkspaceID: activeWorkspaceID,
                moduleTiles: moduleHost.moduleTiles,
                ephemeralTiles: Array(moduleHost.ephemeralTiles.values),
                availableLength: availableLength,
                isSettingsOpen: isSettingsOpen,
                isSettingsActive: isSettingsActive,
                pointerState: pointerState,
                actions: displayActions
            )

            let resting = DockBarView.computeRestingLayout(
                config: config,
                displayConfig: dConfig,
                runningApps: appsForScreen,
                shelfCount: shelfService.shelfItems.count,
                trashCount: trashMonitor.itemCount,
                appBadges: badgeMonitor.badgesByBundleId,
                activeWorkspaceID: activeWorkspaceID,
                moduleTiles: moduleHost.moduleTiles,
                ephemeralTiles: Array(moduleHost.ephemeralTiles.values),
                availableLength: availableLength,
                isSettingsOpen: isSettingsOpen,
                isSettingsActive: isSettingsActive
            )

            let panel: DockPanel
            let container: DockTrackingContainerView
            if let existingPanel = panelsByDisplayUUID[uuid],
               let existingContainer = containersByDisplayUUID[uuid]
            {
                panel = existingPanel
                container = existingContainer
                container.isVertical = dConfig.edge.isVertical
                container.hostingView.rootView = view
            } else {
                panel = DockPanel()
                let hosting = NSHostingView(rootView: view)
                hosting.sizingOptions = []
                container = DockTrackingContainerView(
                    hostingView: hosting,
                    pointerState: pointerState,
                    isVertical: dConfig.edge.isVertical
                )
                panel.contentView = container
                panelsByDisplayUUID[uuid] = panel
                containersByDisplayUUID[uuid] = container
            }

            let panelFrame = computePanelFrame(for: screen, edge: dConfig.edge, contentSize: resting.panelSize)
            container.shelfRestingRectInView = resting.shelfRectInPanel
            if panel.frame != panelFrame {
                panel.setFrame(panelFrame, display: true)
            }
            let stableBand = computeStableAnchorBand(
                for: panelFrame,
                edge: dConfig.edge,
                iconSize: resting.effectiveIconSize
            )
            unmagnifiedFramesByDisplayUUID[uuid] = stableBand

            let hoverOutreach = resting.innerHeadroom
            var screenSlots: [String: NSRect] = [:]
            for (slotID, localRect) in resting.slotRectsInPanel {
                let rawX = panelFrame.minX + localRect.minX
                let rawY = panelFrame.minY + localRect.minY
                let expandedRect: NSRect
                switch dConfig.edge {
                case .bottom:
                    expandedRect = NSRect(x: rawX, y: rawY, width: localRect.width, height: localRect.height + hoverOutreach)
                case .top:
                    expandedRect = NSRect(x: rawX, y: rawY - hoverOutreach, width: localRect.width, height: localRect.height + hoverOutreach)
                case .left:
                    expandedRect = NSRect(x: rawX, y: rawY, width: localRect.width + hoverOutreach, height: localRect.height)
                case .right:
                    expandedRect = NSRect(x: rawX - hoverOutreach, y: rawY, width: localRect.width + hoverOutreach, height: localRect.height)
                }
                let clampedX = min(max(expandedRect.minX, panelFrame.minX), max(panelFrame.minX, panelFrame.maxX - expandedRect.width))
                let clampedY = min(max(expandedRect.minY, panelFrame.minY), max(panelFrame.minY, panelFrame.maxY - expandedRect.height))
                screenSlots[slotID] = NSRect(x: clampedX, y: clampedY, width: expandedRect.width, height: expandedRect.height)
            }
            slotScreenRectsByDisplayUUID[uuid] = screenSlots

            let shouldAutoHide = shouldAutoHideDisplay(uuid: uuid, dConfig: dConfig, stableBand: stableBand)
            let isRevealed = !shouldAutoHide || revealedDisplayUUIDs.contains(uuid) || (isPopoverOpenProvider?() ?? false)
            let shouldShow = !isDockHidden && isRevealed

            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            panel.ignoresMouseEvents = !shouldShow
            let targetAlpha: CGFloat = shouldShow ? 1.0 : 0.0
            if abs(panel.alphaValue - targetAlpha) > 0.01 {
                if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    panel.alphaValue = targetAlpha
                } else {
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = shouldShow ? 0.16 : 0.22
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                        panel.animator().alphaValue = targetAlpha
                    }
                }
            }
        }
        updatePointerTimer()
    }

    private func shouldAutoHideDisplay(uuid: String, dConfig: DisplayDockConfig, stableBand: NSRect) -> Bool {
        if windowTracker.fullScreenDisplayUUIDs.contains(uuid) {
            return true
        }
        switch dConfig.autoHideMode {
        case .alwaysVisible:
            return false
        case .alwaysAutoHide:
            return true
        case .smartIntellihide:
            let frames = windowTracker.visibleAppKitWindowFramesByDisplayUUID[uuid] ?? []
            return frames.contains { $0.intersects(stableBand) }
        }
    }

    private func availableLengthForDock(on screen: NSScreen, edge: DisplayEdge) -> Double {
        let margin = CGFloat(config.appearance.edgeMargin * 2)
        if edge.isVertical {
            return Double(max(120, screen.visibleFrame.height - margin))
        }
        return Double(max(200, screen.frame.width - margin))
    }

    private func updatePointerTimer() {
        let needsIntellihide = !isDockHidden && NSScreen.screens.contains { screen in
            let uuid = displayUUID(for: screen)
            return config.isDisplayEnabled(uuid)
                && (config.displayConfig(for: uuid).autoHideMode != .alwaysVisible
                    || windowTracker.fullScreenDisplayUUIDs.contains(uuid))
        }
        if needsIntellihide && pointerTimer == nil {
            let scheduled = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.checkIntellihidePointer()
                }
            }
            scheduled.tolerance = 0.02
            pointerTimer = scheduled
        } else if !needsIntellihide && pointerTimer != nil {
            pointerTimer?.invalidate()
            pointerTimer = nil
            edgeHoverEnteredAtByDisplayUUID.removeAll()
        }
    }

    private func computeStableAnchorBand(for panelFrame: NSRect, edge: DisplayEdge, iconSize: Double) -> NSRect {
        let innerHeadroom = DockBarView.innerMagnificationHeadroom(config: config, iconSize: iconSize)
        switch edge {
        case .bottom:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY, width: panelFrame.width, height: max(40, panelFrame.height - innerHeadroom))
        case .top:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY + innerHeadroom, width: panelFrame.width, height: max(40, panelFrame.height - innerHeadroom))
        case .left:
            return NSRect(x: panelFrame.minX, y: panelFrame.minY, width: max(40, panelFrame.width - innerHeadroom), height: panelFrame.height)
        case .right:
            return NSRect(x: panelFrame.minX + innerHeadroom, y: panelFrame.minY, width: max(40, panelFrame.width - innerHeadroom), height: panelFrame.height)
        }
    }

    private func computePanelFrame(for screen: NSScreen, edge: DisplayEdge, contentSize: NSSize) -> NSRect {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let margin = CGFloat(config.appearance.edgeMargin)
        let topClearance = max(screen.safeAreaInsets.top, max(0, frame.maxY - visible.maxY))

        let width = min(contentSize.width, frame.width - margin * 2)
        let height = edge.isVertical
            ? min(contentSize.height, max(120, visible.height - margin * 2))
            : min(contentSize.height, frame.height - margin * 2)

        switch edge {
        case .bottom:
            return NSRect(x: frame.midX - width / 2, y: frame.minY + margin, width: width, height: height)
        case .top:
            return NSRect(x: frame.midX - width / 2, y: frame.maxY - height - margin - topClearance, width: width, height: height)
        case .left:
            let y = min(max(visible.minY + margin, visible.midY - height / 2), max(visible.minY + margin, visible.maxY - height - margin))
            return NSRect(x: frame.minX + margin, y: y, width: width, height: height)
        case .right:
            let y = min(max(visible.minY + margin, visible.midY - height / 2), max(visible.minY + margin, visible.maxY - height - margin))
            return NSRect(x: frame.maxX - width - margin, y: y, width: width, height: height)
        }
    }

    private func checkIntellihidePointer() {
        if isPopoverOpenProvider?() == true {
            return
        }

        let needsIntellihide = NSScreen.screens.contains { screen in
            let uuid = displayUUID(for: screen)
            return config.isDisplayEnabled(uuid)
                && (config.displayConfig(for: uuid).autoHideMode != .alwaysVisible
                    || windowTracker.fullScreenDisplayUUIDs.contains(uuid))
        }
        guard needsIntellihide else {
            edgeHoverEnteredAtByDisplayUUID.removeAll()
            if !revealedDisplayUUIDs.isEmpty {
                revealedDisplayUUIDs.removeAll()
                syncScreens()
            }
            return
        }

        let now = Date()
        let mouseLocation = NSEvent.mouseLocation
        var changed = false

        for screen in NSScreen.screens {
            let uuid = displayUUID(for: screen)
            let dConfig = config.displayConfig(for: uuid)
            let stableBand = unmagnifiedFramesByDisplayUUID[uuid] ?? .zero
            let shouldAutoHide = shouldAutoHideDisplay(uuid: uuid, dConfig: dConfig, stableBand: stableBand)
            guard shouldAutoHide, let panel = panelsByDisplayUUID[uuid] else {
                edgeHoverEnteredAtByDisplayUUID.removeValue(forKey: uuid)
                if revealedDisplayUUIDs.remove(uuid) != nil { changed = true }
                continue
            }

            let strip = edgeTriggerStrip(for: screen, edge: dConfig.edge)
            let isCurrentlyRevealed = revealedDisplayUUIDs.contains(uuid)

            if !isCurrentlyRevealed {
                if strip.contains(mouseLocation) {
                    let enteredAt = edgeHoverEnteredAtByDisplayUUID[uuid] ?? now
                    edgeHoverEnteredAtByDisplayUUID[uuid] = enteredAt
                    let elapsedMs = now.timeIntervalSince(enteredAt) * 1000.0
                    if elapsedMs >= Double(max(0, dConfig.autoHideRevealDelayMs)) {
                        edgeHoverEnteredAtByDisplayUUID.removeValue(forKey: uuid)
                        revealedDisplayUUIDs.insert(uuid)
                        changed = true
                    }
                } else {
                    edgeHoverEnteredAtByDisplayUUID.removeValue(forKey: uuid)
                }
            } else if !panel.frame.insetBy(dx: -24, dy: -24).union(strip).contains(mouseLocation) {
                edgeHoverEnteredAtByDisplayUUID.removeValue(forKey: uuid)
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
        let depth: CGFloat = 6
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
            app.windows.isEmpty || app.windows.contains { $0.displayUUID == displayUUID }
        }
    }

    private func displayUUID(for screen: NSScreen) -> String {
        let screenID = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        return DisplayGeometry.persistentDisplayUUID(for: screenID)
    }
}
