import AppKit
import Observation

/// One display has one backing grid. AppKit global positions increase up,
/// while the stream and the ruler both measure down from the top left.
struct LiveScreen: Equatable, Sendable {
    let id: CGDirectDisplayID
    let frame: CGRect
    let scale: CGFloat
    let pixels: CGSize
    let isWindow: Bool

    init(id: CGDirectDisplayID, frame: CGRect, scale: CGFloat, isWindow: Bool = false) throws {
        let size = try ScreenImage.dimensions(points: frame.size, scale: scale)
        self.id = id
        self.frame = frame
        self.scale = scale
        self.isWindow = isWindow
        pixels = CGSize(width: size.width, height: size.height)
    }

    func source(_ position: CGPoint) -> CGPoint {
        CGPoint(x: (position.x - frame.minX) * scale, y: (frame.maxY - position.y) * scale)
    }

    func contains(_ point: CGPoint) -> Bool {
        point.x >= frame.minX && point.x <= frame.maxX && point.y >= frame.minY && point.y <= frame.maxY
    }
}

struct LiveReadout: Equatable {
    let reading: Reading
    let length: CGFloat?
    let comparison: Comparison?
}

/// Both endpoints use the frame at first press. A click holds that frame
/// for the next click. A drag commits on the first release.
@Observable @MainActor
final class LiveMeasurement {
    unowned let model: RulerModel

    init(model: RulerModel) { self.model = model }

    // The study panel always edits the existing study, even if a private set
    // is open in the background. A desktop session can never write to it.
    private(set) var studyScreen: LiveScreen?
    var workingBoard: Board? {
        if studyScreen != nil { return model.practice }
        if isDesktop && firstSource == nil { return nil }
        return model.personal
    }

    func useStudy(on screen: LiveScreen) {
        model.meter.screen = .workspace
        if !model.isPractice { model.showStudy() }
        studyScreen = screen
        let study = model.practice
        sources[study.currentID] = screen
        firstSource = study.currentID
        // Seed the existing inset and preserve any edits the learner has made.
        marks[study.journal.sequenceID] = Dictionary(uniqueKeysWithValues: study.visible.map { ($0.id, screen) })
    }

    private struct Gesture {
        enum Phase { case pressed, choosingEnd, confirmingEnd }
        var phase = Phase.pressed
        let screen: LiveScreen
        let picture: Picture
        let press: CGPoint
        let start: SnapResult
        let gap: Bool
        var clickedID: Int?
        let clickRadius: CGFloat
        var tip: SnapResult
    }

    private var gesture: Gesture?
    var choosingEnd: Bool { gesture?.phase == .choosingEnd }
    var twoPointLine: Bool { gesture.map { $0.phase != .pressed } ?? false }

    @discardableResult
    func cancelStartPoint() -> Bool {
        guard choosingEnd else { return false }
        gesture = nil
        pointerLens = nil
        outside = false
        return true
    }

    /// Hold just one grid, independently of the stream. A held image
    /// joins the workspace only when a nonempty line is committed.
    private var held: (screen: LiveScreen, image: Raster)?
    var meterPopup: StatusPopover.Snapshot?
    var popupCountdown: Int?
    var isHoldingImage: Bool { held != nil }
    var canHoldImage: Bool { studyScreen == nil && !isStarting && !previewing && !passesClicks }

    func stillImage(on screen: LiveScreen) -> Raster? {
        if let gesture, gesture.screen == screen { return gesture.picture.raster }
        return held?.screen == screen ? held?.image : nil
    }

    func hold(_ image: Raster, on screen: LiveScreen) {
        guard canHoldImage, image.size == screen.pixels else { return }
        held = (screen, image)
        adjustment = nil
    }

    func resumeImage() {
        guard canHoldImage else { return }
        held = nil
        adjustment = nil
    }

    /// Keep only the position of each live line, never another copy of its image.
    // A live line stays on its display until a clear, a deletion or the end
    // of the session. Undo can reuse a letter in a different journal sequence.
    private var marks: [UUID: [Int: LiveScreen]] = [:]

    private func visibleScreen(for id: Int) -> LiveScreen? {
        guard let series = workingBoard?.journal.sequenceID else { return nil }
        return marks[series]?[id]
    }

