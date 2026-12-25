import AppKit
import StageDockCore
import StageDockSystem
import SwiftUI

private final class WindowObserverStorage: @unchecked Sendable {
    var tokens: [NSObjectProtocol] = []

    func removeAll() {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
        tokens.removeAll()
    }

    deinit {
        removeAll()
    }
}

/// Dedicated, resizable native macOS Settings window controller (`minSize: 820×580`).
@MainActor
public final class SettingsWindowController: NSWindowController {
    public var onWindowStateChanged: ((_ isOpen: Bool, _ isActive: Bool) -> Void)?
    private let reservedAreasProvider: () -> [ReservedDockArea]
    private let observers = WindowObserverStorage()

    public init(
        viewModel: SettingsViewModel,
        reservedAreasProvider: @escaping () -> [ReservedDockArea] = { [] }
    ) {
        self.reservedAreasProvider = reservedAreasProvider
        let rootView = SettingsRootView(viewModel: viewModel)
        let hosting = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hosting)
        window.title = AppLocalization.shared.t(.settingsWindowTitle)
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.toolbarStyle = .unified
        window.setContentSize(NSSize(width: 980, height: 680))
        window.minSize = NSSize(width: 860, height: 600)
        window.center()
        super.init(window: window)
        installWindowObservers(for: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        observers.removeAll()
    }

    public func showAndFocus() {
        window?.title = AppLocalization.shared.t(.settingsWindowTitle)
        NSApp.activate(ignoringOtherApps: true)
        window?.deminiaturize(nil)
        clampWindowClearOfDock()
        window?.makeKeyAndOrderFront(nil)
        notifyState()
    }

    public func clampWindowClearOfDock() {
        guard let window else { return }
        let areas = reservedAreasProvider()
        guard !areas.isEmpty else { return }
        let screen = window.screen ?? NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var frame = window.frame

        for area in areas where frame.intersects(area.rect) {
            let strip = area.rect
            switch area.edge {
            case .top:
                let maxAllowedTop = strip.minY - 8
                if frame.maxY > maxAllowedTop {
                    let delta = frame.maxY - maxAllowedTop
                    let shiftedY = frame.minY - delta
                    if shiftedY >= visible.minY + 8 {
                        frame.origin.y = shiftedY
                    } else {
                        frame.origin.y = visible.minY + 8
                        frame.size.height = max(window.minSize.height, maxAllowedTop - frame.origin.y)
                    }
                }
            case .bottom:
                let minAllowedBottom = strip.maxY + 8
                if frame.minY < minAllowedBottom {
                    let delta = minAllowedBottom - frame.minY
                    let shiftedY = frame.minY + delta
                    if shiftedY + frame.height <= visible.maxY - 8 {
                        frame.origin.y = shiftedY
                    } else {
                        frame.origin.y = minAllowedBottom
                        frame.size.height = max(window.minSize.height, (visible.maxY - 8) - minAllowedBottom)
                    }
                }
            case .left:
                let minAllowedX = strip.maxX + 8
                if frame.minX < minAllowedX {
                    frame.origin.x = min(minAllowedX, max(visible.minX + 8, visible.maxX - frame.width - 8))
                }
            case .right:
                let maxAllowedRight = strip.minX - 8
                if frame.maxX > maxAllowedRight {
                    frame.origin.x = max(visible.minX + 8, maxAllowedRight - frame.width)
                }
            }
        }

        if frame != window.frame {
            window.setFrame(frame, display: true)
        }
    }

    private func installWindowObservers(for window: NSWindow) {
        let nc = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didBecomeKeyNotification,
            NSWindow.didResignKeyNotification,
            NSWindow.willCloseNotification
        ]
        for name in names {
            let token = nc.addObserver(forName: name, object: window, queue: .main) { [weak self] notification in
                let closing = (notification.name == NSWindow.willCloseNotification)
                Task { @MainActor [weak self] in
                    if closing {
                        self?.onWindowStateChanged?(false, false)
                    } else {
                        self?.notifyState()
                    }
                }
            }
            observers.tokens.append(token)
        }

        let appNames: [Notification.Name] = [
            NSApplication.didBecomeActiveNotification,
            NSApplication.didResignActiveNotification
        ]
        for name in appNames {
            let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.notifyState()
                }
            }
            observers.tokens.append(token)
        }
    }

    private func notifyState() {
        guard let window else {
            onWindowStateChanged?(false, false)
            return
        }
        let isOpen = window.isVisible || window.isMiniaturized
        let isActive = window.isVisible && (window.isKeyWindow || NSApp.isActive)
        onWindowStateChanged?(isOpen, isActive)
    }
}
