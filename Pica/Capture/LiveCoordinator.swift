import AppKit
@preconcurrency import ScreenCaptureKit

/// Owns the temporary desktop windows. Outside an explicit session there are
/// no panels, input monitors, capture streams or refresh timers.
@MainActor
final class LiveCoordinator: NSObject {
    private unowned let model: RulerModel
    private weak var preferencesWindow: NSWindow?
    private var panels: [LivePanel] = []
    private var feeds: [LiveFeed] = []
    private var displayLayout: [LiveScreen] = []
    typealias OutlineSource = @MainActor ([LiveScreen]) -> [CGDirectDisplayID: WindowOutlines]
    private var readOutlines: OutlineSource?
    private var nextOutlineRead: TimeInterval = 0
    private var startup: Task<Void, Never>?
    private var timer: Timer?
    private var popupTimer: Task<Void, Never>?
    private var wasPassingClicks = false
    var findPopup: @MainActor ([LiveScreen]) -> StatusPopover? = StatusPopover.display
    private var overMeter = false
    private var keys: Any?
    private var savedUnit: RulerUnit?
    private var temporaryPlacement: (before: CGRect, automatic: CGRect)?
    private var lastPoint: CGPoint?
    private weak var lastFrame: LiveFrame?
    private var lastFlags: NSEvent.ModifierFlags = []

    init(model: RulerModel) {
        self.model = model
        super.init()
    }

    func attachSettings(_ window: NSWindow) {
        preferencesWindow = window
        if model.live != nil {
            window.level = NSWindow.Level(rawValue: LivePanel.meterLevel.rawValue + 1)
        }
    }

    func toggle() {
        guard let session = model.live else { begin(); return }
        guard session.isDesktop, !session.isStarting else { finish(); return }
        if session.passesClicks, session.popupCountdown == nil,
           let saved = session.meterPopup ?? captureStatusPopup() {
            freeze(saved.image, on: saved.screen, outlines: saved.outlines)
            return
        }
        cancelPopupTimer()
        setClickThrough(!session.passesClicks)
    }

    /// A click that closes an external status popup can reach the other app
    /// before our button action. Keep one frame as the pointer enters Pica.
    /// It is never shown over another app's clickable controls.
    private func captureStatusPopup() -> StatusPopover.Snapshot? {
        guard let popup = findPopup(feeds.map(\.screen)),
              let feed = feeds.first(where: { $0.screen == popup.screen }),
              let image = try? feed.latest()?.snapshot() else { return nil }
        return StatusPopover.Snapshot(popup, image: image)
    }

    func trackMeter(_ inside: Bool) {
        guard inside != overMeter else { return }
        let previous = model.live?.meterPopup != nil
        overMeter = inside
        model.live?.meterPopup = inside ? captureStatusPopup() : nil
        if previous || model.live?.meterPopup != nil { draw() }
    }

    func meterMouseDown() {
        guard let session = model.live, session.passesClicks, session.popupCountdown == nil else { return }
        trackMeter(true)
    }

    func popupPreview(on screen: LiveScreen) -> Raster? {
        guard let popup = model.live?.meterPopup, popup.screen == screen else { return nil }
        return popup.image
    }

    /// Switching input ownership must not replace the capture or its geometry.
    /// Only the drawing panels change hit testing. The meter stays interactive.
    private func setClickThrough(_ enabled: Bool) {
        guard let session = model.live, session.isDesktop, enabled != session.passesClicks else { return }
        trackMeter(false)
        session.allowClicksThrough(enabled)
        for panel in panels {
            panel.ignoresMouseEvents = enabled
            if enabled {
                panel.outlineFrame = nil
                panel.updateOutlines(nil)
            }
        }
        nextOutlineRead = 0
        if !enabled, !panels.isEmpty {
            // A hotkey can resume while a status popover belongs to another
            // app. Let the nonactivating panel receive input without switching apps.
            let panel = panels.first { $0.source.contains(NSEvent.mouseLocation) } ?? panels[0]
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(panel.contentView)
            model.mainWindow?.orderFrontRegardless()
        }
        refresh()
        tick()
    }

