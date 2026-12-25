import AppKit
import CoreMedia
import Darwin
import Foundation
import MacSystemKit
import QuartzCore
@preconcurrency import ScreenCaptureKit

private final class PrivateWindowAlphaController: @unchecked Sendable {
    private typealias CGSConnectionID = UInt32
    private typealias CGSMainConnectionIDFunc = @convention(c) () -> CGSConnectionID
    private typealias CGSGetWindowAlphaFunc = @convention(c) (CGSConnectionID, CGWindowID, UnsafeMutablePointer<CGFloat>) -> CGError
    private typealias CGSSetWindowAlphaFunc = @convention(c) (CGSConnectionID, CGWindowID, CGFloat) -> CGError

    private let connectionID: CGSConnectionID
    private let getAlpha: CGSGetWindowAlphaFunc
    private let setAlpha: CGSSetWindowAlphaFunc
    private var savedAlphas: [CGWindowID: CGFloat] = [:]

    init?() {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let mainSym = dlsym(rtldDefault, "CGSMainConnectionID"),
              let getSym = dlsym(rtldDefault, "CGSGetWindowAlpha"),
              let setSym = dlsym(rtldDefault, "CGSSetWindowAlpha")
        else {
            return nil
        }
        let mainFn = unsafeBitCast(mainSym, to: CGSMainConnectionIDFunc.self)
        self.connectionID = mainFn()
        self.getAlpha = unsafeBitCast(getSym, to: CGSGetWindowAlphaFunc.self)
        self.setAlpha = unsafeBitCast(setSym, to: CGSSetWindowAlphaFunc.self)
    }

    func fadeSourceWindow(_ windowID: CGWindowID, targetAlpha: CGFloat = 0.05) {
        if savedAlphas[windowID] == nil {
            var current: CGFloat = 1.0
            if getAlpha(connectionID, windowID, &current) == .success {
                savedAlphas[windowID] = current
            } else {
                savedAlphas[windowID] = 1.0
            }
        }
        _ = setAlpha(connectionID, windowID, targetAlpha)
    }

    func restore(windowID: CGWindowID) {
        guard let original = savedAlphas.removeValue(forKey: windowID) else { return }
        _ = setAlpha(connectionID, windowID, original)
    }

    func restoreAll() {
        let copy = savedAlphas
        savedAlphas.removeAll()
        for (id, alpha) in copy {
            _ = setAlpha(connectionID, id, alpha)
        }
    }
}

private let sharedPiPCIContext = CIContext(options: [.useSoftwareRenderer: false])

/// Floating Live PiP `NSPanel` mirroring a single target window via `ScreenCaptureKit`.
/// Shares one `CIContext`, scales stream configuration by host `backingScaleFactor`,
/// and optionally fades the source window via `PrivateWindowAlphaController`.
@MainActor
public final class LivePiPController {
    private let alphaController = PrivateWindowAlphaController()

    private final class PiPFrameRelay: NSObject, SCStreamOutput {
        private let onFrame: @Sendable (CGImage) -> Void

        init(onFrame: @escaping @Sendable (CGImage) -> Void) {
            self.onFrame = onFrame
        }

