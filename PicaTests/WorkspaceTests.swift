import AppKit
import XCTest
@testable import Pica

@MainActor
final class WorkspaceTests: XCTestCase {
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
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 160))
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
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 127))
        model.sheet = nil
        XCTAssertEqual(model.board.current.id, second.id)
        XCTAssertEqual(model.board.selected, b)
        XCTAssertEqual(model.board.comparison(b, in: .millimeter)?.difference, 0)
        XCTAssertEqual(model.board.scale(first.id)?.pixelsPerInch, 127)
        XCTAssertEqual(model.board.scale(second.id)?.pixelsPerInch, 254)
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
        model.applyCalibration(Calibration(pixelsPerPoint: 2, pixelsPerInch: 254))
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
        canvas.beginAtMidpoint()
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
        model.applyCalibration(scale)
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