    private func mayBegin() -> Bool {
        guard model.ready else { return false }
        guard model.workCanvas?.anchor == nil else {
            model.announce(model.text("Finish the line or press Esc first."), symbol: "ruler")
            return false
        }
        guard model.mainWindow?.styleMask.contains(.fullScreen) != true else {
            model.announce(model.text("Exit full screen to switch views."), symbol: "rectangle.compress.vertical")
            return false
        }
        return true
    }

    func tryStudy() {
        guard mayBegin() else { return }
        model.showMeter(true)
        model.showMain()
        startSession(.study)
    }

    func begin() {
        guard mayBegin() else { return }
        model.showMeter(true)
        if model.mainWindow?.isVisible != true || model.mainWindow?.isMiniaturized == true {
            model.showMain()
        }
        model.meter.screen = .opening
        model.activateMeter(permission: .system) { startDesktop() }
    }

    func startDesktop() {
        guard mayBegin(), model.meter.compact else { return }
        start(outlines: WindowOutlines.desktop) {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
            // The ruler, its labels and the magnified pixels must never feed back
            // into either the preview or a measurement saved by the user.
            guard !own.isEmpty else { throw CaptureError.displayUnavailable }
            return try Self.currentDisplays().map { grid in
                guard let display = content.displays.first(where: { $0.displayID == grid.id })
                else { throw CaptureError.displayUnavailable }
                let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
                filter.includeMenuBar = true
                return try LiveFeed(filter: filter, screen: grid)
            }
        }
    }

    /// Use only the exact one-window filter supplied by macOS. Never
    /// enumerate applications or request access to the entire desktop here.
    func beginWindow(_ filter: SCContentFilter) throws {
        guard mayBegin() else { throw CaptureError.windowUnavailable }
        let grid = try WindowPlacement.grid(for: filter)
        let feed = try LiveFeed(filter: filter, screen: grid)
        model.showMeter(true)
        model.showMain()
        start { [feed] }
        model.live?.windowOnly = true
    }

    /// The content provider can also be a single, app-owned test window.
    /// Never intercept the first click before every source has a usable frame.
    func start(outlines: OutlineSource? = nil, _ makeFeeds: @escaping @MainActor () async throws -> [LiveFeed]) {
        guard model.ready else { return }
        readOutlines = outlines
        startSession(.desktop(makeFeeds))
    }

    private enum Input {
        case desktop(@MainActor () async throws -> [LiveFeed])
        case study
    }

    private func startSession(_ input: Input) {
        guard model.ready else { return }
        displayLayout = (try? Self.currentDisplays()) ?? []
        let session = LiveMeasurement(model: model)
        model.meter.tracking = nil
        model.toast = nil
        model.live = session
        if model.unit.isPhysical {
            savedUnit = model.unit
            model.unit = .point
        }
        listen()
        startup = Task { @MainActor [weak self, weak model] in
            do {
                try Task.checkCancellation()
                guard case let .desktop(makeFeeds) = input else {
                    // Let SwiftUI finish switching from the canvas to the meter.
                    for _ in 0..<90 {
                        try await Task.sleep(for: .milliseconds(16))
                        guard let self, let model, model.live === session else { return }
                        if let window = model.mainWindow, window.frame.width <= MeterState.width + 8 {
                            try self.presentStudy(session, meter: window)
                            return
                        }
                    }
                    throw CaptureError.displayUnavailable
                }
                let sources = try await makeFeeds()
                try Task.checkCancellation()
                guard let self, let model, model.live === session else { return }
                guard !sources.isEmpty else { throw CaptureError.displayUnavailable }
                self.feeds = sources
                for feed in sources {
                    try Task.checkCancellation()
                    try await feed.start()
                }
                for _ in 0..<240 {
                    try Task.checkCancellation()
                    if try sources.allSatisfy({ try $0.latest() != nil }), model.mainWindow != nil {
                        self.present(session)
                        return
                    }
                    try await Task.sleep(for: .milliseconds(16))
                }
                throw CaptureError.displayUnavailable
            } catch {
                // A stopped capture may finish after the meter has closed,
                // or after a newer start has replaced its session.
                guard !Task.isCancelled, let self, let model, model.live === session else { return }
                self.failed(error)
            }
        }
    }