    // Each desktop display has one backing picture. Keep the same ID so
    // every committed line keeps its coordinates and its scale.
    private var sources: [UUID: LiveScreen] = [:]
    // The first image is the anchor for Undo and Redo. Unlike the latest
    // frame on a display, it does not change if the page animates.
    private var firstSource: UUID?
    private var initialPageZoom: CGFloat = 1
    static let pageZoomChoices = [50, 75, 80, 90, 100, 110, 115, 120, 125, 150, 175, 200, 250, 300, 400, 500]

    private var sessionScale: Calibration? {
        firstSource.flatMap { workingBoard?.scale($0) }
    }

    var pageZoom: CGFloat { sessionScale?.browserZoom ?? initialPageZoom }
    var pageZoomLabel: String {
        if case .imagePixelsPerCSSPixel = sessionScale?.webScale { return model.text("Calibrated") }
        return Readout.number(pageZoom * 100, digits: 2) + "%"
    }

    func setPageZoom(percent: Int) {
        guard !isStarting, !previewing, Self.pageZoomChoices.contains(percent) else { return }
        let zoom = CGFloat(percent) / 100
        if sources.isEmpty { initialPageZoom = zoom }
        else { workingBoard?.setPageZoom(zoom, for: Set(sources.keys)) }
    }

    private(set) var outside = false
    var dragging: Bool { gesture != nil }
    var isStarting = true
    var windowOnly = false
    var isDesktop: Bool { studyScreen == nil && !windowOnly }
    private(set) var passesClicks = false

    /// Keep committed marks, their images and the reference. A held desktop
    /// must never hide the real controls that now receive the user's clicks.
    func allowClicksThrough(_ enabled: Bool) {
        guard isDesktop, enabled != passesClicks else { return }
        passesClicks = enabled
        meterPopup = nil
        gesture = nil
        held = nil
        adjustment = nil
        lastDrop = nil
        pointerLens = nil
        pointer = nil
        outside = false
        highlighted = nil
        gapHeld = false
        inspecting = false
    }
    var inspecting = false
    var power: Int { inspecting ? min(64, model.lensPower * 2) : model.lensPower }
    var activeScreen: LiveScreen? { gesture?.screen ?? lens?.screen }
    var focus: CGPoint? { gesture?.tip.point ?? lens?.source.point }
    var draft: Reading? { previewing && gesture?.clickedID == nil ? readout?.reading : nil }
    var gapHeld = false {
        didSet {
            if !gapHeld { gapPreview = nil; keptGap = false }
        }
    }
    private var keptGap = false
    private var gapPreview: Gap?
    private let previewID = UUID()
    var hoveringGap: Bool { gapHeld && !keptGap && !dragging }
    var previewing: Bool { dragging || hoveringGap }
    var highlighted: Int?
    var hasInk: Bool {
        workingBoard?.journal.readings.contains { visibleScreen(for: $0.id) != nil } ?? false
    }
    var hasMeasurements: Bool { !sources.isEmpty }
    var canSave: Bool { hasMeasurements && !previewing && !isStarting && popupCountdown == nil }

    private var pointerLens: LiveLens?
    private(set) var pointer: CGPoint?

    var pointerLoupe: LiveLens? {
        guard !passesClicks, (inspecting || model.liveLoupe), !isStarting, !outside,
              pointer != nil || adjustedLine != nil else { return nil }
        return lens
    }

    func leaveSurface() { pointer = nil }
    private var adjustment: (id: Int, pointer: CGPoint)?
    private var lastDrop: (id: Int, pointer: CGPoint)?

    /// Use the captured image while nudging, even if the underlying view animates.
    /// Reading the line from the journal also keeps the loupe in sync with Undo.
    var adjustedLine: Reading? {
        guard let adjustment, let line = workingBoard?.selected, line.id == adjustment.id,
              visibleScreen(for: line.id) != nil else { return nil }
        return line
    }

    var lens: LiveLens? {
        guard let line = adjustedLine, let screen = visibleScreen(for: line.id),
              let source = workingBoard?.picture(line.source) else { return pointerLens }
        let hit = SnapResult(point: line.line[model.board.activeEnd])
        return LiveLens(raster: source.raster, source: hit, local: hit, screen: screen)
    }

