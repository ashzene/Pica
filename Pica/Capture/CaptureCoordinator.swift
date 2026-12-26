import AppKit
@preconcurrency import ScreenCaptureKit
import SwiftUI

extension NSScreen {
    var screenID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    static var underPointer: NSScreen? {
        screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? main
    }
}

enum CaptureError: LocalizedError {
    case displayUnavailable
    case startTimedOut
    case badScale
    case windowUnavailable
    case windowTooLarge
    case windowSizeChanged
    var errorDescription: String? {
        switch self {
        case .displayUnavailable: "The selected display is no longer available."
        case .startTimedOut: "Screen capture didn’t respond. Start measuring again."
        case .windowUnavailable: "Select one window to measure it live."
        case .windowSizeChanged: "The window changed size. Select it again to measure on the new pixel grid."
        case .windowTooLarge: "The window must fit on a display at its original scale. Make it smaller or use Freeze Screen."
        case .badScale: "macOS did not provide a reliable scale for this image. Try another capture or import a screenshot."
        }
    }
}

enum ScreenImage {
    static func dimensions(points: CGSize, scale: CGFloat) throws -> (width: Int, height: Int) {
        guard points.width.isFinite, points.height.isFinite, points.width > 0, points.height > 0,
              scale.isFinite, scale > 0, points.width * scale <= 65536, points.height * scale <= 65536
        else { throw CaptureError.badScale }
        let w = Int((points.width * scale).rounded())
        let h = Int((points.height * scale).rounded())
        try Raster.checkSize(width: w, height: h)
        return (w, h)
    }

    /// Exactly one frame. No SCStream, audio capture, file URL or network request.
    static func take(_ filter: SCContentFilter, expectedSize: CGSize? = nil,
                     expectedScale: CGFloat? = nil) async throws -> Picture {
        let scale = CGFloat(filter.pointPixelScale)
        let dimensions = try dimensions(points: filter.contentRect.size, scale: scale)
        if let expectedSize, let expectedScale {
            guard abs(expectedSize.width - filter.contentRect.width) < 0.01,
                  abs(expectedSize.height - filter.contentRect.height) < 0.01,
                  abs(scale - expectedScale) < 0.001 else { throw PictureError.differentScale }
        }
        let config = SCStreamConfiguration()
        config.width = dimensions.width
        config.height = dimensions.height
        config.showsCursor = false
        config.scalesToFit = false
        config.ignoreShadowsSingleWindow = true
        config.captureResolution = .best
        config.captureDynamicRange = .SDR
        config.colorSpaceName = CGColorSpace.sRGB
        let raw = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        guard raw.width == dimensions.width, raw.height == dimensions.height else { throw PictureError.differentScale }
        return Picture(name: filter.style == .window ? "Window" : "Display", raster: try Raster(raw), kind: .capture,
                       calibration: Calibration(pixelsPerPoint: scale), scaleHint: "From ScreenCaptureKit")
    }

    static func display(id: CGDirectDisplayID, size: CGSize, scale: CGFloat) async throws -> Picture {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CaptureError.displayUnavailable
        }
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        filter.includeMenuBar = true
        return try await take(filter, expectedSize: size, expectedScale: scale)
    }
}

@MainActor
final class CaptureCoordinator: NSObject, SCContentSharingPickerObserver {
    private unowned let model: RulerModel
    private(set) var panel: RulerPanel?
    private var previous: NSRunningApplication?
    private var previousSource: UUID?
    private var previousLine: Int?
    private var previousEnd = Segment.End.end
    private var previousUnit = RulerUnit.point
    private var wasPractice = true
    private var takenID: UUID?
    private var observedScreenID: CGDirectDisplayID?
    private var observedFrame: CGRect = .zero
    private var observedScale: CGFloat = 1
    private enum PickerState { case still, liveWindow, sharingWindow }
    private var pickerState: PickerState?
    private weak var windowBehindPicker: NSWindow?
    private var captureTask: Task<Void, Never>?