    private func presentStudy(_ session: LiveMeasurement, meter: NSWindow) throws {
        guard let screen = meter.screen ?? NSScreen.main, let id = screen.screenID else {
            throw CaptureError.displayUnavailable
        }
        let layout = try StudyPlacement(in: screen.visibleFrame, meter: meter.frame.size,
                                        backingScale: screen.backingScaleFactor)
        let grid = try LiveScreen(id: id, frame: layout.study, scale: layout.scale)
        guard grid.pixels == model.practice.current.raster.size else { throw PictureError.differentScale }
        let original = meter.frame
        meter.setFrame(layout.meter, display: true)
        temporaryPlacement = (original, meter.frame)
        session.useStudy(on: grid)
        if model.unit.isPhysical { model.unit = .point }
        // Start the loupe on the lower inset. The first pointer move takes over.
        let divider = CGPoint(x: grid.frame.minX + SpacingStudy.panel.minX * SpacingStudy.density / grid.scale,
                              y: grid.frame.maxY - SpacingStudy.rules[1] * SpacingStudy.density / grid.scale)
        session.hoverStudy(at: divider, flags: [])
        present(session)
    }

    private func present(_ session: LiveMeasurement) {
        guard model.live === session, let window = model.mainWindow else { return }
        model.meter.setFloatingLevel(in: window, measuring: true)
        if let preferencesWindow { attachSettings(preferencesWindow) }
        let panelScreen = NSScreen.underPointer?.screenID
        if let study = session.studyScreen {
            panels = [LivePanel(study: study, session: session, owner: self)]
        } else {
            panels = feeds.map { LivePanel(feed: $0, session: session, owner: self) }
        }
        for panel in panels {
            panel.ignoresMouseEvents = session.passesClicks
            panel.orderFront(nil)
        }
        let current = panels.first { $0.source.id == panelScreen } ?? panels.first
        if !session.passesClicks {
            current?.makeKeyAndOrderFront(nil)
            current?.makeFirstResponder(current?.contentView)
        }
        window.orderFront(nil)
        session.isStarting = false
        let refresh = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer = refresh
        RunLoop.main.add(refresh, forMode: .common)
        tick()
    }

    /// A press can arrive before the next scheduled geometry refresh. Save
    /// the geometry with the underlying pixels for the full two-click gesture.
    func pinOutlines(on screen: LiveScreen) {
        guard let readOutlines, let session = model.live, !session.passesClicks,
              session.stillImage(on: screen) == nil, let panel = panels.first(where: { $0.source == screen })
        else { return }
        if let frame = try? panel.feed?.latest() {
            if panel.outlineFrame === frame { return }
            panel.outlineFrame = frame
        }
        panel.updateOutlines(readOutlines([screen])[screen.id])
    }

    private func redrawDetail(_ lens: LiveLens?) {
        guard let lens else { return }
        panels.first { $0.source == lens.screen }?.redrawDetail(lens)
    }

