import AppKit
import SwiftUI

final class DockPanel: NSPanel {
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

/// Hosts `NSHostingView<DockBarView>` (`sizingOptions = []`) and routes AppKit `NSTrackingArea`
/// motion to `DockPointerState` (display-paced coalescing + 0.15s cosine ramp).
final class DockTrackingContainerView: NSView {
    let hostingView: NSHostingView<DockBarView>
    let pointerState: DockPointerState
    var isVertical: Bool
    var shelfRestingRectInView: CGRect = .zero
    private var trackingArea: NSTrackingArea?

    init(hostingView: NSHostingView<DockBarView>, pointerState: DockPointerState, isVertical: Bool) {
        self.hostingView = hostingView
        self.pointerState = pointerState
        self.isVertical = isVertical
        super.init(frame: .zero)

        hostingView.sizingOptions = []
        hostingView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        self.trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        guard shelfRestingRectInView == .zero || shelfRestingRectInView.insetBy(dx: -4, dy: -4).contains(pt) else {
            return
        }
        pointerState.enter(at: axisCoordinate(for: pt))
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if pointerState.axisCoordinate == nil {
            guard shelfRestingRectInView == .zero || shelfRestingRectInView.insetBy(dx: -4, dy: -4).contains(pt) else {
                return
            }
            pointerState.enter(at: axisCoordinate(for: pt))
        } else {
            pointerState.move(to: axisCoordinate(for: pt))
        }
    }

    override func mouseExited(with event: NSEvent) {
        pointerState.exit()
    }

    private func axisCoordinate(for pt: CGPoint) -> CGFloat {
        if isVertical {
            return isFlipped ? pt.y : (bounds.height - pt.y)
        }
        return pt.x
    }
}

