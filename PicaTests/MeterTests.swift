import AppKit
import XCTest
@testable import Pica

@MainActor
final class MeterTests: XCTestCase {
    private let aperture = CGRect(x: 0, y: 0, width: 166, height: 132)

    private func meter(_ model: RulerModel) -> RulerCanvas {
        let view = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false, compact: true)
        model.workCanvas = view
        view.frame = aperture
        view.refresh()
        return view
    }

    /// Wait for the single coalesced meter update, not a display refresh.
    private func observe(_ model: RulerModel, until ready: (MeterReading) -> Bool) async throws {
        for _ in 0..<80 {
            if ready(model.meterReading) { return }
            try await Task.sleep(for: .milliseconds(2))
        }
        XCTFail("Meter still shows \(model.meterReading)")
    }

    func testMagnificationIsInBackingPixelsAtBothScales() async throws {
        let size = CGSize(width: 1240, height: 760)
        let line = Segment(start: CGPoint(x: 296, y: 480), end: CGPoint(x: 329, y: 480))
        for backing: CGFloat in [1, 2] {
            for power in MeterState.powers where power > 0 {
                for end in Segment.End.allCases {
                    let v = Viewport.magnified(size, inside: aperture, displayScale: backing,
                                               power: power, line: line, active: end)
                    XCTAssertEqual(v.scale * backing, power)
                    XCTAssertEqual(v.view(line.start).distance(to: v.view(line.end)) * backing, 33 * power)
                    XCTAssertTrue(aperture.insetBy(dx: 6, dy: 6).contains(v.view(line[end])))
                    XCTAssertEqual(v.source(v.view(line[end])), line[end])
                    XCTAssertEqual(v.origin.x * backing, (v.origin.x * backing).rounded())
                    XCTAssertEqual(v.origin.y * backing, (v.origin.y * backing).rounded())
                }
            }
        }
    }

    func testLineShortcutsRevealOffscreenAnchorsAtTheCurrentMagnification() throws {
        let model = RulerModel()
        model.showStudyDifference()
        let line = Segment(start: CGPoint(x: 101.5, y: 202), end: CGPoint(x: 502, y: 308.25))
        model.board.add(line)
        model.board.activeEnd = .start
        let view = meter(model)
        for action in LineAnchor.allCases {
            model.meter.power = 4
            view.focusMeter()
            let before = try XCTUnwrap(view.viewport)
            let point = action == .midpoint ? CGPoint(x: 301.75, y: 255.125) : line.end
            XCTAssertFalse(aperture.contains(before.view(point)))
            view.beginLine(at: action)
            view.refresh()
            let shown = try XCTUnwrap(view.viewport)
            XCTAssertEqual(shown.scale, before.scale)
            XCTAssertEqual(view.anchor, point)
            XCTAssertEqual(view.target?.point, point)
            XCTAssertTrue(aperture.contains(shown.view(point)))
            view.zoom(factor: 1.25)
            let zoomed = try XCTUnwrap(view.viewport)
            XCTAssertTrue(aperture.contains(zoomed.view(point)))
            XCTAssertEqual(zoomed.origin.x * 2, (zoomed.origin.x * 2).rounded())
            XCTAssertEqual(zoomed.origin.y * 2, (zoomed.origin.y * 2).rounded())
            XCTAssertTrue(view.cancelInteraction())
            XCTAssertEqual(model.board.activeEnd, .start)
            XCTAssertEqual(model.board.selected?.line, line)
            XCTAssertTrue(aperture.contains(try XCTUnwrap(view.viewport).view(line.start)))
        }
    }

    func testComparisonDoesNotResetChosenMagnification() async throws {
        let model = RulerModel()
        let view = meter(model)
        XCTAssertTrue(model.meter.compact)
        XCTAssertFalse(view.hasRulers)
        for _ in 0..<3 { view.zoom(factor: 1.25) }
        let before = model.meter.power
        XCTAssertEqual(before, 12)
        model.showStudyDifference()
        view.refresh()
        XCTAssertEqual(model.meter.power, before)
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
        XCTAssertEqual(model.meterReading.point, CGPoint(x: 329, y: 480))
        let point = try XCTUnwrap(model.meterReading.point)
        XCTAssertTrue(aperture.contains(try XCTUnwrap(view.viewport).view(point)))
        view.fit()
        XCTAssertTrue(view.isFitted)
        XCTAssertEqual(model.meter.power, 0)
        view.zoomToSelection()
        XCTAssertFalse(view.isFitted)
        XCTAssertEqual(model.meter.power, 4)
        XCTAssertEqual(model.board.selected?.line.length, 33)
    }

    func testDraftPreviewUsesLastLineThenPinThenAxisTargetWithoutCommitting() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let view = meter(model)
        let v = try XCTUnwrap(view.viewport)
        let board = model.board
        let history = board.journal
        view.anchor = CGPoint(x: 296, y: 480)
        view.updateTarget(at: v.view(CGPoint(x: 331, y: 480)), flags: .option)
        try await observe(model) { $0.isPreview }
        XCTAssertEqual(model.meterReading.line?.id, board.journal.nextID)
        XCTAssertEqual(model.meterReading.comparison?.reference, "B")
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        XCTAssertEqual(board.journal, history)
        board.setReference(1)
        XCTAssertEqual(model.meterReading.comparison?.reference, "A")
        XCTAssertEqual(model.meterReading.comparison?.difference, 1.5)
        board.setTarget(try XCTUnwrap(TargetLength(20, unit: .point, vertical: 26)))
        XCTAssertEqual(model.meterReading.comparison?.difference, -2.5)
        model.selectUnit(.pixel)
        XCTAssertEqual(model.meterReading.comparison?.difference, -5)
        view.cancelDraft()
        view.hideCursorInfo()
        try await observe(model) { !$0.isPreview }
        XCTAssertEqual(board.journal.readings, history.readings)
        XCTAssertEqual(model.meterReading.line, history.selection)
    }

    func testEditingAndCancellingKeepsReferenceAndHistory() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let view = meter(model)
        let v = try XCTUnwrap(view.viewport)
        let original = model.board.journal
        let selection = try XCTUnwrap(original.selection)
        view.anchor = selection.line.start
        view.editing = (selection.id, .end)
        view.updateTarget(at: v.view(CGPoint(x: 330, y: 480)), flags: .option)
        try await observe(model) { $0.isPreview }
        XCTAssertEqual(model.meterReading.line?.id, selection.id)
        XCTAssertEqual(model.meterReading.line?.line.length, 34)
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        model.showMeter(false)
        XCTAssertTrue(model.meter.compact)
        XCTAssertTrue(view.cancelInteraction())
        try await observe(model) { !$0.isPreview }
        XCTAssertEqual(model.meterReading.line, selection)
        XCTAssertEqual(model.board.journal, original)
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
    }

    func testScreenGapDoesNotTurnIntoASecondPreviewAfterClick() async throws {
        let model = RulerModel()
        let view = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: true)
        model.inOverlay = true
        model.fullCanvas = view
        view.frame = CGRect(x: 0, y: 0, width: 1240, height: 760)
        view.refresh()
        view.setGapHeld(true, at: CGPoint(x: 312, y: 480))
        try await observe(model) { $0.isPreview }
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
        view.keepGap()
        try await observe(model) { !$0.isPreview }
        XCTAssertNil(view.previewGap)
        XCTAssertEqual(model.meterReading.line?.tag, "B")
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
        view.setGapHeld(false)
        XCTAssertEqual(model.board.journal.readings.count, 2)
    }

    func testMeasurementSurvivesViewChangesAndNudgingAtFractionalPrecision() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let board = model.board
        board.setReference(1)
        board.activeEnd = .start
        model.precision = 6
        model.trailingZeros = true
        model.selectUnit(.pixel)
        board.nudge(dx: -0.25, dy: 0)
        let snapshot = board.journal
        for _ in 0..<4 {
            model.showMeter(false)
            XCTAssertFalse(model.meter.compact)
            XCTAssertTrue(model.inspector)
            model.showMeter(true)
            XCTAssertTrue(model.meter.compact)
            XCTAssertTrue(model.board === board)
            XCTAssertEqual(board.journal, snapshot)
            XCTAssertEqual(model.precision, 6)
            XCTAssertEqual(model.number(model.meterReading.comparison?.difference), "1.250000")
            XCTAssertEqual(model.meterReading.point, CGPoint(x: 295.75, y: 480))
        }
        board.undo()
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        board.redo()
        XCTAssertEqual(board.journal, snapshot)
    }

    func testCompactDoesNotReusePointerFromAnotherImage() async throws {
        let model = RulerModel()
        let view = meter(model)
        view.inspectEndpoint()
        try await observe(model) { $0.inspectedEnd == .end }
        let current = model.board.current
        XCTAssertTrue(model.accept(Picture(name: "Other", raster: current.raster, kind: .file,
                                           calibration: Calibration(pixelsPerPoint: 1), scaleHint: "Test")))
        XCTAssertNil(model.meterReading.line)
        XCTAssertNil(model.meterReading.point)
        XCTAssertNil(model.meterReading.comparison)
        view.refresh()
        XCTAssertTrue(view.isFitted)
    }

    func testForwardedMouseMoveOutsideMeterCannotReplaceEndpointWithHiddenPixels() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 452, height: 188),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let view = meter(model)
        view.setFrameOrigin(CGPoint(x: 18, y: 36))
        window.contentView?.addSubview(view)
        view.refresh()
        let v = try XCTUnwrap(view.viewport)
        let selected = try XCTUnwrap(model.board.selected)
        let snapshot = model.board.journal
        func move(to local: CGPoint) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: .mouseMoved, location: view.convert(local, to: nil),
                modifierFlags: .option, timestamp: 0, windowNumber: window.windowNumber,
                context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
            view.mouseMoved(with: event)
        }
        let hover = CGPoint(x: 312, y: 480)
        try move(to: v.view(hover))
        try await observe(model) { $0.point == hover }
        // The magnified image extends under the readout, beyond its visible aperture.
        let readout = CGPoint(x: 247, y: 60)
        XCTAssertTrue(v.imageRect.contains(readout))
        XCTAssertFalse(view.bounds.contains(readout))
        try move(to: readout)
        XCTAssertNil(view.pointer)
        XCTAssertNil(view.target)
        try await observe(model) { $0.point == selected.line.end && $0.hit == nil }
        model.language = .english
        model.board.activeEnd = .start
        view.refresh()
        try move(to: CGPoint(x: -15, y: 48))
        XCTAssertNil(view.target)
        XCTAssertEqual(model.meterReading.point, selected.line.start)
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
        XCTAssertEqual(model.board.journal, snapshot)
    }

    func testRealCanvasDragEditsOnePixelAndUndoRestoresIt() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let container = CanvasContainer(model: model, fullScreen: false, compact: true)
        let window = NSWindow(contentRect: aperture, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = container
        container.frame = aperture
        container.layoutSubtreeIfNeeded()
        let view = container.canvas
        view.refresh()
        let v = try XCTUnwrap(view.viewport)
        let board = model.board
        let original = board.journal
        let end = try XCTUnwrap(board.selected?.line.end)
        let oneMore = CGPoint(x: end.x + 1, y: end.y)
        func event(_ type: NSEvent.EventType, _ point: CGPoint) throws -> NSEvent {
            let location = view.convert(v.view(point), to: nil)
            return try XCTUnwrap(NSEvent.mouseEvent(with: type, location: location, modifierFlags: .option,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                clickCount: 1, pressure: 1))
        }
        view.mouseDown(with: try event(.leftMouseDown, end))
        view.mouseDragged(with: try event(.leftMouseDragged, oneMore))
        try await observe(model) { $0.isPreview }
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        XCTAssertEqual(board.journal, original)
        view.mouseUp(with: try event(.leftMouseUp, oneMore))
        try await observe(model) { !$0.isPreview }
        XCTAssertEqual(board.selected?.line.end, oneMore)
        XCTAssertEqual(board.selected?.line.length, 34)
        XCTAssertEqual(board.journal.readings.count, 2)
        board.undo()
        XCTAssertEqual(board.journal, original)
    }

    func testDraftAcrossDifferentSourcesConvertsEachImageIndependently() async throws {
        let model = RulerModel()
        let raster = model.practice.current.raster
        for scale: CGFloat in [2, 1] {
            XCTAssertTrue(model.accept(Picture(name: "Fixture", raster: raster, kind: .capture,
                calibration: Calibration(pixelsPerPoint: scale), scaleHint: "Test")))
            if scale == 2 {
                model.board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
            }
        }
        let selected = Segment(start: .zero, end: CGPoint(x: 21, y: 0))
        model.meter.tracking = .init(source: model.board.currentID, hit: nil, draft: selected, editing: nil, gap: false)
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        model.selectUnit(.pixel)
        XCTAssertEqual(model.meterReading.comparison?.difference, -19)
        XCTAssertEqual(model.board.journal.readings.count, 1)
        XCTAssertNil(model.board.selected)
    }

    func testRoundedRowAndPickerKeepExactQuarterPointDifference() async throws {
        let model = RulerModel()
        model.precision = 0
        let board = model.board
        board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
        let base = try XCTUnwrap(board.selected)
        board.add(Segment(start: .zero, end: CGPoint(x: 39.5, y: 0)))
        let line = try XCTUnwrap(board.selected)
        let delta = try XCTUnwrap(board.comparison(line, in: .point))
        XCTAssertEqual(model.lengthText(base, includeUnit: false), "20")
        XCTAssertEqual(model.lengthText(line, includeUnit: false), "≈20")
        XCTAssertEqual(model.lengthText(line), "≈ 20 pt")
        XCTAssertEqual(model.differenceText(delta.difference, for: line), "−0.25 pt")
        XCTAssertEqual(model.differenceText(delta.difference, for: line, includeUnit: false), "−0.25")
        XCTAssertTrue(model.detail(line).contains("≈ 20 pt"))
        model.precision = 2
        XCTAssertEqual(model.lengthText(line), "19.75 pt")
        XCTAssertEqual(model.lengthText(base), "20 pt")
        XCTAssertEqual(model.differenceText(-1.2345, for: line), "≈ −1.23 pt")
    }

    func testEstimateOnAnotherSourceAffectsOnlyTheComparisonIncludingLiveDraft() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let raster = model.practice.current.raster
        let calibration = Calibration(pixelsPerPoint: 2)
        XCTAssertTrue(model.accept(Picture(name: "A", raster: raster, kind: .file,
                                           calibration: calibration, scaleHint: "Estimated")))
        let board = model.board
        board.add(Segment(start: .zero, end: CGPoint(x: 64, y: 0)))
        let reference = try XCTUnwrap(board.selected)
        board.setReference(reference.id)
        XCTAssertTrue(model.accept(Picture(name: "B", raster: raster, kind: .capture,
                                           calibration: calibration, scaleHint: "Known")))
        let segment = Segment(start: .zero, end: CGPoint(x: 13, y: 0))
        model.meter.tracking = .init(source: board.currentID, hit: nil, draft: segment, editing: nil, gap: false)
        let draft = try XCTUnwrap(model.meterReading.line)
        let delta = try XCTUnwrap(model.meterReading.comparison)
        XCTAssertEqual(model.lengthText(reference), "≈ 32 pt")
        XCTAssertEqual(model.lengthText(draft), "6.5 pt")
        XCTAssertEqual(model.differenceText(delta.difference, for: draft), "≈ −25.5 pt")
        model.meter.tracking = nil
        board.add(segment)
        let b = try XCTUnwrap(board.selected)
        XCTAssertEqual(model.lengthText(b, includeUnit: false), "6.5")
        XCTAssertEqual(model.differenceText(delta.difference, for: b, includeUnit: false), "≈−25.5")
        XCTAssertTrue(model.detail(b).contains("vs A   ≈ −25.5 pt"))
        model.selectUnit(.pixel)
        XCTAssertEqual(model.lengthText(reference), "64 px")
        let pixels = try XCTUnwrap(model.meterReading.comparison)
        XCTAssertEqual(model.differenceText(pixels.difference, for: b), "−51 px")
        model.selectUnit(.point)
        model.verifyScale(for: reference)
        model.applyCalibration(calibration, confirmingPoints: true)
        XCTAssertEqual(model.differenceText(delta.difference, for: b), "−25.5 pt")
    }

    func testPixelLengthRemainsExactWhenTargetDependsOnUnverifiedPoints() async throws {
        let model = RulerModel()
        let raster = model.practice.current.raster
        XCTAssertTrue(model.accept(Picture(name: "Screenshot", raster: raster, kind: .file,
            calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Estimated")))
        let board = model.board
        board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
        board.setTarget(try XCTUnwrap(TargetLength(20, unit: .point)))
        model.selectUnit(.pixel)
        let line = try XCTUnwrap(board.selected)
        let delta = try XCTUnwrap(model.meterReading.comparison)
        XCTAssertEqual(model.lengthText(line), "40 px")
        XCTAssertEqual(model.differenceText(delta.difference, for: line), "≈ 0 px")
        board.setTarget(try XCTUnwrap(TargetLength(40, unit: .pixel)))
        XCTAssertEqual(model.differenceText(delta.difference, for: line), "0 px")
    }

    func testPlacementClampsToAvailableScreenIncludingNegativeOrigins() async {
        for area in [CGRect(x: -1512, y: 25, width: 1512, height: 895),
                     CGRect(x: 0, y: -800, width: 900, height: 720)] {
            for point in [CGPoint(x: -6050, y: 1360), CGPoint(x: 4321, y: -1920), .zero] {
                for size in [CGSize(width: MeterState.width, height: 240), MeterState.expanded] {
                    let placed = MeterState.placed(size: size, topLeft: point, inside: area)
                    XCTAssertTrue(area.contains(placed))
                    XCTAssertEqual(placed.width, min(area.width, size.width))
                    XCTAssertEqual(placed.height, min(area.height, size.height))
                }
            }
        }
    }
}