    /// Redraw only when the pointer, a modifier or the sampled frame changes.
    /// A stationary mouse still sees changes in the source app.
    private func tick() {
        guard let session = model.live else { return }
        do {
            let position = NSEvent.mouseLocation
            trackMeter(session.passesClicks && session.popupCountdown == nil && model.mainWindow?.isVisible == true &&
                       model.mainWindow?.frame.contains(position) == true)
            let flags = NSEvent.modifierFlags.intersection([.option, .control, .shift])
            var overSurface = false
            let now = ProcessInfo.processInfo.systemUptime
            let watch = readOutlines != nil && session.outlinesActive && now >= nextOutlineRead
            var changedScreens: [LivePanel] = []
            for panel in panels {
                let frame = try panel.feed?.latest()
                if let frame, panel.source.isWindow { try panel.updateWindowImage(frame) }
                if watch, let frame, panel.outlineFrame !== frame, session.stillImage(on: panel.source) == nil {
                    changedScreens.append(panel)
                    panel.outlineFrame = frame
                }
                guard frame != nil || session.studyScreen != nil, !session.dragging || session.choosingEnd,
                      NSMouseInRect(position, panel.source.frame, false) else { continue }
                if model.mainWindow?.frame.contains(position) == true { continue }
                if let preferencesWindow, preferencesWindow.isVisible,
                   preferencesWindow.frame.contains(position) { continue }
                if let library = model.library.window, library.isVisible,
                   library.level.rawValue > panel.level.rawValue,
                   library.frame.contains(position) { continue }
                overSurface = true
                let changed = lastFrame !== frame && session.stillImage(on: panel.source) == nil
                guard lastPoint != position || changed || lastFlags != flags else { continue }
                lastPoint = position
                lastFrame = frame
                lastFlags = flags
                if session.choosingEnd {
                    session.drag(to: position, flags: flags)
                    draw()
                    continue
                }
                let prior = session.lens?.source
                let priorDetail = session.edgeLens
                let old = session.highlighted
                let adjusting = session.adjustedLine != nil
                if let frame { try session.hover(at: position, frame: frame, flags: flags) }
                else { session.hoverStudy(at: position, flags: flags) }
                session.updateHighlight(at: position, on: panel.source, label: panel.hitLabel(at: position))
                let next = session.lens?.source
                let markerMoved = (prior?.hasSnap == true || next?.hasSnap == true) && prior != next
                if old != session.highlighted || markerMoved || session.hoveringGap ||
                    adjusting != (session.adjustedLine != nil) || session.pointerLoupe != nil { draw() }
                else {
                    redrawDetail(priorDetail)
                    redrawDetail(session.edgeLens)
                }
            }
            // One geometry query for all changed, unfrozen displays. Moving
            // the mouse on a stationary desktop needs only the lens crop.
            if !changedScreens.isEmpty, let readOutlines {
                let shapes = readOutlines(changedScreens.map(\.source))
                for panel in changedScreens { panel.updateOutlines(shapes[panel.source.id]) }
                nextOutlineRead = now + 0.125
            }
            if !session.dragging, !overSurface, session.pointer != nil {
                let visible = session.pointerLoupe != nil
                redrawDetail(session.edgeLens)
                session.leaveSurface()
                lastPoint = nil
                if visible { draw() }
            }
        } catch { failed(error) }
    }

    func refresh() {
        lastPoint = nil
        draw()
    }

    func draw() { for panel in panels { panel.contentView?.needsDisplay = true } }

    /// Let the user open a menu without a mouse event from the ruler
    /// dismissing it. Nothing is added to the workspace until a line is drawn.
    func togglePopupTimer(step: Duration = .seconds(1)) {
        guard let session = model.live, session.isDesktop, !session.isStarting, !session.previewing else { return }
        if session.isHoldingImage { toggleHold(); return }
        if session.popupCountdown != nil {
            cancelPopupTimer()
            setClickThrough(wasPassingClicks)
            return
        }
        wasPassingClicks = session.passesClicks
        trackMeter(false)
        session.popupCountdown = 3
        setClickThrough(true)
        popupTimer = Task { @MainActor [weak self, weak session] in
            for second in [3, 2, 1] {
                guard !Task.isCancelled, let session, self?.model.live === session else { return }
                session.popupCountdown = second
                do { try await Task.sleep(for: step) } catch { return }
            }
            guard !Task.isCancelled, let self, let session, self.model.live === session else { return }
            self.popupTimer = nil
            session.popupCountdown = nil
            self.freezePopup()
        }
    }

