import Foundation
@preconcurrency import ScreenCaptureKit

/// Keep a single complete frame. A stationary desktop can send many idle
/// samples without a surface. Never replace the good sample with one of those.
private final class LiveOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let screen: LiveScreen
    private let lock = NSLock()
    private var frame: LiveFrame?
    private var failure: Error?
    private var closed = false

    init(screen: LiveScreen) { self.screen = screen }

    func latest() throws -> LiveFrame? {
        try lock.withLock {
            if let failure { throw failure }
            return frame
        }
    }

    func close(_ error: Error? = nil) {
        lock.withLock {
            if error == nil || !closed { failure = error }
            closed = true
            frame = nil
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { close(error) }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sample.isValid,
              let info = (CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                  as? [[SCStreamFrameInfo: Any]])?.first,
              let raw = info[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else { return }
        switch status {
        case .idle: return
        case .stopped, .blank, .suspended:
            close(CaptureError.displayUnavailable)
            return
        case .started, .complete:
            guard let buffer = sample.imageBuffer else { return }
            do {
                if let factor = info[.scaleFactor] as? NSNumber,
                   abs(CGFloat(factor.doubleValue) - screen.scale) > 0.001 { throw PictureError.differentScale }
                if let content = info[.contentScale] as? NSNumber,
                   abs(content.doubleValue - 1) > 0.001 { throw PictureError.differentScale }
                if screen.isWindow {
                    // ScreenCaptureKit can keep the original buffer width after a
                    // resize and pad it. Pixel-buffer dimensions alone are insufficient.
                    guard let raw = info[.contentRect] as? [String: Any],
                          let content = CGRect(dictionaryRepresentation: raw as CFDictionary),
                          content == CGRect(origin: .zero, size: screen.frame.size) else {
                        throw CaptureError.windowSizeChanged
                    }
                    if let raw = info[.screenRect] as? [String: Any],
                       let bounds = CGRect(dictionaryRepresentation: raw as CFDictionary),
                       bounds.size != screen.frame.size { throw CaptureError.windowSizeChanged }
                }
                let next = try LiveFrame(buffer, on: screen)
                lock.withLock { if !closed { frame = next } }
            } catch { close(error) }
        @unknown default: return
        }
    }
}

@MainActor
final class LiveFeed {
    private let stream: SCStream
    private let output: LiveOutput
    private enum Phase { case ready, starting, running, stopped }
    private var phase = Phase.ready
    var screen: LiveScreen { output.screen }

    init(filter: SCContentFilter, screen: LiveScreen) throws {
        guard filter.contentRect.size == screen.frame.size,
              abs(CGFloat(filter.pointPixelScale) - screen.scale) < 0.001 else { throw PictureError.differentScale }
        let config = SCStreamConfiguration()
        config.width = Int(screen.pixels.width)
        config.height = Int(screen.pixels.height)
        config.showsCursor = false
        config.capturesAudio = false
        config.captureMicrophone = false
        config.scalesToFit = false
        config.captureResolution = .best
        config.captureDynamicRange = .SDR
        config.ignoreShadowsSingleWindow = true
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.colorSpaceName = CGColorSpace.sRGB
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.queueDepth = 3
        output = LiveOutput(screen: screen)
        stream = SCStream(filter: filter, configuration: config, delegate: output)
        let queue = DispatchQueue(label: "Pica.live.screen.\(screen.id)", qos: .userInteractive)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: queue)
    }

    func start() async throws {
        guard phase == .ready else { throw CancellationError() }
        phase = .starting
        do {
            try await stream.startCapture()
        } catch {
            phase = .stopped
            output.close()
            throw error
        }
        // stop() can run during the await. Only the successful start owns
        // the matching stop until the stream is handed to the coordinator.
        if phase == .stopped || Task.isCancelled {
            phase = .stopped
            output.close()
            try? await stream.stopCapture()
            throw CancellationError()
        }
        phase = .running
    }

    func latest() throws -> LiveFrame? { try output.latest() }

    func stop() {
        guard phase != .stopped else { return }
        let wasRunning = phase == .running
        phase = .stopped
        output.close()
        if wasRunning { stream.stopCapture { _ in } }
    }
}