    @discardableResult
    func focusEndpoint(of id: Int, end: Segment.End, at pointer: CGPoint) -> Bool {
        guard !dragging, !gapHeld, !isStarting, visibleScreen(for: id) != nil,
              let board = workingBoard, board.journal.reading(id) != nil else { return false }
        board.select(id, end: end)
        self.pointer = pointer
        adjustment = (id, pointer)
        lastDrop = nil
        highlighted = id
        outside = false
        return true
    }

    func adjust(by delta: CGPoint?, at pointer: CGPoint) -> Bool {
        guard !previewing, let line = adjustedLine ?? actionLine else { return false }
        let current: Segment.End = adjustedLine == nil ? .end : model.board.activeEnd
        let end = delta == nil ? current.other : current
        guard focusEndpoint(of: line.id, end: end, at: pointer) else { return false }
        if let delta { model.board.nudge(dx: delta.x, dy: delta.y) }
        return true
    }

    func hover(at position: CGPoint, frame: LiveFrame, flags: NSEvent.ModifierFlags = []) throws {
        guard studyScreen == nil, canHover(at: position, on: frame.screen) else { return }
        if let image = stillImage(on: frame.screen) {
            let hit = hoverHit(at: position, on: frame.screen, raster: image, flags: flags)
            pointerLens = LiveLens(raster: image, source: hit, local: hit, screen: frame.screen)
        } else {
            pointerLens = try frame.sample { plane in
                hoverHit(at: position, on: frame.screen, raster: plane, flags: flags)
            }
        }
    }

    func hoverStudy(at position: CGPoint, flags: NSEvent.ModifierFlags) {
        guard let studyScreen, canHover(at: position, on: studyScreen) else { return }
        let raster = model.practice.current.raster
        let hit = hoverHit(at: position, on: studyScreen, raster: raster, flags: flags)
        pointerLens = LiveLens(raster: raster, source: hit, local: hit, screen: studyScreen)
    }

    private func canHover(at position: CGPoint, on screen: LiveScreen) -> Bool {
        guard !dragging, screen.contains(position) else { return false }
        pointer = position
        if let adjustment, adjustedLine != nil, !gapHeld, adjustment.pointer.distance(to: position) <= 1 { return false }
        adjustment = nil
        outside = false
        return true
    }

    private func hoverHit(at position: CGPoint, on screen: LiveScreen, raster: some PixelSource,
                          flags: NSEvent.ModifierFlags) -> SnapResult {
        let point = screen.source(position)
        if passesClicks { return SnapResult(point: point.roundedToPixel()) }
        if hoveringGap {
            gapPreview = GapFinder.resolve(point, raster: raster, zoom: 1 / screen.scale,
                                           alternate: flags.contains(.option))
            return gapPreview?.nearestEnd(to: point) ?? SnapResult(point: point.roundedToPixel())
        }
        return resolve(point, raster: raster, on: screen, flags: flags)
    }

    /// Actions on a visible stroke also work on its larger number label.
    var actionLine: Reading? {
        guard !isStarting, !outside, !dragging, !gapHeld else { return nil }
        if let highlighted, visibleScreen(for: highlighted) != nil,
           let line = workingBoard?.journal.reading(highlighted) { return line }
        return readout?.reading
    }

    @discardableResult
    func removeVisibleLine(_ id: Int) -> Bool {
        guard !previewing, visibleScreen(for: id) != nil,
              let board = workingBoard, board.journal.reading(id) != nil else { return false }
        board.remove(id)
        if adjustment?.id == id { adjustment = nil }
        lastDrop = nil
        highlighted = nil
        return true
    }

    func clearInk() {
        guard !dragging else { return }
        adjustment = nil
        lastDrop = nil
        marks.removeAll()
        highlighted = nil
    }

    func end() {
        meterPopup = nil
        popupCountdown = nil
        if hasMeasurements, let board = workingBoard {
            board.lastLiveGroup = Set(board.journal.readings.compactMap {
                visibleScreen(for: $0.id) == nil ? nil : $0.id
            })
        }
        pointerLens = nil
        pointer = nil
        held = nil
        gesture = nil
        gapHeld = false
        inspecting = false
        clearInk()
        sources.removeAll()
        firstSource = nil
        outside = false
    }