    private func cancelPopupTimer() {
        popupTimer?.cancel()
        popupTimer = nil
        model.live?.popupCountdown = nil
    }

    /// Take a snapshot before switching input ownership. A transient menu
    /// can vanish as soon as its app gives up keyboard focus.
    func freezePopup() {
        guard let session = model.live, session.isDesktop, !session.isStarting, !session.previewing else { return }
        cancelPopupTimer()
        if session.isHoldingImage { toggleHold(); return }
        if let popup = session.meterPopup { freeze(popup.image, on: popup.screen, outlines: popup.outlines); return }
        let pointer = NSEvent.mouseLocation
        let focused = panels.first { NSMouseInRect(pointer, $0.source.frame, false) }
        guard let panel = focused ?? (panels.count == 1 ? panels.first : nil) else { return }
        do {
            guard let raster = try panel.feed?.latest()?.snapshot() else {
                model.announce(model.text("No screen image yet. Try again."), symbol: "exclamationmark.triangle")
                return
            }
            freeze(raster, on: panel.source)
        } catch { failed(error) }
    }

    private func freeze(_ image: Raster, on screen: LiveScreen, outlines: WindowOutlines? = nil) {
        let shapes = outlines ?? readOutlines?([screen])[screen.id]
        setClickThrough(false)
        if let shapes { panels.first { $0.source == screen }?.updateOutlines(shapes) }
        model.live?.hold(image, on: screen)
        refresh()
        tick()
    }

    /// Keep monitoring stream errors while an image is held. If the user
    /// stops sharing or the window changes size, the session still ends.
    func toggleHold() {
        guard let session = model.live, session.canHoldImage else { return }
        if session.isHoldingImage {
            // The live source may already be idle on a newer frame. Never
            // leave a dismissed popup's geometry on top of that frame.
            for panel in panels where session.isDesktop && session.stillImage(on: panel.source) != nil {
                panel.outlineFrame = nil
                panel.updateOutlines(nil)
            }
            nextOutlineRead = 0
            session.resumeImage()
        } else {
            let position = NSEvent.mouseLocation
            let active = panels.first { $0.source == session.activeScreen }
            guard let panel = active ?? panels.first(where: { $0.source.contains(position) }) ?? panels.first else { return }
            do {
                guard let image = try panel.windowRaster ?? panel.feed?.latest()?.snapshot() else { return }
                pinOutlines(on: panel.source)
                session.hold(image, on: panel.source)
            } catch { failed(error); return }
        }
        refresh()
        tick()
    }

    func continueLine(from id: Int? = nil) {
        guard let session = model.live, !session.previewing, !session.passesClicks else { return }
        do {
            let started = try session.continueFromEnd(of: id) { screen in
                guard let panel = panels.first(where: { $0.source == screen }) else { return nil }
                pinOutlines(on: screen)
                return try panel.windowRaster ?? panel.feed?.latest()?.snapshot()
            }
            if started { refresh() }
            else { model.announce(model.text("Measure a line first."), symbol: "ruler") }
        } catch { failed(error) }
    }

    func requestSaveScreen() {
        if model.canSaveScreen { saveScreen() }
        else if !model.isSaving {
            model.announce(model.text(model.live?.previewing == true ?
                "Finish the line before saving." : "Measure a line first."), symbol: "info.circle")
        }
    }

    func saveScreen() {
        guard model.canSaveScreen, let session = model.live,
              let screen = session.screenToSave(at: NSEvent.mouseLocation),
              let feed = feeds.first(where: { $0.screen == screen }) else { return }
        do {
            guard let frame = try session.stillImage(on: screen) ?? popupPreview(on: screen) ?? feed.latest()?.snapshot() else {
                model.announce(model.text("No screen image yet. Try again."), symbol: "exclamationmark.triangle")
                return
            }
            let shot = try MarkedScreen(session, screen: screen, frame: frame)
            model.writeScreen(shot)
        } catch {
            model.announce(model.text.libraryError(error), symbol: "exclamationmark.triangle", duration: .seconds(5))
        }
    }

