import AppKit
import FloatingPanelKit
import StageDockCore
import SwiftUI

private final class FloatingPopoverPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class MonitorStorage: @unchecked Sendable {
    var globalMouseMonitor: Any?
    var localMouseMonitor: Any?
    var localKeyMonitor: Any?
    var menuBeginObserver: NSObjectProtocol?
    var menuEndObserver: NSObjectProtocol?
    var hoverCheckTimer: Timer?

    func teardown() {
        hoverCheckTimer?.invalidate()
        hoverCheckTimer = nil
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
        if let menuBeginObserver {
            NotificationCenter.default.removeObserver(menuBeginObserver)
            self.menuBeginObserver = nil
        }
        if let menuEndObserver {
            NotificationCenter.default.removeObserver(menuEndObserver)
            self.menuEndObserver = nil
        }
    }

    deinit {
        teardown()
    }
}

/// Hosts dock popovers anchored cleanly to the exact hovered/clicked slot rect,
/// supporting dynamic content re-fitting after async thumbnails arrive, click-outside dismissal,
/// Escape dismissal, and a 220 ms hover grace period.
@MainActor
public final class PopoverPanelController {
    private let panel = FloatingPopoverPanel()
    private let monitors = MonitorStorage()
    private var currentAnchorID: String?
    private var lastAnchorFrame: NSRect = .zero
    private var lastEdge: DisplayEdge = .bottom
    private var autoDismissOnHoverLeave = false
    private var isSourceSlotHovered = false
    private var isMenuTracking = false
    private var hoverOutsideSince: Date?
    private let hoverGracePeriod: TimeInterval = 0.22

    public var isVisible: Bool {
        panel.isVisible
    }

    public init() {}

    deinit {
        monitors.teardown()
    }

    public func setSourceSlotHovered(_ hovered: Bool) {
        isSourceSlotHovered = hovered
        if hovered {
            hoverOutsideSince = nil
        } else if autoDismissOnHoverLeave, panel.isVisible, hoverOutsideSince == nil {
            hoverOutsideSince = Date()
        }
    }

    public func toggle<Content: View>(
        anchorID: String,
        dockFrame: NSRect,
        edge: DisplayEdge,
        autoDismissOnHoverLeave: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        if panel.isVisible, currentAnchorID == anchorID {
            close()
            return
        }
        show(
            anchorID: anchorID,
            dockFrame: dockFrame,
            edge: edge,
            autoDismissOnHoverLeave: autoDismissOnHoverLeave,
            content: content
        )
    }

    public func show<Content: View>(
        anchorID: String,
        dockFrame: NSRect,
        edge: DisplayEdge,
        autoDismissOnHoverLeave: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        currentAnchorID = anchorID
        lastAnchorFrame = dockFrame
        lastEdge = edge
        self.autoDismissOnHoverLeave = autoDismissOnHoverLeave
        self.hoverOutsideSince = nil

        let hosting = NSHostingView(rootView: content())
        panel.contentView = hosting
        refitToContent()
        panel.orderFrontRegardless()
        installEventMonitors()
        if autoDismissOnHoverLeave {
            startHoverGraceTimer()
        } else {
            monitors.hoverCheckTimer?.invalidate()
            monitors.hoverCheckTimer = nil
        }
    }

    /// Re-computes `fittingSize` and re-clamps `panel.frame` when async thumbnails or live windows update.
    public func refitToContent() {
        guard let hosting = panel.contentView else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        guard size.width > 1, size.height > 1 else { return }
        let origin = anchorOrigin(for: size, dockFrame: lastAnchorFrame, edge: lastEdge)
        let target = NSRect(origin: origin, size: size)
        if panel.frame != target {
            panel.setFrame(target, display: true)
        }
        panel.invalidateShadow()
    }

    public func close() {
        currentAnchorID = nil
        autoDismissOnHoverLeave = false
        isMenuTracking = false
        hoverOutsideSince = nil
        panel.orderOut(nil)
        panel.contentView = nil
        monitors.teardown()
    }

    private func anchorOrigin(for size: NSSize, dockFrame: NSRect, edge: DisplayEdge) -> NSPoint {
        let gap: CGFloat = 8
        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(dockFrame) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x: CGFloat
        var y: CGFloat

        switch edge {
        case .bottom:
            x = dockFrame.midX - size.width / 2
            y = dockFrame.maxY + gap
        case .top:
            x = dockFrame.midX - size.width / 2
            y = dockFrame.minY - size.height - gap
        case .left:
            x = dockFrame.maxX + gap
            y = dockFrame.midY - size.height / 2
        case .right:
            x = dockFrame.minX - size.width - gap
            y = dockFrame.midY - size.height / 2
        }

        x = max(screenFrame.minX + 8, min(x, screenFrame.maxX - size.width - 8))
        y = max(screenFrame.minY + 8, min(y, screenFrame.maxY - size.height - 8))
        return NSPoint(x: x, y: y)
    }

    private func installEventMonitors() {
        monitors.teardown()

        monitors.globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.panel.isVisible, !self.isMenuTracking else { return }
                let mouse = NSEvent.mouseLocation
                if !self.panel.frame.contains(mouse) {
                    self.close()
                }
            }
        }

        monitors.localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, self.panel.isVisible, !self.isMenuTracking else { return event }
            let mouse = NSEvent.mouseLocation
            if event.window !== self.panel && !self.panel.frame.contains(mouse) {
                self.close()
            }
            return event
        }

        monitors.localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.keyCode == 53 { // Escape
                self.close()
                return nil
            }
            return event
        }

        let nc = NotificationCenter.default
        monitors.menuBeginObserver = nc.addObserver(
            forName: NSMenu.didBeginTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isMenuTracking = true
                self?.hoverOutsideSince = nil
            }
        }
        monitors.menuEndObserver = nc.addObserver(
            forName: NSMenu.didEndTrackingNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isMenuTracking = false
                self?.hoverOutsideSince = nil
            }
        }
    }

    private func startHoverGraceTimer() {
        monitors.hoverCheckTimer?.invalidate()
        let timer = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateHoverGracePeriod()
            }
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        monitors.hoverCheckTimer = timer
    }

    private func evaluateHoverGracePeriod() {
        guard panel.isVisible, autoDismissOnHoverLeave else {
            monitors.hoverCheckTimer?.invalidate()
            monitors.hoverCheckTimer = nil
            return
        }

        if isMenuTracking {
            hoverOutsideSince = nil
            return
        }

        let mouse = NSEvent.mouseLocation
        let insidePopover = panel.frame.insetBy(dx: -8, dy: -8).contains(mouse)
        if insidePopover || isSourceSlotHovered {
            hoverOutsideSince = nil
            return
        }

        let now = Date()
        if let outsideSince = hoverOutsideSince {
            if now.timeIntervalSince(outsideSince) >= hoverGracePeriod {
                close()
            }
        } else {
            hoverOutsideSince = now
        }
    }
}