        func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
            guard type == .screen,
                  sampleBuffer.isValid,
                  let imageBuffer = sampleBuffer.imageBuffer
            else { return }
            let ciImage = CIImage(cvImageBuffer: imageBuffer)
            guard let cgImage = sharedPiPCIContext.createCGImage(ciImage, from: ciImage.extent) else { return }
            onFrame(cgImage)
        }
    }

    @MainActor
    private final class PiPSession: NSObject, NSWindowDelegate {
        let windowID: CGWindowID
        let fadeSourceWindow: Bool
        let panel: NSPanel
        let displayLayer: CALayer
        var stream: SCStream?
        var relay: PiPFrameRelay?
        var onClose: ((CGWindowID) -> Void)?

        init(windowID: CGWindowID, title: String, fadeSourceWindow: Bool, onClose: @escaping (CGWindowID) -> Void) {
            self.windowID = windowID
            self.fadeSourceWindow = fadeSourceWindow
            self.onClose = onClose
            self.displayLayer = CALayer()
            self.displayLayer.contentsGravity = .resizeAspect
            self.displayLayer.backgroundColor = NSColor.black.cgColor

            let screenVisible = NSScreen.main?.visibleFrame ?? NSRect(x: 100, y: 100, width: 1200, height: 800)
            let frame = NSRect(x: screenVisible.maxX - 380, y: screenVisible.maxY - 240, width: 360, height: 220)
            let panel = NSPanel(
                contentRect: frame,
                styleMask: [.titled, .closable, .resizable, .utilityWindow, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.title = title.isEmpty ? "StageDock Live PiP" : "PiP — \(title)"
            panel.level = .floating
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.isFloatingPanel = true
            panel.hidesOnDeactivate = false

            let hostView = NSView(frame: NSRect(origin: .zero, size: frame.size))
            hostView.layer = displayLayer
            hostView.wantsLayer = true
            panel.contentView = hostView
            self.panel = panel
            super.init()
            panel.delegate = self
        }

        func startStream() async {
            guard PermissionChecker.isScreenRecordingGranted(),
                  let content = try? await SCShareableContent.current,
                  let targetWindow = content.windows.first(where: { $0.windowID == windowID })
            else {
                panel.close()
                return
            }

            let scale = Self.backingScale(for: targetWindow.frame)
            let filter = SCContentFilter(desktopIndependentWindow: targetWindow)
            let config = SCStreamConfiguration()
            config.width = max(320, Int(round(targetWindow.frame.width * scale)))
            config.height = max(180, Int(round(targetWindow.frame.height * scale)))
            config.minimumFrameInterval = CMTime(value: 1, timescale: 24)
            config.showsCursor = true

            let relay = PiPFrameRelay { [weak self] cgImage in
                Task { @MainActor [weak self] in
                    self?.displayLayer.contents = cgImage
                }
            }
            self.relay = relay

            let stream = SCStream(filter: filter, configuration: config, delegate: nil)
            do {
                try stream.addStreamOutput(relay, type: .screen, sampleHandlerQueue: .global(qos: .userInteractive))
                try await stream.startCapture()
                self.stream = stream
            } catch {
                self.stream = nil
                self.relay = nil
                panel.close()
            }
        }

        private static func backingScale(for axFrame: CGRect) -> CGFloat {
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            let appKitFrame = DisplayGeometry.appKitRect(fromAX: axFrame, primaryScreenHeight: primaryHeight)
            let center = CGPoint(x: appKitFrame.midX, y: appKitFrame.midY)
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) {
                return max(1.0, screen.backingScaleFactor)
            }
            return max(1.0, NSScreen.main?.backingScaleFactor ?? 2.0)
        }

        func stopStream() {
            guard let activeStream = stream else { return }
            self.stream = nil
            self.relay = nil
            Task {
                try? await activeStream.stopCapture()
            }
        }

        nonisolated func windowWillClose(_ notification: Notification) {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.stopStream()
                self.onClose?(self.windowID)
            }
        }
    }

    private var sessions: [CGWindowID: PiPSession] = [:]

    public init() {}

    public func open(windowID: CGWindowID, title: String, fadeSourceWindow: Bool = false, onClose: @escaping (CGWindowID) -> Void) {
        if let existing = sessions[windowID] {
            existing.panel.orderFrontRegardless()
            return
        }

        let session = PiPSession(windowID: windowID, title: title, fadeSourceWindow: fadeSourceWindow) { [weak self] closedID in
            self?.sessions.removeValue(forKey: closedID)
            self?.alphaController?.restore(windowID: closedID)
            onClose(closedID)
        }
        sessions[windowID] = session
        session.panel.orderFrontRegardless()
        if fadeSourceWindow {
            alphaController?.fadeSourceWindow(windowID)
        }
        Task { @MainActor in
            await session.startStream()
        }
    }

    public func close(windowID: CGWindowID) {
        guard let session = sessions.removeValue(forKey: windowID) else { return }
        session.stopStream()
        alphaController?.restore(windowID: windowID)
        session.panel.close()
    }

    public func closeAll() {
        for id in Array(sessions.keys) {
            close(windowID: id)
        }
        alphaController?.restoreAll()
    }
}
