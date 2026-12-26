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
    struct Channel {
        let begin: (@escaping @Sendable (Error?) -> Void) -> Void
        let stop: @MainActor () -> Void
    }
    private let channel: Channel
    private let output: LiveOutput
    private let startTimeout: Duration
    private var pending: CheckedContinuation<Void, Error>?
    private enum Phase { case ready, starting, running, stopped }
    private var phase = Phase.ready
    var screen: LiveScreen { output.screen }

    init(screen: LiveScreen, startTimeout: Duration = .seconds(5),
         connect: (any SCStreamOutput & SCStreamDelegate) throws -> Channel) throws {
        output = LiveOutput(screen: screen)
        self.startTimeout = startTimeout
        channel = try connect(output)
    }

    convenience init(filter: SCContentFilter, screen: LiveScreen) throws {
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
        try self.init(screen: screen) { output in
            let stream = SCStream(filter: filter, configuration: config, delegate: output)
            let queue = DispatchQueue(label: "Pica.live.screen.\(screen.id)", qos: .userInteractive)
            try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: queue)
            return Channel(begin: { stream.startCapture(completionHandler: $0) },
                           stop: { [weak stream] in stream?.stopCapture { _ in } })
        }
    }

    func start() async throws {
        guard phase == .ready else { throw CancellationError() }
        try Task.checkCancellation()
        phase = .starting
        // If the capture service disconnects it can drop the reply, before
        // the coordinator even reaches the deadline for the first frame.
        let deadline = Task { [weak self, startTimeout] in
            do { try await Task.sleep(for: startTimeout) } catch { return }
            if self?.phase == .starting { self?.end(CaptureError.startTimedOut) }
        }
        defer { deadline.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { reply in
                pending = reply
                channel.begin { [weak self, stop = channel.stop] error in
                    Task { @MainActor in
                        guard let self, self.phase != .stopped else {
                            // A stop sent while starting may have arrived too early.
                            if error == nil { stop() }
                            return
                        }
                        self.completeStart(error)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.stop() }
        }
        guard phase == .running, !Task.isCancelled else {
            stop()
            throw CancellationError()
        }
    }

    private func completeStart(_ error: Error?) {
        guard let waiting = pending else { return }
        pending = nil
        if let error {
            phase = .stopped
            output.close()
            waiting.resume(throwing: error)
        } else {
            phase = .running
            waiting.resume()
        }
    }

    func latest() throws -> LiveFrame? { try output.latest() }

    func stop() { end(CancellationError()) }

    private func end(_ reason: Error) {
        guard phase != .stopped else { return }
        let requested = phase != .ready
        phase = .stopped
        output.close()
        pending?.resume(throwing: reason)
        pending = nil
        if requested { channel.stop() }
    }
}
