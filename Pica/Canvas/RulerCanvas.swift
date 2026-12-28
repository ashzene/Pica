import AppKit
import Observation

/// Menu commands observe gesture boundaries, never pointer motion.
@MainActor @Observable
private final class CanvasGesture {
    var anchor: CGPoint?
    var gapHeld = false
    var isPanning = false
    var spaceDown = false
}

@MainActor
final class RulerCanvas: NSView {
    let model: RulerModel
    let backdrop: CanvasBackdrop
    let markings = CanvasMarkings()
    let fullScreen: Bool
    let compact: Bool
    var board: Board { model.board }
    var picture: Picture { board.current }
    var viewport: Viewport? {
        didSet {
            guard viewport != oldValue else { return }
            backdrop.viewport = viewport
            markings.needsDisplay = true
            needsDisplay = true
        }
    }
    var target: SnapResult? { didSet { updateMeter() } }
    var controlFrame = CGRect.zero
    private let gesture = CanvasGesture()
    private(set) var gapHeld: Bool {
        get { gesture.gapHeld }
        set { gesture.gapHeld = newValue }
    }
    private var keptGapID: Int?
    private(set) var gap: Gap? {
        didSet {
            if oldValue?.line != gap?.line { keptGapID = nil }
            updateMeter()
        }
    }
    var previewGap: Gap? {
        if let keptGapID, keptGapID == board.selected?.id { return nil }
        return gap
    }
    var draft: Segment? {
        didSet {
            if (draft == nil) != (oldValue == nil) { markings.needsDisplay = true }
            updateMeter()
        }
    }
    var editing: (id: Int, end: Segment.End)? {
        didSet { if oldValue?.id != editing?.id { markings.needsDisplay = true } }
    }
    var anchor: CGPoint? {
        get { gesture.anchor }
        set { gesture.anchor = newValue }
    }
    var keyboardTarget = false
    var pointer: CGPoint?
    var isPanning: Bool {
        get { gesture.isPanning }
        set { gesture.isPanning = newValue }
    }
    var spaceDown: Bool {
        get { gesture.spaceDown }
        set { gesture.spaceDown = newValue }
    }
    var startedAt: CGPoint?
    private var didDrag = false
    var completing = false
    var awaiting: Bool { anchor != nil && startedAt == nil }
    var canBeginLine: Bool { board.selected != nil && anchor == nil && !gapHeld && !isPanning && !spaceDown }
    private var lastID: UUID?
    private var lastSelectionID: Int?
    private var fitMode = true
    var isFitted: Bool { fitMode }
    private var meterUpdateQueued = false
    private var lastPower: CGFloat?
    private var lastEnd: Segment.End?
    private var lastMeterLine: Segment?
    private var meterPinch: CGFloat = 0
    private var tracking: NSTrackingArea?
    private var lastDrag: CGPoint?
    private var zoomNotification: Task<Void, Never>?

    var hasRulers: Bool { model.rulers && !fullScreen && !compact }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { compact }

    init(model: RulerModel, backdrop: CanvasBackdrop, fullScreen: Bool, compact: Bool = false) {
        self.compact = compact
        self.model = model
        self.backdrop = backdrop
        self.fullScreen = fullScreen
        super.init(frame: .zero)
        markings.owner = self
        registerForDraggedTypes([.fileURL, .png, .tiff])
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        updateAccessibilityText()
    }