    func ink(on screen: LiveScreen) -> [Reading] {
        guard let journal = workingBoard?.journal, let screens = marks[journal.sequenceID] else { return [] }
        return journal.readings.filter { screens[$0.id] == screen }
    }

    /// Never save a different, unmarked desktop just because the pointer
    /// crossed on its way to the Save button. Prefer the last measured one.
    func screenToSave(at pointer: CGPoint) -> LiveScreen? {
        guard isDesktop, canSave, let readings = workingBoard?.journal.readings else { return nil }
        let visible = readings.reversed().compactMap { visibleScreen(for: $0.id) }
        return visible.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? visible.first
    }

    var readout: LiveReadout? {
        guard !outside else { return nil }
        if let gesture {
            if let id = gesture.clickedID, let existing = workingBoard?.journal.reading(id) {
                return value(for: existing)
            }
            let line = Segment(start: gesture.start.point, end: gesture.tip.point)
            let reading = Reading(id: workingBoard?.journal.nextID ?? 1, source: gesture.picture.id, line: line)
            return value(for: reading)
        }
        if hoveringGap {
            guard let gapPreview else { return nil }
            return value(for: Reading(id: workingBoard?.journal.nextID ?? 1, source: previewID, line: gapPreview.line))
        }
        if let adjustedLine { return value(for: adjustedLine) }
        guard let journal = workingBoard?.journal else { return nil }
        if let id = highlighted, visibleScreen(for: id) != nil, id != journal.fixedID, let line = journal.reading(id) {
            return value(for: line)
        }
        if let selected = journal.selection, visibleScreen(for: selected.id) != nil, selected.id != journal.fixedID {
            return value(for: selected)
        }
        // A click on the newest line pins it. Keep a useful difference in
        // the meter by showing the most recent other member of the group.
        if let other = journal.readings.last(where: { visibleScreen(for: $0.id) != nil && $0.id != journal.fixedID }) {
            return value(for: other)
        }
        if let fixed = journal.fixed, visibleScreen(for: fixed.id) != nil { return value(for: fixed) }
        return nil
    }

    func sourcePicture(for reading: Reading) -> Picture? {
        if let gesture, reading.source == gesture.picture.id { return gesture.picture }
        return workingBoard?.picture(reading.source)
    }

    func value(for reading: Reading) -> LiveReadout {
        var journal = workingBoard?.journal ?? Journal()
        if workingBoard == nil, let target = model.nextGroupTarget { journal.useTarget(target) }
        func scale(_ id: UUID) -> Calibration? {
            if id == previewID, let lens {
                return studyScreen == nil ? Calibration(pixelsPerPoint: lens.screen.scale, browserZoom: pageZoom)
                    : model.practice.current.calibration
            }
            if let gesture, id == gesture.picture.id { return gesture.picture.calibration }
            return workingBoard?.scale(id)
        }
        return LiveReadout(reading: reading, length: scale(reading.source)?.convert(reading.line.length, to: model.unit),
                           comparison: journal.comparison(for: reading, unit: model.unit, scale: scale))
    }

    func updateHighlight(at point: CGPoint, on screen: LiveScreen, label: Int? = nil) {
        guard !passesClicks else { return }
        // The raw pointer can land on an older stroke when the new end
        // snaps a pixel away. Keep the result stable through a little jitter.
        if let lastDrop, !gapHeld, lastDrop.pointer.distance(to: point) <= 2,
           workingBoard?.selected?.id == lastDrop.id, visibleScreen(for: lastDrop.id) == screen {
            highlighted = lastDrop.id
            return
        }
        lastDrop = nil
        highlighted = adjustedLine?.id ?? label ?? line(at: point, on: screen)?.id
    }

    func line(at position: CGPoint, on screen: LiveScreen) -> Reading? {
        guard let journal = workingBoard?.journal, let screens = marks[journal.sequenceID] else { return nil }
        let point = screen.source(position)
        var nearest: Reading?
        var radius = 5 * screen.scale
        // Later strokes win ties at crossings. Test each segment only once.
        for line in journal.readings where screens[line.id] == screen {
            let distance = line.line.distance(to: point)
            if distance <= radius {
                nearest = line
                radius = distance
            }
        }
        return nearest
    }

