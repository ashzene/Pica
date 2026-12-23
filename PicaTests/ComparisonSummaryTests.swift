import XCTest
@testable import Pica

@MainActor
final class ComparisonSummaryTests: XCTestCase {
    func testAxisTargetsDoNotReportTheDistanceBetweenDifferentTargetsAsAnError() async throws {
        let model = RulerModel()
        let board = model.board
        board.clear()
        for _ in 0..<2 {
            board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
            board.add(Segment(start: .zero, end: CGPoint(x: 0, y: 52)))
        }
        XCTAssertNil(board.differenceSummary(in: .point))
        board.setTarget(try XCTUnwrap(TargetLength(20, unit: .point, vertical: 26)))
        let perfect = try XCTUnwrap(board.differenceSummary(in: .point))
        XCTAssertEqual(perfect.compared, 4)
        XCTAssertTrue(perfect.allMatch)
        XCTAssertEqual(perfect.difference, 0)
        board.nudge(dx: 0, dy: -0.25)
        model.precision = 0
        let off = try XCTUnwrap(board.differenceSummary(in: .point))
        XCTAssertEqual(off.line.id, 4)
        XCTAssertEqual(off.difference, -0.125)
        XCTAssertFalse(off.allMatch)
        board.undo()
        board.add(Segment(start: .zero, end: CGPoint(x: 7, y: 7)))
        let partial = try XCTUnwrap(board.differenceSummary(in: .point))
        XCTAssertFalse(partial.allMatch)
        XCTAssertEqual(partial.compared, 4)
        XCTAssertEqual(partial.total, 5)
        XCTAssertEqual(partial.difference, 0)
        XCTAssertNil(board.differenceSummary(in: .millimeter))
    }

    func testReferenceScaleCanBeVerifiedWithoutLeavingTheSelectedImage() async throws {
        let model = RulerModel()
        let source = model.board.current
        let estimate = Pica.Picture(name: "First", raster: source.raster, kind: .file,
                                    calibration: source.calibration, scaleHint: "Assumed")
        XCTAssertTrue(model.accept(estimate))
        let board = model.board
        let line = Segment(start: .zero, end: CGPoint(x: 20, y: 0))
        board.add(line)
        let checked = Pica.Picture(name: "Second", raster: source.raster, kind: .capture,
                                   calibration: source.calibration, scaleHint: "Test")
        XCTAssertTrue(model.accept(checked))
        board.add(line)
        board.add(line)
        board.setReference(1)
        let pending = try XCTUnwrap(board.differenceSummary(in: .point))
        XCTAssertFalse(pending.allMatch)
        XCTAssertTrue(try XCTUnwrap(board.differenceSummary(in: .pixel)).allMatch)
        XCTAssertFalse(try XCTUnwrap(board.differenceSummary(in: .css)).allMatch)
        let reference = try XCTUnwrap(pending.unverified)
        XCTAssertEqual(reference.source, estimate.id)
        let journal = board.journal
        model.verifyScale(for: reference)
        XCTAssertEqual(model.calibrationPicture.id, estimate.id)
        model.applyCalibration(source.calibration, confirmingPoints: true)
        model.sheet = nil
        XCTAssertEqual(board.currentID, checked.id)
        XCTAssertEqual(board.journal, journal)
        XCTAssertTrue(try XCTUnwrap(board.differenceSummary(in: .point)).allMatch)
    }