    func moveMeter() {
        guard let window = model.mainWindow,
              let area = (NSScreen.underPointer ?? window.screen)?.visibleFrame else { return }
        let x = window.frame.midX < area.midX ? area.maxX - window.frame.width - 16 : area.minX + 16
        let y = NSEvent.mouseLocation.y < area.midY ? area.maxY - 16 : area.minY + window.frame.height + 16
        let next = MeterState.placed(size: window.frame.size, topLeft: CGPoint(x: x, y: y), inside: area)
        window.setFrame(next, display: true)
        refresh()
    }

    func failed(_ error: Error) {
        guard model.live != nil else { return }
        finish()
        let cause = error as NSError
        if cause.domain == SCStreamErrorDomain, cause.code == SCStreamError.Code.userStopped.rawValue { return }
        model.showMain()
        model.notice = Notice(title: model.text("Live measurement stopped"), message: model.text.errorMessage(error))
    }

    func finish() {
        cancelPopupTimer()
        trackMeter(false)
        guard let session = model.live else { return }
        startup?.cancel()
        startup = nil
        timer?.invalidate()
        timer = nil
        if let keys { NSEvent.removeMonitor(keys) }
        keys = nil
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for panel in panels {
            panel.ignoresMouseEvents = true
            panel.orderOut(nil)
            panel.contentView = nil
            panel.close()
        }
        panels.removeAll()
        for feed in feeds { feed.stop() }
        feeds.removeAll()
        readOutlines = nil
        nextOutlineRead = 0
        displayLayout.removeAll()
        if session.windowOnly { model.capture.endLiveWindow() }
        lastPoint = nil
        lastFrame = nil
        if let pair = temporaryPlacement, let window = model.mainWindow, window.frame == pair.automatic,
           NSScreen.screens.contains(where: { $0.visibleFrame.contains(pair.before) }) {
            window.setFrame(pair.before, display: true)
        }
        temporaryPlacement = nil
        if let savedUnit, !session.hasMeasurements, model.unit == .point { model.unit = savedUnit }
        savedUnit = nil
        preferencesWindow?.level = .normal
        session.end()
        model.live = nil
        if let window = model.mainWindow { model.meter.present(in: window, restore: false) }
    }