    func resolve(_ point: CGPoint, raster: some PixelSource, on screen: LiveScreen, from start: CGPoint? = nil,
                 flags: NSEvent.ModifierFlags = []) -> SnapResult {
        let bypass = flags.contains(.option)
        let snap = model.snap && !bypass
        return EdgeFinder.resolve(point, raster: raster, zoom: 1 / screen.scale, anchor: start,
                                  snap: snap, lockAxis: flags.contains(.control),
                                  straighten: model.straighten && !bypass, placement: twoPointLine ? .twoClicks : .drag,
                                  radius: model.snapRadius, lines: snap ? ink(on: screen).map(\.line) : [])
    }

    private func matchingPicture(_ raster: Raster, on screen: LiveScreen) -> Picture? {
        guard !sources.isEmpty, let board = workingBoard else { return nil }
        let zoom = pageZoom
        return board.pictures.last { picture in
            guard sources[picture.id] == screen else { return false }
            return isDesktop || (picture.calibration.pixelsPerPoint == screen.scale &&
                picture.calibration.browserZoom == zoom && picture.raster.matches(raster))
        }
    }

    private func stagedPicture(_ raster: Raster, on screen: LiveScreen) throws -> Picture {
        if let studyScreen {
            guard screen == studyScreen, raster === model.practice.current.raster else { throw PictureError.differentScale }
            return model.practice.current
        } else if let previous = matchingPicture(raster, on: screen) {
            // Stage the pixels until the second click. Cancelling, hovering
            // and clicking a reference must never replace a saved backdrop.
            return previous.withPixels(from: raster)
        } else {
            return Picture(name: screen.isWindow ? "Window" : "Display", raster: raster, kind: .capture,
                              calibration: Calibration(pixelsPerPoint: screen.scale, browserZoom: pageZoom),
                              scaleHint: "From ScreenCaptureKit")
        }
    }

    /// A changing hover or a pinned comparison must not redirect a chain.
    /// Only an explicit context-menu action chooses an older segment.
    var lastVisibleLine: Reading? {
        workingBoard?.journal.readings.last { visibleScreen(for: $0.id) != nil }
    }

    @discardableResult
    func continueLine(at anchor: LineAnchor, of id: Int? = nil, latest: (LiveScreen) throws -> Raster?) throws -> Bool {
        guard !isStarting, !passesClicks, !previewing, popupCountdown == nil,
              let board = workingBoard, let id = id ?? lastVisibleLine?.id,
              let line = board.journal.reading(id), let screen = visibleScreen(for: id),
              let previous = board.picture(line.source) else { return false }
        let raster = try stillImage(on: screen) ?? latest(screen) ?? previous.raster
        guard raster.size == screen.pixels else { throw PictureError.differentScale }
        let picture = try stagedPicture(raster, on: screen)
        // Keep the anchor in the source grid. A simulated click would round
        // a fractional midpoint or snap it back onto the original stroke.
        let start = SnapResult(point: anchor.point(on: line.line))
        let position = CGPoint(x: screen.frame.minX + start.point.x / screen.scale,
                               y: screen.frame.maxY - start.point.y / screen.scale)
        gesture = Gesture(phase: .choosingEnd, screen: screen, picture: picture, press: position,
                          start: start, gap: false, clickRadius: 0, tip: start)
        pointerLens = LiveLens(raster: raster, source: start, local: start, screen: screen)
        pointer = position
        adjustment = nil
        highlighted = nil
        lastDrop = nil
        outside = false
        return true
    }

