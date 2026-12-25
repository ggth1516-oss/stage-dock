import AppKit
import Foundation

/// Detects rapid cursor reversals while the user is actively dragging a file or item (`NSPasteboard(name: .drag)`),
/// allowing StageDock to summon the Shelf directly under the cursor (adapted from permissive `MacFileRelay`).
@MainActor
public final class DragShakeMonitor {
    public var onShakeSummon: ((NSPoint) -> Void)?

    private var isEnabled = false
    private var globalMonitor: Any?
    private var localMonitor: Any?

    private var samplePoints: [(x: CGFloat, time: TimeInterval)] = []
    private var lastDirection = 0
    private var directionReversals = 0
    private var lastReversalTime: TimeInterval = 0
    private var lastTriggerTime: TimeInterval = 0
    private var dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount

    private let distanceThreshold: CGFloat = 16.0
    private let requiredReversals = 3
    private let timeWindow: TimeInterval = 0.45

    public init() {}

    public func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        if enabled {
            start()
        } else {
            stop()
        }
    }

    public func start() {
        stop()
        guard isEnabled else { return }
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged]

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            Task { @MainActor [weak self] in
                self?.handleEventType(type)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            let type = event.type
            Task { @MainActor [weak self] in
                self?.handleEventType(type)
            }
            return event
        }
    }

    public func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        resetTracking()
    }

    private func handleEventType(_ type: NSEvent.EventType) {
        switch type {
        case .leftMouseDown:
            dragChangeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
            resetTracking()
        case .leftMouseDragged:
            evaluateMovement(point: NSEvent.mouseLocation)
        default:
            break
        }
    }

    private func resetTracking() {
        samplePoints.removeAll(keepingCapacity: true)
        lastDirection = 0
        directionReversals = 0
    }

    private func evaluateMovement(point: NSPoint) {
        let now = Date().timeIntervalSinceReferenceDate
        if now - lastTriggerTime < 0.45 { return }

        samplePoints.append((x: point.x, time: now))
        samplePoints.removeAll { now - $0.time >= timeWindow }
        guard samplePoints.count >= 3 else { return }

        let p1 = samplePoints[samplePoints.count - 2]
        let p2 = samplePoints[samplePoints.count - 1]
        let deltaX = p2.x - p1.x

        if abs(deltaX) > distanceThreshold {
            let currentDir = deltaX > 0 ? 1 : -1
            if lastDirection != 0 && currentDir != lastDirection {
                directionReversals += 1
                lastReversalTime = now
                if directionReversals >= requiredReversals {
                    let isContentDrag = NSPasteboard(name: .drag).changeCount != dragChangeCountAtMouseDown
                    guard isContentDrag else {
                        resetTracking()
                        return
                    }
                    lastTriggerTime = now
                    resetTracking()
                    onShakeSummon?(point)
                    return
                }
            }
            lastDirection = currentDir
        }

        if now - lastReversalTime > timeWindow {
            directionReversals = 0
        }
    }
}
