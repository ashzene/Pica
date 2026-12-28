import AppKit
import XCTest
@testable import Pica

@MainActor
final class WorkspaceTests: XCTestCase {
    func testPrecisionAffectsOnlyReadoutsAndPreservesSmallDifferences() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let selected = try XCTUnwrap(model.board.selected)
        let table = model.table(separator: ",")
        let journal = model.board.journal
        XCTAssertTrue(model.detail(selected).contains("+3.125%"))
        for digits in 0...6 {
            model.precision = digits
            for pad in [false, true] {
                model.trailingZeros = pad
                let suffix = pad && digits > 0 ? "." + String(repeating: "0", count: digits) : ""
                XCTAssertEqual(model.display(16), "16" + suffix + " pt")
                XCTAssertEqual(model.number(nil), "—")
                XCTAssertEqual(model.number(0, signed: true), "0" + suffix)
                XCTAssertEqual(model.number(0.0000001, signed: true), "+1e-07")
                XCTAssertEqual(model.number(-0.0000001, signed: true), "−1e-07")
                XCTAssertEqual(model.table(separator: ","), table)
                XCTAssertEqual(model.board.comparison(selected, in: .point)?.difference, 0.5)
                XCTAssertEqual(model.board.journal, journal)
            }
        }
        XCTAssertTrue(Readout.isRounded(16.5, digits: 0))
        XCTAssertFalse(Readout.isRounded(16.5, digits: 1))
        XCTAssertFalse(Readout.isRounded(0.1 + 0.2, digits: 2))
        XCTAssertFalse(Readout.isRounded(nil, digits: 3))
        XCTAssertTrue(Readout.isRounded(-0.00000012345, digits: 4))
        XCTAssertEqual(model.display(16.5), "16.500000 pt")
        XCTAssertTrue(model.detail(selected).contains("+3.125000%"))
    }

    func testRoundedLengthKeepsQuarterPixelNudgesVisibleAndCopiesExactEndpoints() async throws {
        let model = RulerModel()
        model.precision = 0
        model.showStudyDifference()
        model.board.nudge(dx: 0.25, dy: 0)
        let selected = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(model.number(model.board.length(selected, in: .point)), "17")
        XCTAssertEqual(model.caption(model.board.length(selected, in: .point)), "≈ 17 pt")
        XCTAssertEqual(model.coordinate(selected.line.end.x), "329.25")
        XCTAssertEqual(model.coordinate(340), "340")
        XCTAssertEqual(model.coordinate(15.75), "15.75")
        XCTAssertTrue(model.detail(selected).contains("(296, 480) → (329.25, 480) px"))
        let other = Segment(start: CGPoint(x: 1.123456789, y: 12), end: CGPoint(x: 41.5, y: 12))
        model.board.add(other)
        XCTAssertEqual(model.coordinate(other.start.x), "≈1.123457")
        XCTAssertTrue(model.detail(try XCTUnwrap(model.board.selected)).contains("1.123456789"))
        model.precision = 4
        model.trailingZeros = true
        XCTAssertEqual(model.coordinate(329.25), "329.2500")
        XCTAssertEqual(model.coordinate(480), "480.0000")
    }

    func testArrowPrecisionAlwaysUsesOriginalPixels() async throws {
        let model = RulerModel()
        model.selectUnit(.css)
        model.precision = 0
        for expanded in [true, false] {
            let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: expanded)
            canvas.frame = CGRect(x: 0, y: 0, width: 620, height: 380)
            canvas.refresh()
            if !expanded { canvas.zoom(factor: 3) }
            func move(_ flags: NSEvent.ModifierFlags, expected: CGFloat) throws {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                    timestamp: 0, windowNumber: 0, context: nil, characters: "\u{F703}",
                    charactersIgnoringModifiers: "\u{F703}", isARepeat: false, keyCode: 124))
                let before = try XCTUnwrap(model.board.selected).line
                XCTAssertTrue(canvas.handleKey(key))
                let after = try XCTUnwrap(model.board.selected).line
                XCTAssertEqual(after.start, before.start)
                XCTAssertEqual(after.end.x - before.end.x, expected)
                XCTAssertEqual(after.end.y, before.end.y)
                XCTAssertEqual(canvas.target?.point, after.end)
                model.board.undo()
                XCTAssertEqual(model.board.selected?.line, before)
            }
            for step in ArrowStep.allCases {
                model.arrowStep = step
                try move([], expected: step.pixels)
                try move([.shift], expected: 10)
                try move([.option], expected: 0.5)
            }
        }
    }

    private func picture(_ name: String, ppi: CGFloat? = nil) throws -> Pica.Picture {
        let raster = try Raster(width: 160, height: 100) { _ in }
        return Picture(name: name, raster: raster, kind: .file,
                       calibration: Calibration(pixelsPerPoint: 2, pixelsPerInch: ppi),
                       scaleHint: "Test")
    }

    func testCancelPhysicalUnitLeavesPriorUnitAndScaleUntouched() async throws {
        let model = RulerModel()
        model.selectUnit(.css)
        model.selectUnit(.millimeter)
        XCTAssertEqual(model.sheet, .calibration)
        XCTAssertEqual(model.calibrationUnit, .millimeter)
        XCTAssertEqual(model.unit, .css)
        model.sheet = nil
        XCTAssertEqual(model.unit, .css)
        XCTAssertNil(model.board.current.calibration.pixelsPerInch)
        XCTAssertEqual(model.calibrationUnit, .css)
        model.selectUnit(.inch)
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 160), confirmingPoints: true)
        model.sheet = nil
        XCTAssertEqual(model.unit, .inch)
        let a = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(model.board.length(a, in: .inch), 0.2)
    }

    func testCalibrateTheReferenceWithoutMovingTheCurrentLine() async throws {
        let model = RulerModel()
        let first = try picture("One")
        let second = try picture("Two", ppi: 254)
        XCTAssertTrue(model.accept(first))
        model.board.add(Segment(start: .zero, end: CGPoint(x: 50, y: 0)))
        let a = try XCTUnwrap(model.board.selected)
        model.board.setReference(a.id)
        XCTAssertTrue(model.accept(second))
        model.board.add(Segment(start: .zero, end: CGPoint(x: 100, y: 0)))
        let b = try XCTUnwrap(model.board.selected)
        model.selectUnit(.millimeter)
        XCTAssertNil(model.board.comparison(b, in: .millimeter))
        model.calibrateToCompare(b)
        XCTAssertEqual(model.calibrationPicture.id, first.id)
        XCTAssertEqual(model.calibrationReading, a)
        XCTAssertEqual(model.board.selected, b)
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 127), confirmingPoints: true)
        model.sheet = nil
        XCTAssertEqual(model.board.current.id, second.id)
        XCTAssertEqual(model.board.selected, b)
        XCTAssertEqual(model.board.comparison(b, in: .millimeter)?.difference, 0)
        XCTAssertEqual(model.board.scale(first.id)?.pixelsPerInch, 127)
        XCTAssertEqual(model.board.scale(second.id)?.pixelsPerInch, 254)
    }

    func testUndoOfReferenceScaleKeepsTheLineAndCurrentImage() async throws {
        let first = try picture("A")
        let second = try picture("B")
        let board = Board(first)
        let span = Segment(start: .zero, end: CGPoint(x: 40, y: 0))
        board.add(span)
        board.setReference(1)
        board.append(second)
        board.add(span)
        let b = try XCTUnwrap(board.selected)
        let journal = board.journal
        let scale = Calibration(pixelsPerPoint: 1, browserZoom: 1.25, rootFont: 18, pixelsPerInch: 175)
        board.updateScale(scale, for: first.id)
        XCTAssertEqual(board.comparison(b, in: .point)?.difference, -20)
        board.undo()
        XCTAssertEqual(board.journal, journal)
        XCTAssertEqual(board.currentID, second.id)
        XCTAssertEqual(board.picture(first.id)?.calibration, first.calibration)
        XCTAssertEqual(board.picture(first.id)?.scaleHint, first.scaleHint)
        XCTAssertEqual(board.picture(first.id)?.needsScaleCheck, true)
        XCTAssertEqual(board.comparison(b, in: .point)?.difference, 0)
        board.redo()
        XCTAssertEqual(board.currentID, second.id)
        XCTAssertEqual(board.picture(first.id)?.calibration, scale)
        XCTAssertEqual(board.picture(first.id)?.needsScaleCheck, false)
        board.nudge(dx: 1, dy: 0)
        board.undo()
        XCTAssertEqual(board.journal, journal)
        board.undo()
        XCTAssertEqual(board.picture(first.id)?.calibration, first.calibration)
        board.show(first.id)
        board.closeCurrent()
        XCTAssertEqual(board.currentID, second.id)
        board.redo()
        XCTAssertEqual(board.selected?.line.length, 41)
        XCTAssertFalse(board.canRedo)
        XCTAssertEqual(board.pictures.count, 1)
        XCTAssertEqual(board.current.calibration, second.calibration)
    }

    func testUndoOfVerificationAloneAndClosingAnUnrelatedImage() async throws {
        let first = try picture("First")
        let board = Board(first)
        board.updateScale(first.calibration, confirmingPoints: false)
        XCTAssertFalse(board.canUndo)
        board.updateScale(first.calibration)
        board.updateScale(first.calibration)
        XCTAssertTrue(board.canUndo)
        board.append(try picture("Unused"))
        board.closeCurrent()
        board.undo()
        XCTAssertTrue(board.current.needsScaleCheck)
        XCTAssertFalse(board.canUndo)
        board.redo()
        XCTAssertFalse(board.current.needsScaleCheck)
        board.undo()
        board.add(Segment(start: .zero, end: CGPoint(x: 12, y: 0)))
        XCTAssertFalse(board.canRedo)
    }

    func testHistoryDropsOnlyEditsOfClosedImage() async throws {
        let a = try picture("Kept")
        let b = try picture("Closing")
        let board = Board(a)
        board.add(Segment(start: .zero, end: CGPoint(x: 24, y: 0)))
        let first = try XCTUnwrap(board.selected)
        board.nudge(dx: 1, dy: 0)
        board.append(b)
        board.add(Segment(start: .zero, end: CGPoint(x: 8, y: 0)))
        board.setReference(board.selected?.id)
        board.show(a.id)
        board.nudge(dx: 16, dy: 0)
        board.undo()
        board.show(b.id)
        board.closeCurrent()
        XCTAssertNil(board.journal.fixedID)
        XCTAssertEqual(board.journal.readings.count, 1)
        XCTAssertEqual(board.selected?.line.length, 25)
        board.undo()
        XCTAssertEqual(board.selected, first)
        board.undo()
        XCTAssertFalse(board.canUndo)
        XCTAssertNil(board.selected)
        for length: CGFloat in [24, 25, 41] {
            board.redo()
            XCTAssertEqual(board.selected?.line.length, length)
            XCTAssertNil(board.journal.fixedID)
            XCTAssertEqual(board.currentID, a.id)
            XCTAssertEqual(board.journal.readings.count, 1)
        }
        XCTAssertFalse(board.canRedo)
    }

    func testCalibrateTargetKeepsTheDisplayUnit() async throws {
        let model = RulerModel()
        let selected = try XCTUnwrap(model.board.selected)
        model.selectUnit(.pixel)
        model.board.setTarget(try XCTUnwrap(TargetLength(3.2, unit: .millimeter)))
        XCTAssertNil(model.board.comparison(selected, in: .pixel))
        model.calibrateToCompare(selected)
        XCTAssertEqual(model.calibrationUnit, .millimeter)
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 254), confirmingPoints: true)
        model.sheet = nil
        XCTAssertEqual(model.unit, .pixel)
        XCTAssertEqual(model.board.comparison(selected, in: .pixel)?.difference, 0)
    }

    func testEscapeClosesOnlyTheActiveGesture() async throws {
        let model = RulerModel()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: true)
        canvas.frame = CGRect(x: 0, y: 0, width: 1240, height: 760)
        canvas.refresh()
        canvas.setGapHeld(true, at: CGPoint(x: 312, y: 480))
        XCTAssertNotNil(canvas.gap)
        XCTAssertTrue(canvas.cancelInteraction())
        XCTAssertFalse(canvas.gapHeld)
        XCTAssertNil(canvas.gap)
        canvas.beginLine(at: .midpoint)
        XCTAssertTrue(canvas.cancelInteraction())
        XCTAssertNil(canvas.anchor)
        XCTAssertFalse(canvas.cancelInteraction())
        XCTAssertEqual(model.board.journal.readings.count, 1)
    }

    func testTableCarriesExactScaleTargetAndDirection() async throws {
        let model = RulerModel()
        XCTAssertTrue(model.accept(try picture("Screenshot")))
        let segment = Segment(start: CGPoint(x: 39.75, y: 90), end: CGPoint(x: 14.5, y: 19.125))
        model.board.add(segment, name: "A\trow\nlabel")
        XCTAssertTrue(model.table(separator: ",").contains("Unverified"))
        var scale = Calibration(pixelsPerPoint: 2)
        scale.webScale = .imagePixelsPerCSSPixel(2.5)
        model.applyCalibration(scale, confirmingPoints: true)
        model.selectUnit(.css)
        let exact = segment.length / 2
        model.board.setTarget(try XCTUnwrap(TargetLength(exact, unit: .point)))
        model.precision = 1
        let lines = model.table(separator: "\t").split(separator: "\n")
        XCTAssertEqual(lines.count, 2)
        let header = lines[0].components(separatedBy: "\t")
        let row = lines[1].components(separatedBy: "\t")
        XCTAssertEqual(header.count, row.count)
        let fields = Dictionary(uniqueKeysWithValues: zip(header, row))
        XCTAssertEqual(fields["Name"], "A row label")
        XCTAssertEqual(fields["Target length"], String(Double(exact)))
        XCTAssertEqual(fields["Delta"], "0.0")
        XCTAssertEqual(fields["Delta Y (px)"], "-70.875")
        XCTAssertEqual(fields["Scale status"], "Verified")
        XCTAssertEqual(fields["Web input"], "Pixels per CSS px")
    }
}