    func press(at position: CGPoint, on screen: LiveScreen, raster incoming: Raster, flags: NSEvent.ModifierFlags = [],
               label: Int? = nil) throws {
        guard !passesClicks else { return }
        if choosingEnd {
            guard screen == gesture?.screen else {
                cancelStartPoint()
                outside = true
                return
            }
            gesture?.phase = .confirmingEnd
            drag(to: position, flags: flags)
            return
        }
        guard !dragging else { return }
        guard incoming.size == screen.pixels, screen.contains(position) else { throw PictureError.differentScale }
        let raster = stillImage(on: screen) ?? incoming
        pointer = position
        lastDrop = nil
        adjustment = nil
        outside = false
        let raw = screen.source(position)
        let point: SnapResult
        let end: SnapResult
        if gapHeld {
            guard let gap = GapFinder.resolve(raw, raster: raster, zoom: 1 / screen.scale,
                                              alternate: flags.contains(.option)) else { return }
            point = gap.nearestEnd(to: gap.line.start)
            end = gap.nearestEnd(to: gap.line.end)
        } else {
            point = resolve(raw, raster: raster, on: screen, flags: flags)
            end = point
        }
        let picture = try stagedPicture(raster, on: screen)
        pointerLens = LiveLens(raster: picture.raster, source: end, local: end, screen: screen)
        highlighted = nil
        // Allow a little motion when clicking a label or the stroke itself.
        // Never impose a minimum line length in empty space or with Shift/Option.
        let nearest = line(at: position, on: screen)
        let onStroke = nearest.map { $0.line.distance(to: raw) <= screen.scale * 0.5 } ?? false
        let plain = flags.isDisjoint(with: [.shift, .option, .control])
        let radius: CGFloat = !plain ? 0 : (label != nil ? 3 : (onStroke ? 2 : 0))
        gesture = Gesture(screen: screen, picture: picture, press: position, start: point,
                          gap: gapHeld,
                          clickedID: gapHeld || !plain ? nil : (label ?? nearest?.id), clickRadius: radius, tip: end)
    }

    func drag(to position: CGPoint, flags: NSEvent.ModifierFlags = []) {
        guard let current = gesture else { return }
        pointer = position
        outside = !current.screen.contains(position)
        guard !outside, !current.gap else { return }
        if current.clickedID != nil {
            guard current.press.distance(to: position) > current.clickRadius else { return }
            gesture?.clickedID = nil
        }
        let tip = resolve(current.screen.source(position), raster: current.picture.raster,
                          on: current.screen, from: current.start.point, flags: flags)
        gesture?.tip = tip
        pointerLens = LiveLens(raster: current.picture.raster, source: tip, local: tip, screen: current.screen)
    }

    func release(at position: CGPoint, flags: NSEvent.ModifierFlags = []) {
        guard !choosingEnd else { return }
        drag(to: position, flags: flags)
        guard let completed = gesture else { return }
        // A tiny motion along the same snapped position is still a click.
        // Never absorb even a one-pixel drag when it has distinct endpoints.
        let samePoint = completed.start.point == completed.tip.point
        let click = completed.press == position || (samePoint && completed.press.distance(to: position) <= 1.5)
        if !outside, !completed.gap, completed.clickedID == nil, completed.phase == .pressed, click {
            gesture?.phase = .choosingEnd
            return
        }
        gesture = nil
        guard !outside else { pointerLens = nil; return }
        if let id = completed.clickedID {
            workingBoard?.toggleReference(id)
            return
        }
        guard !samePoint else { return }
        if workingBoard?.picture(completed.picture.id) == nil {
            guard studyScreen == nil else { return }
            if isDesktop, firstSource == nil {
                guard model.beginDesktopGroup(with: completed.picture) else { return }
            } else if !model.accept(completed.picture, select: false) { return }
            sources[completed.picture.id] = completed.screen
            if firstSource == nil { firstSource = completed.picture.id }
        } else if isDesktop {
            workingBoard?.updateBackdrop(for: completed.picture.id, with: completed.picture.raster)
        }
        if completed.gap { keptGap = true }
        let line = Segment(start: completed.start.point, end: completed.tip.point)
        if studyScreen != nil, let index = missingInset,
           SpacingStudy.matches(Reading(id: 0, source: completed.picture.id, line: line), inset: index) {
            model.board.add(line, name: SpacingStudy.names[index], studyLabel: true)
        } else {
            model.board.add(line, on: completed.picture.id)
        }
        if let id = model.board.selected?.id {
            marks[model.board.journal.sequenceID, default: [:]][id] = completed.screen
            lastDrop = (id, position)
        }
    }
}
