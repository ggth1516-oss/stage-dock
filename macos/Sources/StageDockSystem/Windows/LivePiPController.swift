import AppKit
import CoreMedia
import Foundation
import MacSystemKit
import QuartzCore
@preconcurrency import ScreenCaptureKit

/// Floating Live PiP `NSPanel` mirroring a single target window via `ScreenCaptureKit`.
/// Streams are started strictly on-demand and stopped immediately when closed.
@MainActor
public final class LivePiPController {
    private final class PiPFrameRelay: NSObject, SCStreamOutput {
        private let ciContext = CIContext()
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
            guard let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
            onFrame(cgImage)
        }
    }

    @MainActor
    private final class PiPSession: NSObject, NSWindowDelegate {
        let windowID: CGWindowID
        let panel: NSPanel
        let displayLayer: CALayer
        var stream: SCStream?
        var relay: PiPFrameRelay?
        var onClose: ((CGWindowID) -> Void)?

        init(windowID: CGWindowID, title: String, onClose: @escaping (CGWindowID) -> Void) {
            self.windowID = windowID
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
            hostView.wantsLayer = true
            hostView.layer = displayLayer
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
                return
            }

            let filter = SCContentFilter(desktopIndependentWindow: targetWindow)
            let config = SCStreamConfiguration()
            config.width = max(320, Int(targetWindow.frame.width))
            config.height = max(180, Int(targetWindow.frame.height))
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
            }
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

    public func open(windowID: CGWindowID, title: String, onClose: @escaping (CGWindowID) -> Void) {
        if let existing = sessions[windowID] {
            existing.panel.orderFrontRegardless()
            return
        }

        let session = PiPSession(windowID: windowID, title: title) { [weak self] closedID in
            self?.sessions.removeValue(forKey: closedID)
            onClose(closedID)
        }
        sessions[windowID] = session
        session.panel.orderFrontRegardless()
        Task { @MainActor in
            await session.startStream()
        }
    }

    public func close(windowID: CGWindowID) {
        guard let session = sessions.removeValue(forKey: windowID) else { return }
        session.stopStream()
        session.panel.close()
    }

    public func closeAll() {
        for id in Array(sessions.keys) {
            close(windowID: id)
        }
    }
}
