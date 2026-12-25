import AppKit
import Foundation

/// Publishes coalesced cursor axis coordinate and 0.15s cosine enter/exit ramp
/// paced to the host display's `maximumFramesPerSecond` with zero idle timers.
@MainActor
public final class DockPointerState: ObservableObject {
    @Published public private(set) var axisCoordinate: CGFloat?
    @Published public private(set) var rampFactor: CGFloat = 0

    private var frameInterval: TimeInterval
    private var pendingCoordinate: CGFloat?
    private var lastPublishTime: CFTimeInterval = 0
    private var publishTimer: Timer?
    private var rampTimer: Timer?
    private var rampStartTime: CFTimeInterval = 0
    private var rampStartValue: CGFloat = 0
    private var rampTargetValue: CGFloat = 0
    private let rampDuration: CFTimeInterval = 0.15

    public init(framesPerSecond: Int = 60, axisCoordinate: CGFloat? = nil) {
        self.frameInterval = 1.0 / Double(max(30, framesPerSecond))
        self.axisCoordinate = axisCoordinate
        self.rampFactor = axisCoordinate == nil ? 0 : 1
    }

    public func updateRefreshRate(framesPerSecond: Int) {
        frameInterval = 1.0 / Double(max(30, framesPerSecond))
    }

    public func enter(at coordinate: CGFloat) {
        pendingCoordinate = nil
        publishTimer?.invalidate()
        publishTimer = nil
        axisCoordinate = coordinate
        lastPublishTime = CACurrentMediaTime()
        beginRamp(to: 1.0)
    }

    public func move(to coordinate: CGFloat) {
        let reference = pendingCoordinate ?? axisCoordinate
        if let reference, abs(reference - coordinate) < 0.25 {
            if rampTargetValue < 1.0 { beginRamp(to: 1.0) }
            return
        }

        let now = CACurrentMediaTime()
        if now - lastPublishTime >= frameInterval {
            publishTimer?.invalidate()
            publishTimer = nil
            pendingCoordinate = nil
            axisCoordinate = coordinate
            lastPublishTime = now
        } else {
            pendingCoordinate = coordinate
            if publishTimer == nil {
                let remaining = max(0.001, frameInterval - (now - lastPublishTime))
                let timer = Timer(timeInterval: remaining, repeats: false) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.flushPendingMove()
                    }
                }
                RunLoop.main.add(timer, forMode: .common)
                publishTimer = timer
            }
        }
        if rampTargetValue < 1.0 {
            beginRamp(to: 1.0)
        }
    }

    public func exit() {
        publishTimer?.invalidate()
        publishTimer = nil
        pendingCoordinate = nil
        beginRamp(to: 0.0)
    }

    public func invalidate() {
        publishTimer?.invalidate()
        publishTimer = nil
        rampTimer?.invalidate()
        rampTimer = nil
        pendingCoordinate = nil
        axisCoordinate = nil
        rampFactor = 0
    }

    private func flushPendingMove() {
        publishTimer = nil
        guard let coord = pendingCoordinate else { return }
        pendingCoordinate = nil
        axisCoordinate = coord
        lastPublishTime = CACurrentMediaTime()
    }

    private func beginRamp(to target: CGFloat) {
        guard abs(rampTargetValue - target) > 0.001 || (rampTimer == nil && abs(rampFactor - target) > 0.001) else {
            return
        }
        rampStartTime = CACurrentMediaTime()
        rampStartValue = rampFactor
        rampTargetValue = target
        guard rampTimer == nil else { return }

        let timer = Timer(timeInterval: frameInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepRamp()
            }
        }
        timer.tolerance = frameInterval * 0.25
        RunLoop.main.add(timer, forMode: .common)
        rampTimer = timer
    }

    private func stepRamp() {
        let elapsed = CACurrentMediaTime() - rampStartTime
        let t = min(1.0, max(0.0, elapsed / rampDuration))
        let eased = 0.5 - 0.5 * cos(t * .pi)
        let value = rampStartValue + (rampTargetValue - rampStartValue) * CGFloat(eased)
        rampFactor = value

        if t >= 1.0 {
            rampFactor = rampTargetValue
            rampTimer?.invalidate()
            rampTimer = nil
            if rampTargetValue == 0 {
                axisCoordinate = nil
            }
        }
    }
}