    private func updateAccessibilityText() {
        setAccessibilityLabel(model.text(compact ? "Magnified measurement" : "Measurement canvas"))
        setAccessibilityHelp(model.text("Drag between edges or hold G for a gap. Use the arrow keys to adjust an endpoint by the selected step."))
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        guard let window else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(releaseKeys),
            name: NSWindow.didResignKeyNotification, object: window)
        window.acceptsMouseMovedEvents = true
        if !fullScreen {
            model.mainWindow = window
            model.workCanvas = self
            model.meter.setFloatingLevel(in: window, measuring: model.live != nil)
        }
        window.makeFirstResponder(self)
        updateLayout()
    }

    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.inVisibleRect, .activeInKeyWindow,
            .mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .enabledDuringMouseDrag], owner: self)
        addTrackingArea(area)
        tracking = area
        super.updateTrackingAreas()
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func cursorUpdate(with event: NSEvent) { setCursor() }
    private func setCursor() {
        if isPanning { NSCursor.closedHand.set() }
        else if spaceDown { NSCursor.openHand.set() }
        else { NSCursor.crosshair.set() }
    }

    var usableRect: CGRect {
        if fullScreen || compact { return bounds }
        let ruler: CGFloat = hasRulers ? 21 : 0
        let padding: CGFloat = 18
        return CGRect(x: ruler + padding, y: ruler + padding,
                      width: max(1, bounds.width - ruler - padding * 2),
                      height: max(1, bounds.height - ruler - padding * 2))
    }

    func refresh() {
        if lastID != picture.id {
            gapHeld = false
            gap = nil
            cancelDraft()
            pointer = nil
            target = nil
            keyboardTarget = false
            lastID = picture.id
            fitMode = true
            viewport = nil
            lastPower = nil
            if !fullScreen && !compact, let position = model.meter.canvasPosition {
                model.meter.canvasPosition = nil
                if position.source == picture.id {
                    fitMode = false
                    viewport = position.viewport
                }
            }
        }
        backdrop.raster = picture.raster
        markings.needsDisplay = true
        updateLayout()
        if lastSelectionID != board.journal.selectedID || (compact && lastEnd != board.activeEnd) {
            lastSelectionID = board.journal.selectedID
            lastEnd = board.activeEnd
            if compact {
                // Never move the image under an endpoint while it is being dragged.
                if startedAt == nil { focusMeter() }
            } else { revealSelection() }
        }
        if compact && lastMeterLine != board.selected?.line {
            lastMeterLine = board.selected?.line
            if startedAt == nil, let line = lastMeterLine, let v = viewport,
               !bounds.insetBy(dx: 6, dy: 6).contains(v.view(line[board.activeEnd])) {
                focusMeter()
            }
        }
        if let editing, board.journal.reading(editing.id) == nil { cancelDraft() }
        if keyboardTarget && anchor == nil {
            target = board.selected.map { SnapResult(point: $0.line[board.activeEnd]) }
        } else if let pointer, !keyboardTarget, editing == nil || didDrag {
            updateTarget(at: pointer, flags: NSEvent.modifierFlags)
        }
        updateAccessibilityText()
        if let selected = board.selected {
            setAccessibilityValue(model.title(selected) + ", " + model.caption(board.length(selected, in: model.unit)))
        } else { setAccessibilityValue(model.text("No line selected")) }
        needsDisplay = true
    }

    func updateLayout() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let area = usableRect
        if compact {
            let power = model.meter.power / (window?.backingScaleFactor ?? 2)
            if viewport == nil || viewport?.bounds != area || lastPower != power {
                focusMeter()
            }
            return
        }
        if var v = viewport, !fitMode {
            if v.bounds != area {
                let delta = CGPoint(x: area.midX - v.bounds.midX, y: area.midY - v.bounds.midY)
                v.bounds = area
                v.pan(dx: delta.x, dy: delta.y)
                viewport = v
            }
        } else {
            let fitted = Viewport.fitted(picture.raster.size, inside: area, displayScale: window?.backingScaleFactor ?? 2)
            if fitted != viewport { viewport = fitted }
        }
        publishZoom()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if compact { updateLayout() }
    }

    /// A power of 4 means four backing pixels per source pixel. For short
    /// lines center the whole span. For long ones follow the chosen endpoint.
    func focusMeter() {
        guard compact, bounds.width > 1, bounds.height > 1 else { return }
        let backing = window?.backingScaleFactor ?? 2
        let scale = model.meter.power / backing
        lastPower = scale
        guard scale > 0, let line = board.selected?.line else {
            viewport = Viewport.fitted(picture.raster.size, inside: bounds, displayScale: backing)
            fitMode = true
            return
        }
        fitMode = false
        // When zooming a pending line, follow its start rather than the
        // active handle on the previously selected measurement.
        viewport = Viewport.magnified(picture.raster.size, inside: bounds, displayScale: backing,
                                      power: model.meter.power, line: line, active: board.activeEnd,
                                      focus: awaiting ? anchor : nil)
    }

    /// Live values only invalidate the readout. Coalesce the target, draft
    /// and gap changes from one input event and ignore detached canvases.
    private func updateMeter() {
        guard (compact || fullScreen), !meterUpdateQueued else { return }
        meterUpdateQueued = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.meterUpdateQueued = false
            guard self.model.canvas === self, self.lastID == self.board.currentID else { return }
            let tracking = MeterState.Tracking(source: self.picture.id, hit: self.target,
                draft: self.previewGap?.line ?? self.draft, editing: self.editing?.id,
                gap: self.gapHeld && self.keptGapID == nil,
                inspectedEnd: self.keyboardTarget && self.anchor == nil ? self.board.activeEnd : nil)
            let next = tracking.hit == nil && tracking.draft == nil ? nil : tracking
            if self.model.meter.tracking != next { self.model.meter.tracking = next }
        }
    }

    private func publishZoom() {
        guard let v = viewport, !fullScreen, !compact else { return }
        let label = fitMode ? "Fit" : Readout.number(100 * v.scale * picture.calibration.pixelsPerPoint, digits: 1) + "%"
        guard label != model.zoomLabel || model.scaleToFit != fitMode else { return }
        zoomNotification?.cancel()
        zoomNotification = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled else { return }
            self.model.zoomLabel = label
            self.model.scaleToFit = self.fitMode
        }
    }

    func fit() {
        if compact {
            model.meter.power = 0
            focusMeter()
            hideCursorInfo()
            return
        }
        fitMode = true
        updateLayout()
        hideCursorInfo()
    }

    func zoom(factor: CGFloat, at location: CGPoint? = nil) {
        if compact {
            guard factor != 1 else { return }
            let stops = MeterState.powers
            let next = factor > 1 ? stops.first { $0 > model.meter.power } : stops.last { $0 < model.meter.power }
            if let next { model.meter.power = next }
            focusMeter()
            return
        }
        guard let viewport else { return }
        zoom(to: viewport.scale * factor, at: location)
    }

    func zoom(to requested: CGFloat, at location: CGPoint? = nil) {
        guard !fullScreen, var v = viewport else { return }
        let center = CGPoint(x: v.bounds.midX, y: v.bounds.midY)
        let focus = board.selected.map { v.view($0.line.midpoint) }
        let location = location ?? focus.flatMap { bounds.contains($0) ? $0 : nil } ?? center
        fitMode = false
        v.zoom(to: requested, at: location)
        viewport = v
        publishZoom()
        if let pointer { updateTarget(at: pointer, flags: NSEvent.modifierFlags) }
    }

    /// Follow a newly selected measurement without disturbing a useful close-up.
    /// In particular, never move the frozen display, a visible line or a nudge.
    func revealSelection() {
        if compact { focusMeter(); return }
        guard !fullScreen, !fitMode, lastID == picture.id, let line = board.selected?.line,
              var view = viewport else { return }
        let visible = view.bounds.insetBy(dx: -0.5, dy: -0.5)
        if visible.contains(view.view(line.start)), visible.contains(view.view(line.end)) { return }
        let room = view.bounds.insetBy(dx: 18, dy: 18)
        guard room.width > 0, room.height > 0 else { return }
        if line.dx != 0 { view.scale = min(view.scale, room.width / abs(line.dx)) }
        if line.dy != 0 { view.scale = min(view.scale, room.height / abs(line.dy)) }
        let focus = view.view(line.midpoint)
        view.pan(dx: room.midX - focus.x, dy: room.midY - focus.y)
        viewport = view
        publishZoom()
    }

    func zoomToSelection() {
        if compact {
            if model.meter.power == 0 { model.meter.power = 4 }
            focusMeter()
            return
        }
        guard let selected = board.selected else { return }
        zoomToLines([selected.line], coverage: 0.65)
    }

    func zoomToAllLines() {
        guard !compact else { return }
        zoomToLines(board.visible.map(\.line), coverage: 0.74)
    }

    /// Frame the endpoints in source coordinates, even when some are off
    /// screen. Changing the view leaves selection, calibration and history alone.
    private func zoomToLines(_ lines: [Segment], coverage: CGFloat) {
        guard !fullScreen, var v = viewport, let start = lines.first?.start else { return }
        var area = CGRect(origin: start, size: .zero)
        for line in lines {
            area = area.union(CGRect(origin: line.start, size: .zero))
            area = area.union(CGRect(origin: line.end, size: .zero))
        }
        let center = CGPoint(x: v.bounds.midX, y: v.bounds.midY)
        let point = CGPoint(x: area.midX, y: area.midY)
        let desired = coverage * min(v.bounds.width / max(1, area.width), v.bounds.height / max(1, area.height))
        let fitted = min(v.bounds.width / v.size.width, v.bounds.height / v.size.height)
        if lines.count > 1, desired <= fitted { fit(); return }
        fitMode = false
        v.zoom(to: min(desired, 32), at: center)
        let focus = v.view(point)
        v.pan(dx: center.x - focus.x, dy: center.y - focus.y)
        viewport = v
        publishZoom()
        hideCursorInfo()
    }

    override func magnify(with event: NSEvent) {
        if compact {
            if event.phase == .began { meterPinch = 0 }
            meterPinch += event.magnification
            if abs(meterPinch) >= 0.14 {
                zoom(factor: meterPinch > 0 ? 1.25 : 0.8)
                meterPinch = 0
            }
            return
        }
        zoom(factor: 1 + event.magnification, at: convert(event.locationInWindow, from: nil))
    }

    override func smartMagnify(with event: NSEvent) {
        if fitMode { zoom(factor: 4, at: convert(event.locationInWindow, from: nil)) } else { fit() }
    }

    override func scrollWheel(with event: NSEvent) {
        guard !fullScreen, var v = viewport else { return }
        if event.modifierFlags.contains(.command) || !event.hasPreciseScrollingDeltas {
            let speed = event.hasPreciseScrollingDeltas ? 0.009 : 0.13
            zoom(factor: exp(event.scrollingDeltaY * speed), at: convert(event.locationInWindow, from: nil))
        } else if !fitMode {
            v.pan(dx: event.scrollingDeltaX, dy: event.scrollingDeltaY)
            viewport = v
            updateTarget(at: convert(event.locationInWindow, from: nil), flags: event.modifierFlags)
        }
    }

    func hideCursorInfo() {
        gap = nil
        pointer = nil
        target = nil
        keyboardTarget = false
        needsDisplay = true
    }

    func cancelDraft() {
        let restoreMeter = compact && awaiting
        anchor = nil
        draft = nil
        editing = nil
        startedAt = nil
        isPanning = false
        lastDrag = nil
        completing = false
        didDrag = false
        if restoreMeter { focusMeter() }
        needsDisplay = true
    }

    /// Escape unwinds the innermost gesture before leaving the display.
    func cancelInteraction() -> Bool {
        guard gapHeld || anchor != nil || spaceDown || isPanning else { return false }
        releaseKeys()
        cancelDraft()
        hideCursorInfo()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let v = viewport else { return }
        drawScene(in: v)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        !fullScreen && model.ready ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard !fullScreen, model.ready else { return false }
        model.paste(sender.draggingPasteboard)
        return true
    }

    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) {
        if startedAt == nil { hideCursorInfo() }
    }
    override func mouseMoved(with event: NSEvent) {
        // A first responder can receive moves from elsewhere in the window.
        // A zoomed image extends beyond this view, underneath the controls.
        // Only a real drag may follow the pointer beyond the visible canvas.
        let location = convert(event.locationInWindow, from: nil)
        guard bounds.contains(location) else {
            if startedAt == nil, pointer != nil { hideCursorInfo() }
            return
        }
        setCursor()
        updateTarget(at: location, flags: event.modifierFlags)
    }

    func updateTarget(at location: CGPoint, flags: NSEvent.ModifierFlags) {
        guard let v = viewport, !isPanning else { return }
        pointer = location
        keyboardTarget = false
        let hitBounds = v.imageRect.insetBy(dx: -4, dy: -4)
        guard anchor != nil || hitBounds.contains(location) else {
            target = nil
            gap = nil
            needsDisplay = true
            return
        }
        if gapHeld {
            let source = v.source(location).clamped(to: picture.raster.size)
            gap = GapFinder.resolve(source, raster: picture.raster, zoom: v.scale,
                                    alternate: flags.contains(.shift))
            target = gap?.nearestEnd(to: source) ?? SnapResult(point: source.roundedToPixel())
            needsDisplay = true
            return
        }
        let resolved = EdgeFinder.resolve(v.source(location), raster: picture.raster, zoom: v.scale,
                                          anchor: anchor, snap: model.snap && !flags.contains(.option),
                                          lockAxis: flags.contains(.shift), straighten: model.straighten,
                                          radius: model.snapRadius,
                                          lines: board.visible.compactMap { $0.id == editing?.id ? nil : $0.line })
        target = resolved
        if let anchor {
            draft = editing?.end == .start
                ? Segment(start: resolved.point, end: anchor)
                : Segment(start: anchor, end: resolved.point)
        }
        needsDisplay = true
    }

    override func flagsChanged(with event: NSEvent) {
        if let pointer, !keyboardTarget { updateTarget(at: pointer, flags: event.modifierFlags) }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let location = convert(event.locationInWindow, from: nil)
        guard let v = viewport else { return }
        if gapHeld {
            updateTarget(at: location, flags: event.modifierFlags)
            if event.clickCount == 1 { keepGap() }
            return
        }
        if spaceDown && !fullScreen {
            isPanning = true
            lastDrag = location
            setCursor()
            hideCursorInfo()
            return
        }
        guard v.imageRect.insetBy(dx: -4, dy: -4).contains(location) else { cancelDraft(); return }
        if awaiting {
            completing = true
            startedAt = location
            updateTarget(at: location, flags: event.modifierFlags)
            return
        }
        updateTarget(at: location, flags: event.modifierFlags)
        guard let target else { return }
        startedAt = location
        if !event.modifierFlags.contains(.command), let selected = board.selected {
            let ends = Segment.End.allCases.map { ($0, v.view(selected.line[$0]).distance(to: location)) }
            if let nearest = ends.min(by: { $0.1 < $1.1 }), nearest.1 <= 6 {
                board.activeEnd = nearest.0
                editing = (selected.id, nearest.0)
                anchor = selected.line[nearest.0.other]
                draft = selected.line
                self.target = SnapResult(point: selected.line[nearest.0])
                return
            }
        }
        anchor = target.point
        draft = Segment(start: target.point, end: target.point)
    }

    override func mouseDragged(with event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        if isPanning, let lastDrag, var v = viewport {
            fitMode = false
            v.pan(dx: location.x - lastDrag.x, dy: location.y - lastDrag.y)
            self.lastDrag = location
            viewport = v
            publishZoom()
        } else if let startedAt {
            if location != startedAt { didDrag = true }
            updateTarget(at: location, flags: event.modifierFlags)
        }
    }

    override func mouseUp(with event: NSEvent) {
        if isPanning {
            isPanning = false
            lastDrag = nil
            setCursor()
            return
        }
        guard let start = startedAt, let v = viewport else { return }
        let location = convert(event.locationInWindow, from: nil)
        // A Retina pixel can occupy just half a view point. Respect a real drag even
        // when its endpoints are closer than a typical click's movement allowance.
        if !completing && !didDrag && start.distance(to: location) < 1.5 {
            if editing != nil {
                cancelDraft()
                inspectEndpoint()
                return
            }
            if !event.modifierFlags.contains(.command),
               let hit = board.visible.reversed().first(where: { $0.line.distance(to: v.source(location)) * v.scale < 4 }) {
                cancelDraft()
                board.select(hit.id)
                hideCursorInfo()
                return
            }
            // First click in two-click mode. The second click can be a single pixel away.
            startedAt = nil
            return
        }
        updateTarget(at: location, flags: event.modifierFlags)
        commitDraft()
    }

    func commitDraft() {
        if let draft, draft.length > 0 {
            if let editing {
                board.change { $0.revise(editing.id, line: draft) }
                board.activeEnd = editing.end
            } else {
                saveLine(draft)
            }
        }
        cancelDraft()
        hideCursorInfo()
    }

    private func saveLine(_ draft: Segment) {
        var name = ""
        if model.isPractice {
            let test = Reading(id: 0, source: picture.id, line: draft)
            if model.studyPair.1 == nil && SpacingStudy.matches(test, inset: 1) { name = SpacingStudy.names[1] }
            if model.studyPair.0 == nil && SpacingStudy.matches(test, inset: 0) { name = SpacingStudy.names[0] }
        }
        board.add(draft, name: name, studyLabel: !name.isEmpty)
    }

    /// G is momentary. Previewing a gap changes neither the selection nor undo history.
    func setGapHeld(_ held: Bool, at location: CGPoint? = nil, flags: NSEvent.ModifierFlags = []) {
        guard held != gapHeld, !held || (anchor == nil && !isPanning && !spaceDown) else { return }
        gapHeld = held
        gap = nil
        markings.needsDisplay = true
        if let cursor = location ?? pointer, bounds.contains(cursor) {
            updateTarget(at: cursor, flags: flags)
        } else { hideCursorInfo() }
    }

    func keepGap() {
        guard gapHeld, let gap else { return }
        saveLine(gap.line)
        keptGapID = board.selected?.id
        updateMeter()
        needsDisplay = true
    }

    func beginLine(at start: LineAnchor) {
        guard canBeginLine, let selected = board.selected else { return }
        let point = start.point(on: selected.line)
        window?.makeFirstResponder(self)
        anchor = point
        target = SnapResult(point: point)
        draft = Segment(start: point, end: point)
        keyboardTarget = true
        revealPoint(point)
        needsDisplay = true
    }

    private func revealPoint(_ point: CGPoint) {
        guard !fullScreen, !fitMode, var v = viewport else { return }
        let cursor = v.view(point)
        guard !v.bounds.contains(cursor) else { return }
        if compact { focusMeter(); return }
        v.pan(dx: v.bounds.midX - cursor.x, dy: v.bounds.midY - cursor.y)
        viewport = v
    }

    func inspectEndpoint() {
        guard let selected = board.selected else { return }
        keyboardTarget = true
        target = SnapResult(point: selected.line[board.activeEnd])
        pointer = nil
        revealPoint(selected.line[board.activeEnd])
        needsDisplay = true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let window, window.firstResponder === self {
            if adjustZoom(event) { return true }
            if event.measurementAnchor != nil, window.attachedSheet == nil, NSApp.modalWindow == nil,
               model.live == nil, handleKey(event) { return true }
            if event.type == .keyDown, event.charactersIgnoringModifiers?.lowercased() == "s",
               event.modifierFlags.intersection([.command, .shift, .control, .option]) == .command,
               !fullScreen, window.attachedSheet == nil, NSApp.modalWindow == nil, model.prefersLibrarySave {
                if !event.isARepeat { model.saveReviewedScreen() }
                return true
            }
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if handleKey(event) { return }
        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if gapHeld && (event.keyCode == 5 || event.charactersIgnoringModifiers?.lowercased() == "g") {
            setGapHeld(false, flags: event.modifierFlags)
        } else if event.keyCode == 49 { spaceDown = false; setCursor() }
        else { super.keyUp(with: event) }
    }

    @objc private func releaseKeys() {
        setGapHeld(false)
        spaceDown = false
        if isPanning || startedAt != nil { cancelDraft() }
        hideCursorInfo()
    }

    override func resignFirstResponder() -> Bool {
        releaseKeys()
        return super.resignFirstResponder()
    }
}
