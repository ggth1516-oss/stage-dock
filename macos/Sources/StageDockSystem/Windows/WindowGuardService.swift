@preconcurrency import AppKit
@preconcurrency import ApplicationServices
import Foundation
import MacSystemKit
import StageDockCore

/// Prevents active/maximized windows from overlapping reserved StageDock bands on each display.
@MainActor
public final class WindowGuardService: NSObject {
    public var reservedAreasProvider: () -> [ReservedDockArea] = { [] }

    private var isRunning = false
    private var observers: [pid_t: AXObserver] = [:]
    private var pendingWindows: [AXUIElement] = []
    private var flushTimer: Timer?
    private var trustPollTimer: Timer?
    private var recentlyAdjusted: [(window: AXUIElement, date: Date)] = []

    public override init() {
        super.init()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true

        WindowIDResolver.applyMessagingTimeout(1.0, to: AXUIElementCreateSystemWide())

        if PermissionChecker.isAccessibilityTrusted(prompt: false) {
            attachAllAndObserve()
        } else {
            let timer = Timer(timeInterval: 2.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isRunning else { return }
                    if PermissionChecker.isAccessibilityTrusted(prompt: false) {
                        self.trustPollTimer?.invalidate()
                        self.trustPollTimer = nil
                        self.attachAllAndObserve()
                    }
                }
            }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)
            trustPollTimer = timer
        }
    }

    private func attachAllAndObserve() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(appLaunched(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appActivated(_:)), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        center.addObserver(self, selector: #selector(appTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)

        for app in NSWorkspace.shared.runningApplications {
            attach(app)
        }
        refitSoon()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        trustPollTimer?.invalidate()
        trustPollTimer = nil
        flushTimer?.invalidate()
        flushTimer = nil
        pendingWindows.removeAll()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for observer in observers.values {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observers.removeAll()
    }

    public func refitSoon() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(refitAll), object: nil)
        perform(#selector(refitAll), with: nil, afterDelay: 0.5)
    }

    @objc private func refitAll() {
        guard isRunning, PermissionChecker.isAccessibilityTrusted(prompt: false) else { return }
        for pid in observers.keys {
            let appElement = AXUIElementCreateApplication(pid)
            WindowIDResolver.applyMessagingTimeout(0.5, to: appElement)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value) == .success,
                  let windows = value as? [AXUIElement]
            else { continue }
            windows.forEach(fit)
        }
    }

    @objc private func appLaunched(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            self?.attach(app)
        }
    }

    @objc private func appActivated(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        attach(app)
    }

    @objc private func appTerminated(_ notification: Notification) {
        guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let observer = observers.removeValue(forKey: app.processIdentifier)
        else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    private func attach(_ app: NSRunningApplication) {
        let pid = app.processIdentifier
        guard isRunning,
              app.activationPolicy == .regular,
              app != .current,
              observers[pid] == nil
        else { return }

        var created: AXObserver?
        guard AXObserverCreate(pid, guardCallback, &created) == .success, let observer = created else { return }
        let element = AXUIElementCreateApplication(pid)
        WindowIDResolver.applyMessagingTimeout(0.5, to: element)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, element, kAXWindowCreatedNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        observers[pid] = observer

        var windowsRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXWindowsAttribute as CFString, &windowsRef) == .success,
           let windows = windowsRef as? [AXUIElement]
        {
            for win in windows {
                watch(win)
            }
        }
    }

    private func watch(_ window: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success, let observer = observers[pid] else { return }
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, window, kAXWindowResizedNotification as CFString, refcon)
    }

    fileprivate func handle(_ notification: String, for window: AXUIElement) {
        if notification == kAXWindowCreatedNotification {
            watch(window)
        }
        recentlyAdjusted.removeAll { $0.date.timeIntervalSinceNow < -1.0 }
        guard !recentlyAdjusted.contains(where: { CFEqual($0.window, window) }) else { return }
        if !pendingWindows.contains(where: { CFEqual($0, window) }) {
            pendingWindows.append(window)
        }
        flushTimer?.invalidate()
        flushTimer = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(flush), userInfo: nil, repeats: false)
    }

    @objc private func flush() {
        guard NSEvent.pressedMouseButtons & 1 == 0 else {
            flushTimer = Timer.scheduledTimer(timeInterval: 0.25, target: self, selector: #selector(flush), userInfo: nil, repeats: false)
            return
        }
        let batch = pendingWindows
        pendingWindows.removeAll()
        batch.forEach(fit)
    }

    private func fit(_ window: AXUIElement) {
        WindowIDResolver.applyMessagingTimeout(0.5, to: window)
        guard isAdjustable(window),
              let appKitFrame = currentAppKitFrame(of: window),
              let fittedAppKit = Self.fitted(appKitFrame, clearOf: reservedAreasProvider())
        else { return }

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let axTarget = DisplayGeometry.axRect(fromAppKit: fittedAppKit, primaryScreenHeight: primaryHeight)
        DisplayGeometry.setWindowFrameSafe(window, frame: axTarget)
        recentlyAdjusted.append((window, Date()))
    }

    public static func fitted(_ frame: CGRect, clearOf areas: [ReservedDockArea]) -> CGRect? {
        var target = frame
        for area in areas where target.intersects(area.rect) {
            let strip = area.rect
            switch area.edge {
            case .bottom:
                target = CGRect(x: target.minX, y: strip.maxY, width: target.width, height: target.maxY - strip.maxY)
            case .top:
                target.size.height = strip.minY - target.minY
            case .left:
                target = CGRect(x: strip.maxX, y: target.minY, width: target.maxX - strip.maxX, height: target.height)
            case .right:
                target.size.width = strip.minX - target.minX
            }
        }
        guard target != frame, target.width >= 200, target.height >= 120 else { return nil }
        return target
    }

    private func isAdjustable(_ window: AXUIElement) -> Bool {
        guard copyAttribute(kAXSubroleAttribute as CFString, of: window) as? String == kAXStandardWindowSubrole,
              (copyAttribute(kAXMinimizedAttribute as CFString, of: window) as? NSNumber)?.boolValue != true,
              (copyAttribute("AXFullScreen" as CFString, of: window) as? NSNumber)?.boolValue != true
        else { return false }

        var settable: DarwinBoolean = false
        AXUIElementIsAttributeSettable(window, kAXSizeAttribute as CFString, &settable)
        return settable.boolValue
    }

    private func currentAppKitFrame(of window: AXUIElement) -> CGRect? {
        guard let posRef = copyAttribute(kAXPositionAttribute as CFString, of: window),
              let sizeRef = copyAttribute(kAXSizeAttribute as CFString, of: window),
              CFGetTypeID(posRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID()
        else { return nil }

        var pos = CGPoint.zero
        var size = CGSize.zero
        let posVal = unsafeDowncast(posRef, to: AXValue.self)
        let sizeVal = unsafeDowncast(sizeRef, to: AXValue.self)
        guard AXValueGetValue(posVal, .cgPoint, &pos),
              AXValueGetValue(sizeVal, .cgSize, &size)
        else { return nil }

        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return DisplayGeometry.appKitRect(
            fromAX: CGRect(origin: pos, size: size),
            primaryScreenHeight: primaryHeight
        )
    }

    private func copyAttribute(_ attr: CFString, of element: AXUIElement) -> CFTypeRef? {
        var val: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attr, &val) == .success ? val : nil
    }
}

private func guardCallback(
    _ observer: AXObserver,
    _ element: AXUIElement,
    _ notification: CFString,
    _ refcon: UnsafeMutableRawPointer?
) {
    guard let refcon else { return }
    let service = Unmanaged<WindowGuardService>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    MainActor.assumeIsolated {
        service.handle(name, for: element)
    }
}
