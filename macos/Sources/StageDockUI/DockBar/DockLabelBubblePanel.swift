import AppKit
import StageDockCore
import SwiftUI

/// Lightweight non-activating tooltip bubble anchored cleanly above/beside a dock tile
/// for closed apps and system tiles, matching native macOS Dock behavior.
@MainActor
public final class DockLabelBubblePanel {
    private let panel: NSPanel

    public init() {
        let p = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 3)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        self.panel = p
    }

    public func show(text: String, anchorFrame: NSRect, edge: DisplayEdge, appearance: DockAppearanceConfig) {
        guard !text.isEmpty else {
            hide()
            return
        }

        let content = Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(textColor(for: appearance))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(bubbleBackground(for: appearance))

        let hosting = NSHostingView(rootView: content)
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        guard size.width > 1, size.height > 1 else { return }

        panel.contentView = hosting
        let origin = originPoint(for: size, anchorFrame: anchorFrame, edge: edge)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.invalidateShadow()

        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.12
                panel.animator().alphaValue = 1
            }
        } else {
            panel.alphaValue = 1
        }
    }

    public func hide() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
    }

    private func originPoint(for size: NSSize, anchorFrame: NSRect, edge: DisplayEdge) -> NSPoint {
        let gap: CGFloat = 10
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchorFrame) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x: CGFloat
        var y: CGFloat
        switch edge {
        case .bottom:
            x = anchorFrame.midX - size.width / 2
            y = anchorFrame.maxY + gap
        case .top:
            x = anchorFrame.midX - size.width / 2
            y = anchorFrame.minY - size.height - gap
        case .left:
            x = anchorFrame.maxX + gap
            y = anchorFrame.midY - size.height / 2
        case .right:
            x = anchorFrame.minX - size.width - gap
            y = anchorFrame.midY - size.height / 2
        }
        x = max(screen.minX + 8, min(x, screen.maxX - size.width - 8))
        y = max(screen.minY + 8, min(y, screen.maxY - size.height - 8))
        return NSPoint(x: x, y: y)
    }

    @ViewBuilder
    private func bubbleBackground(for appearance: DockAppearanceConfig) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        switch appearance.materialStyle {
        case .liquidGlass:
            shape.fill(.ultraThinMaterial)
                .overlay(shape.fill(Color(stageHex: appearance.barColorHex).opacity(max(0.03, appearance.opacity * 0.45))))
                .overlay(shape.strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75))
        case .solid:
            shape.fill(Color(stageHex: appearance.barColorHex).opacity(max(0.75, appearance.opacity)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
        case .oled:
            shape.fill(Color.black.opacity(max(0.75, appearance.opacity)))
                .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75))
        }
    }

    private func textColor(for appearance: DockAppearanceConfig) -> Color {
        guard appearance.autoContrast else { return .white }
        switch appearance.materialStyle {
        case .solid:
            return LayoutEngine.isLightBackground(hex: appearance.barColorHex) ? .black : .white
        case .oled:
            return .white
        case .liquidGlass:
            if appearance.opacity > 0.65 && LayoutEngine.isLightBackground(hex: appearance.barColorHex) {
                return .black
            }
            return .primary
        }
    }
}