    func testUnverifiedReferenceAfterCSSCalibrationAndSelectiveReopen() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let raster = model.board.current.raster
        let regular = Calibration(pixelsPerPoint: 2)
        let first = Pica.Picture(name: "Screenshot", raster: raster, kind: .file, calibration: regular,
                                 scaleHint: "Assumed")
        let second = Pica.Picture(name: "Capture", raster: raster, kind: .capture, calibration: regular,
                                  scaleHint: "Known")
        XCTAssertTrue(model.accept(first))
        let board = model.board
        let line = Segment(start: .zero, end: CGPoint(x: 40, y: 0))
        board.add(line)
        let a = try XCTUnwrap(board.selected)
        var input = ScaleEntry(regular, unit: .css)
        input.known = "20"
        model.applyCalibration(try XCTUnwrap(input.calibrated(with: line.length)),
                               confirmingPoints: input.confirmsPointScale(regular))
        XCTAssertTrue(board.current.needsScaleCheck)
        XCTAssertEqual(model.caption(20), "≈ 20 pt")
        XCTAssertEqual(model.caption(nil), "—")
        model.unit = .css
        XCTAssertEqual(model.caption(20), "20 CSS px")
        model.unit = .point
        XCTAssertEqual(board.scaleToVerify(for: a, in: .point), a)
        XCTAssertNil(board.scaleToVerify(for: a, in: .css))
        XCTAssertTrue(model.accept(second))
        board.add(line)
        let b = try XCTUnwrap(board.selected)
        XCTAssertEqual(board.comparison(b, in: .point)?.difference, 0)
        XCTAssertEqual(board.scaleToVerify(for: b, in: .point), a)
        XCTAssertNil(board.scaleToVerify(for: b, in: .pixel))
        XCTAssertNil(board.scaleToVerify(for: b, in: .css))
        XCTAssertTrue(model.detail(b).contains("Estimated scale for A"))
        XCTAssertEqual(model.caption(20), "20 pt")
        board.setReference(a.id)
        let data = try MeasurementSet(board, unit: .point, including: [first.id, second.id]).encode()
        let restored = Board(try MeasurementSet(data: data), title: "Checked")
        let current = try XCTUnwrap(restored.selected)
        XCTAssertEqual(restored.scaleToVerify(for: current, in: .point)?.tag, "A")
        XCTAssertTrue(try XCTUnwrap(restored.differenceSummary(in: .css)).allMatch)
        XCTAssertFalse(try XCTUnwrap(restored.differenceSummary(in: .point)).allMatch)
        restored.setTarget(try XCTUnwrap(TargetLength(20, unit: .point)))
        let initial = try XCTUnwrap(restored.journal.readings.first)
        XCTAssertEqual(restored.scaleToVerify(for: initial, in: .pixel), initial)
        model.verifyScale(for: a)
        let checked = model.calibrationPicture.calibration
        model.applyCalibration(checked, confirmingPoints: true)
        XCTAssertEqual(board.currentID, second.id)
        XCTAssertNil(board.scaleToVerify(for: b, in: .point))
        XCTAssertEqual(board.picture(first.id)?.scaleHint, "Confirmed in Pica")
        XCTAssertTrue(try XCTUnwrap(board.differenceSummary(in: .point)).allMatch)
    }

    func testPinComparesPerImageBeforeChoosingTheLargestSignedDifference() async throws {
        let source = SpacingStudy.make().current
        func picture(_ size: CGFloat) -> Pica.Picture {
            Pica.Picture(name: "Study", raster: source.raster, kind: .file,
                         calibration: Calibration(pixelsPerPoint: size), scaleHint: "Test")
        }
        let board = Board(picture(1))
        board.add(Segment(start: .zero, end: CGPoint(x: 16, y: 0)))
        board.append(picture(2))
        board.add(Segment(start: .zero, end: CGPoint(x: 33, y: 0)))
        board.append(picture(1))
        board.add(Segment(start: .zero, end: CGPoint(x: 15, y: 0)))
        board.setReference(1)
        let snapshot = board.journal
        let points = try XCTUnwrap(board.differenceSummary(in: .point))
        XCTAssertEqual(points.compared, 2)
        XCTAssertEqual(points.total, 2)
        XCTAssertEqual(points.line.id, 3)
        XCTAssertEqual(points.difference, -1)
        let pixels = try XCTUnwrap(board.differenceSummary(in: .pixel))
        XCTAssertEqual(pixels.line.id, 2)
        XCTAssertEqual(pixels.difference, 17)
        XCTAssertEqual(board.journal, snapshot)
        board.setReference(2)
        XCTAssertEqual(board.differenceSummary(in: .point)?.difference, -1.5)
        board.setReference(nil)
        XCTAssertNil(board.differenceSummary(in: .point))
    }
}
