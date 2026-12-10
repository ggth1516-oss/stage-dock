import AppKit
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
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Hosts dock popovers anchored cleanly to the dock's stable unmagnified edge (zero upward jump).
@MainActor
public final class PopoverPanelController {
    private let panel = FloatingPopoverPanel()
    private var outsideMonitor: Any?
    private var currentAnchorID: String?

    public var isVisible: Bool {
        panel.isVisible
    }

    public init() {}

    public func toggle<Content: View>(
        anchorID: String,
        dockFrame: NSRect,
        edge: DisplayEdge,
        @ViewBuilder content: () -> Content
    ) {
        if panel.isVisible, currentAnchorID == anchorID {
            close()
            return
        }
        show(anchorID: anchorID, dockFrame: dockFrame, edge: edge, content: content)
    }

    public func show<Content: View>(
        anchorID: String,
        dockFrame: NSRect,
        edge: DisplayEdge,
        @ViewBuilder content: () -> Content
    ) {
        currentAnchorID = anchorID
        let hosting = NSHostingView(rootView: content())
        panel.contentView = hosting
        let size = hosting.fittingSize
        let origin = anchorOrigin(for: size, dockFrame: dockFrame, edge: edge)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
        installOutsideClickMonitor()
    }

    public func close() {
        currentAnchorID = nil
        panel.orderOut(nil)
        removeOutsideClickMonitor()
    }

    private func anchorOrigin(for size: NSSize, dockFrame: NSRect, edge: DisplayEdge) -> NSPoint {
        let gap: CGFloat = 6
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

    private func installOutsideClickMonitor() {
        removeOutsideClickMonitor()
        outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let mouse = NSEvent.mouseLocation
                if !self.panel.frame.contains(mouse) {
                    self.close()
                }
            }
        }
    }

    private func removeOutsideClickMonitor() {
        if let outsideMonitor {
            NSEvent.removeMonitor(outsideMonitor)
            self.outsideMonitor = nil
        }
    }
}