    private func listen() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(switchApplications),
                           name: NSApplication.didResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(displaysChanged),
                           name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSApplication.willHideNotification, NSApplication.willTerminateNotification] {
            center.addObserver(self, selector: #selector(stop), name: name, object: nil)
        }
        for name in [NSWindow.willCloseNotification, NSWindow.willMiniaturizeNotification,
                     NSWindow.willEnterFullScreenNotification] {
            center.addObserver(self, selector: #selector(closing(_:)), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(switchApplications),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(stop), name: name, object: nil)
        }
        keys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            let consumed = MainActor.assumeIsolated { self?.handle(event) == true }
            return consumed ? nil : event
        }
    }

    @objc private func stop() { finish() }

    static func currentDisplays() throws -> [LiveScreen] {
        try NSScreen.screens.map { screen in
            guard let id = screen.screenID else { throw CaptureError.displayUnavailable }
            return try LiveScreen(id: id, frame: screen.frame, scale: screen.backingScaleFactor)
        }
    }

    @objc private func displaysChanged() {
        checkDisplays((try? Self.currentDisplays()) ?? [])
    }

    /// The Dock and menu bar can change the usable area before a stream has
    /// even returned its first frame. Compare the actual desktop grids from
    /// launch, independent of the number or bounds of capture sources.
    func checkDisplays(_ current: [LiveScreen]) {
        guard let session = model.live else { return }
        guard !current.isEmpty, current.count == displayLayout.count,
              displayLayout.allSatisfy(current.contains) else { finish(); return }
        if !session.isStarting { refresh() }
    }

    @objc private func switchApplications() {
        guard let session = model.live, session.isDesktop else { finish(); return }
        // A space transition can also arrive as Pica opens. Only give up
        // input when another application actually takes the foreground.
        if session.isStarting && NSApp.isActive { return }
        setClickThrough(true)
    }

    @objc private func closing(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === model.mainWindow { finish() }
    }

    func handle(_ event: NSEvent) -> Bool {
        guard NSApp.modalWindow == nil, let session = model.live else { return false }
        if let library = model.library.window,
           event.window === library || event.window?.sheetParent === library || library.attachedSheet != nil { return false }
        if event.type == .flagsChanged {
            if session.dragging {
                session.drag(to: NSEvent.mouseLocation, flags: event.modifierFlags)
                draw()
            }
            return false
        }
        let key = event.charactersIgnoringModifiers?.lowercased()
        if event.type == .keyUp {
            if key == "z", session.inspecting { session.inspecting = false; draw(); return true }
            if key == "g" && session.gapHeld { session.gapHeld = false; refresh(); return true }
            return false
        }
        if event.keyCode == 53 { finish(); return true }
        if let preferencesWindow, event.window === preferencesWindow { return false }
        if session.isDesktop, key == "s", event.modifierFlags.contains(.command),
           event.modifierFlags.isDisjoint(with: [.control, .option, .shift]) {
            if !event.isARepeat { requestSaveScreen() }
            return true
        }
        if session.passesClicks { return false }
        if !event.isARepeat, (event.keyCode == 51 || event.keyCode == 117), session.cancelStartPoint() {
            refresh()
            return true
        }
        if let up = event.rulerZoomIn {
            model.stepMagnification(up: up)
            return true
        }
        if event.modifierFlags.contains(.command) {
            switch key {
            case "m" where event.continuesMeasurement:
                if !event.isARepeat { continueLine() }
            case "w": finish()
            case "c" where event.modifierFlags.isDisjoint(with: [.option, .shift]):
                if session.readout != nil, !session.previewing { model.copy(.value) }
            default: return false
            }
            return true
        }
        if !session.previewing, event.modifierFlags.isDisjoint(with: [.control, .command]) {
            let delta = event.rulerNudge(step: model.arrowStep)
            if delta != nil || (event.keyCode == 48 && !event.isARepeat) {
                guard session.adjust(by: delta, at: NSEvent.mouseLocation) else { return false }
                draw()
                return true
            }
        }
        if key == "z", !event.modifierFlags.contains(.control) {
            if !event.isARepeat { session.inspecting = true; draw() }
            return true
        }
        guard !event.modifierFlags.contains(.control) else { return false }
        if key == "t", !event.isARepeat { moveMeter(); return true }
        if key == "l", !event.isARepeat { model.liveLoupe.toggle(); draw(); return true }
        if key == "e", event.modifierFlags.isDisjoint(with: [.option, .shift]) {
            if !event.isARepeat {
                model.showOutlines.toggle()
                model.announce(model.text(model.showOutlines ? "Window outlines on" : "Window outlines off"),
                               symbol: "rectangle.dashed", duration: .seconds(1))
            }
            return true
        }
        guard !session.dragging, !event.isARepeat else { return false }
        if event.keyCode == 51 || event.keyCode == 117 {
            guard let line = session.actionLine, session.removeVisibleLine(line.id) else { return false }
            refresh()
            return true
        }
        switch key {
        case "f" where session.canHoldImage: toggleHold(); return true
        case "g": session.gapHeld = true
        case "s": model.snap.toggle()
        case "u": model.cycleUnit()
        case "r":
            guard let line = session.actionLine else { return false }
            session.workingBoard?.toggleReference(line.id)
        case "h": model.showLabels.toggle()
        case " ": session.clearInk()
        default: return false
        }
        refresh()
        return true
    }
}