    init(model: RulerModel) {
        self.model = model
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(deactivated),
            name: NSApplication.didResignActiveNotification, object: nil)
    }

    func begin() {
        guard model.ready else { return }
        guard CGPreflightScreenCaptureAccess() else {
            model.show(.screenAccess)
            return
        }
        rememberContext()
        model.isCapturing = true
        let delay = model.delay
        model.waitingForTimer = delay > 0
        captureTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                self.model.waitingForTimer = false
                self.captureTask = nil
            }
            do {
                // Let menu tracking finish. Resolve the display *after* the optional timer.
                try await Task.sleep(for: .milliseconds(125 + delay * 1000))
                self.model.waitingForTimer = false
                guard let screen = NSScreen.underPointer, let id = screen.screenID else { throw CaptureError.displayUnavailable }
                // NSScreen is a live object. Keep values, not a second reference to it.
                let frame = screen.frame
                let scale = screen.backingScaleFactor
                let picture = try await ScreenImage.display(id: id, size: frame.size, scale: scale)
                try Task.checkCancellation()
                guard let now = NSScreen.screens.first(where: { $0.screenID == id }),
                      now.frame == frame, now.backingScaleFactor == scale else {
                    throw PictureError.differentScale
                }
                self.present(picture, screen: now)
            } catch is CancellationError {
                self.model.isCapturing = false
            } catch { self.failed(error) }
        }
    }

    func cancelPending() { captureTask?.cancel() }

    func enableQuickCapture() {
        if CGRequestScreenCaptureAccess() || CGPreflightScreenCaptureAccess() {
            begin()
        } else {
            model.notice = Notice(title: model.text("Quick Capture is off"),
                                  message: model.text("Allow this copy of Pica in System Settings → Privacy & Security → Screen & System Audio Recording."))
        }
    }

    func choose() { presentPicker(.still) }
    func chooseLiveWindow() { presentPicker(.liveWindow) }

    private func presentPicker(_ state: PickerState) {
        guard pickerState == nil, model.ready else { return }
        if state == .still { rememberContext() }
        pickerState = state
        model.isCapturing = true
        let picker = SCContentSharingPicker.shared
        var options = SCContentSharingPickerConfiguration()
        if state == .liveWindow {
            // Even an excluded floating window can cover the macOS Share
            // button. Order it out until the picker finishes or is canceled.
            if let window = model.mainWindow, window.isVisible, !window.isMiniaturized,
               !window.styleMask.contains(.fullScreen) {
                windowBehindPicker = window
                window.orderOut(nil)
            }
            options.allowedPickerModes = [.singleWindow]
            if let id = Bundle.main.bundleIdentifier { options.excludedBundleIDs = [id] }
        } else {
            options.allowedPickerModes = [.singleWindow, .singleDisplay]
        }
        options.allowsChangingSelectedContent = false
        picker.defaultConfiguration = options
        picker.add(self)
        picker.isActive = true
        if state == .liveWindow { picker.present(using: .window) }
        else { picker.present() }
    }

    func endLiveWindow() {
        if pickerState == .sharingWindow { endPicker() }
    }

    private func endPicker() {
        guard pickerState != nil else { return }
        pickerState = nil
        SCContentSharingPicker.shared.remove(self)
        SCContentSharingPicker.shared.isActive = false
        windowBehindPicker?.orderFront(nil)
        windowBehindPicker = nil
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor [weak self] in
            guard let self, self.pickerState != nil, self.pickerState != .sharingWindow else { return }
            self.endPicker()
            self.model.isCapturing = false
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.pickerState != nil, self.pickerState != .sharingWindow else { return }
            self.failed(error)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                                          for stream: SCStream?) {
        Task { @MainActor [weak self] in
            guard let self, let state = self.pickerState, state != .sharingWindow else { return }
            do {
                if state == .liveWindow {
                    self.pickerState = .sharingWindow
                    self.model.isCapturing = false
                    try self.model.liveControl.beginWindow(filter)
                    self.windowBehindPicker = nil  // beginWindow brought the meter back.
                    return
                }
                var displayID: CGDirectDisplayID?
                if #available(macOS 15.2, *), filter.style == .display {
                    displayID = filter.includedDisplays.first?.displayID
                }
                let capture = try await ScreenImage.take(filter)
                self.fromPicker(capture, id: displayID)
            } catch { self.failed(error) }
        }
    }

    private func fromPicker(_ picture: Picture, id: CGDirectDisplayID?) {
        guard pickerState == .still else { return }
        endPicker()
        let matching = NSScreen.screens.first { screen in
            guard let id, screen.screenID == id else { return false }
            let scale = screen.backingScaleFactor
            return CGFloat(picture.raster.width) == screen.frame.width * scale &&
                CGFloat(picture.raster.height) == screen.frame.height * scale &&
                scale == picture.calibration.pixelsPerPoint
        }
        present(picture, screen: matching)
    }

    private func failed(_ error: Error) {
        endPicker()
        model.isCapturing = false
        model.showMain()
        model.notice = Notice(title: model.text("Couldn’t capture this image"),
                              message: model.text.errorMessage(error) + "\n\n" + model.text("Try the system picker, or open a screenshot with Command-O."))
    }

    private func rememberContext() {
        let app = NSWorkspace.shared.frontmostApplication
        previous = app?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? nil : app
        previousSource = model.personal?.currentID
        previousLine = model.personal?.selected?.id
        previousEnd = model.personal?.activeEnd ?? .end
        previousUnit = model.unit
        wasPractice = model.isPractice
        takenID = nil
    }

    private func present(_ picture: Picture, screen: NSScreen?) {
        model.isCapturing = false
        guard model.accept(picture) else { return }
        if let screen {
            takenID = picture.id
            presentOverlay(on: screen)
        } else {
            model.showMeter(false)
            model.showMain()
        }
    }

    func expandCurrent() {
        guard model.ready, let screen = model.mainWindow?.screen ?? NSScreen.underPointer else { return }
        rememberContext()
        presentOverlay(on: screen)
    }

    func presentOverlay(on screen: NSScreen) {
        guard panel == nil else { return }
        model.barAtTop = false
        model.meter.tracking = nil
        model.inOverlay = true
        observedScreenID = screen.screenID
        observedFrame = screen.frame
        observedScale = screen.backingScaleFactor
        let panel = RulerPanel(contentRect: screen.frame, styleMask: [.borderless],
                               backing: .buffered, defer: false, screen: screen)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false
        panel.hasShadow = false
        panel.isOpaque = true
        panel.hidesOnDeactivate = false
        panel.contentView = NSHostingView(rootView: ScreenRuler(model: model))
        panel.setFrame(screen.frame, display: true)
        self.panel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        if let canvas = model.fullCanvas { panel.makeFirstResponder(canvas) }
    }

    func finish() {
        guard panel != nil else { return }
        tearDown()
        model.showMain()
        previous = nil
    }

    /// Escape returns to the app underneath. An unused capture is immediately discarded.
    func dismiss() {
        guard panel != nil else { return }
        if let takenID, model.personal?.currentID == takenID, model.board.visible.isEmpty {
            model.closePicture()
            if let previousSource {
                model.personal?.show(previousSource)
                model.personal?.select(previousLine, end: previousEnd)
            }
            model.isPractice = wasPractice || model.personal == nil
            model.unit = previousUnit
        }
        tearDown()
        if let previous { previous.activate(options: []) }
        else { model.showMain() }
        previous = nil
    }

    private func tearDown() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel?.close()
        panel = nil
        model.meter.tracking = nil
        model.inOverlay = false
        model.fullCanvas = nil
        takenID = nil
    }

    @objc private func screenChanged() {
        guard panel != nil else { return }
        if !NSScreen.screens.contains(where: {
            $0.screenID == observedScreenID && $0.frame == observedFrame && $0.backingScaleFactor == observedScale
        }) { finish() }
    }

    @objc private func deactivated() {
        if panel != nil { tearDown() }
    }
}

final class RulerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) {
        if let canvas = firstResponder as? RulerCanvas {
            if !canvas.cancelInteraction() { canvas.model.capture.dismiss() }
        } else { super.cancelOperation(sender) }
    }
}
