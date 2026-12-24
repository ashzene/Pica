import AppKit
import XCTest
@testable import Pica

@MainActor
final class LiveWebTests: XCTestCase {
    func testOnePixelWebDifferenceIsExactEvenForLongLinesAndMixedDisplays() async throws {
        let standard = UUID(), retina = UUID()
        let scales = [standard: Calibration(pixelsPerPoint: 1, browserZoom: 1.25),
                      retina: Calibration(pixelsPerPoint: 2, browserZoom: 1.25)]
        for size: CGFloat in [32, 65_534] {
            for source in [retina, standard] {
                var journal = Journal()
                let base = source == retina ? size : size / 2
                journal.add(Segment(start: .zero, end: CGPoint(x: base, y: 0)), source: source)
                let plus = try XCTUnwrap(journal.add(
                    Segment(start: .zero, end: CGPoint(x: size + 1, y: 0)), source: retina))
                let minus = try XCTUnwrap(journal.add(
                    Segment(start: .zero, end: CGPoint(x: size, y: 0)), source: retina))
                for (line, difference): (Reading, CGFloat) in [(plus, 0.4), (minus, -0.4)] {
                    let result = try XCTUnwrap(journal.comparison(for: line, unit: .css) { scales[$0] })
                    XCTAssertEqual(result.difference, difference)
                    XCTAssertFalse(Readout.isRounded(result.difference, digits: 1))
                    // Even at zero requested decimals Pica preserves a sub-unit difference
                    // that would otherwise be printed as zero.
                    XCTAssertFalse(Readout.isRounded(result.difference, digits: 0))
                }
                journal.useTarget(try XCTUnwrap(TargetLength(size / 2.5, unit: .css)))
                XCTAssertEqual(journal.comparison(for: plus, unit: .css) { scales[$0] }?.difference, 0.4)
                XCTAssertEqual(journal.comparison(for: plus, unit: .pixel) { scales[$0] }?.difference, 1)
                XCTAssertEqual(journal.comparison(for: minus, unit: .css) { scales[$0] }?.difference, 0)
            }
        }
    }

    func testRangeAndTargetPreviewUseTheSamePixelDifference() async throws {
        let first = Picture(name: "1×", raster: try Raster(width: 40, height: 40) { _ in }, kind: .capture,
                            calibration: Calibration(pixelsPerPoint: 1, browserZoom: 1.25), scaleHint: "")
        let second = Picture(name: "2×", raster: try Raster(width: 80, height: 80) { _ in }, kind: .capture,
                             calibration: Calibration(pixelsPerPoint: 2, browserZoom: 1.25), scaleHint: "")
        let board = Board(first)
        XCTAssertNil(board.lengthRange(in: .css))
        let a = Segment(start: .zero, end: CGPoint(x: 16, y: 0))
        let b = Segment(start: .zero, end: CGPoint(x: 33, y: 0))
        board.add(a)
        XCTAssertEqual(board.lengthRange(in: .css), 0)
        board.append(second)
        board.add(b)
        XCTAssertEqual(board.lengthRange(in: .css), 0.4)
        XCTAssertEqual(board.lengthRange(in: .point), 0.5)
        XCTAssertEqual(board.lengthRange(in: .pixel), 17)
        XCTAssertNil(board.lengthRange(in: .millimeter))
        let target = try XCTUnwrap(TargetLength(12.8, unit: .css))
        board.setTarget(target)
        XCTAssertEqual(target.difference(for: b, in: .css, scale: second.calibration), 0.4)
        XCTAssertEqual(board.differenceSummary(in: .css)?.difference, 0.4)
        XCTAssertTrue(Readout.isRounded(board.length(try XCTUnwrap(board.selected), in: .css), digits: 0))
    }

    func testFractionalDifferenceSurvivesPageZoomAndDisplayRounding() async throws {
        let source = UUID()
        let scale = Calibration(pixelsPerPoint: 2, browserZoom: 1.1)
        var journal = Journal()
        journal.add(Segment(start: .zero, end: CGPoint(x: 32, y: 0)), source: source)
        let fraction = try XCTUnwrap(journal.add(
            Segment(start: .zero, end: CGPoint(x: 32.0000001, y: 0)), source: source))
        let result = try XCTUnwrap(journal.comparison(for: fraction, unit: .css) { _ in scale })
        XCTAssertGreaterThan(result.difference, 0)
        XCTAssertEqual(result.difference, 0.0000001 / 2.2, accuracy: 1e-14)
        XCTAssertTrue(Readout.isRounded(result.difference, digits: 6))
    }

    func testChangingPageZoomIsAtomicAndDoesNotModifyEarlierScreenshotsOrPixels() async throws {
        let model = RulerModel()
        model.snap = false
        model.selectUnit(.css)
        let old = Picture(name: "Previous", raster: try Raster(width: 80, height: 80) { _ in }, kind: .capture,
                          calibration: Calibration(pixelsPerPoint: 1, browserZoom: 1.5), scaleHint: "Previous")
        XCTAssertTrue(model.accept(old))
        let previous = try XCTUnwrap(model.personal)
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        XCTAssertEqual(session.pageZoomLabel, "100%")
        let left = try LiveScreen(id: 1, frame: CGRect(x: -250, y: 0, width: 250, height: 120), scale: 1)
        let right = try LiveScreen(id: 2, frame: CGRect(x: 0, y: 0, width: 250, height: 120), scale: 2)
        let first = try Raster(width: 250, height: 120) { _ in }
        let second = try Raster(width: 500, height: 240) { _ in }
        try session.press(at: CGPoint(x: -230, y: 20), on: left, raster: first)
        session.release(at: CGPoint(x: -130, y: 20))
        try session.press(at: CGPoint(x: 30, y: 40), on: right, raster: second, flags: .shift)
        session.release(at: CGPoint(x: 155, y: 40))
        let board = model.board
        let lines = board.journal
        let original = board.pictures.map(\.id)
        XCTAssertEqual(session.readout?.comparison?.difference, 25)
        session.setPageZoom(percent: 125)
        XCTAssertEqual(session.pageZoomLabel, "125%")
        XCTAssertEqual(session.readout?.length, 100)
        XCTAssertEqual(session.readout?.comparison?.difference, 20)
        XCTAssertEqual(board.pictures.map(\.id), original)
        XCTAssertEqual(board.pictures.map { $0.calibration.webScaleLabel }, ["125%", "125%"])
        XCTAssertEqual(model.sets.count, 2)
        XCTAssertEqual(previous.pictures.map { $0.calibration.webScaleLabel }, ["150%"])
        XCTAssertTrue(previous.current.raster === old.raster)
        XCTAssertEqual(board.journal, lines)
        XCTAssertTrue(board.history.undoScale)
        XCTAssertTrue(board.current.raster === second)
        model.lensPower = 64
        session.inspecting = true
        XCTAssertEqual(session.readout?.length, 100)
        board.undo()
        XCTAssertEqual(board.pictures.map { $0.calibration.webScaleLabel }, ["100%", "100%"])
        XCTAssertEqual(previous.current.calibration.webScaleLabel, "150%")
        XCTAssertEqual(session.readout?.length, 125)
        XCTAssertEqual(session.readout?.comparison?.difference, 25)
        XCTAssertEqual(board.journal, lines)
        board.redo()
        XCTAssertEqual(session.pageZoomLabel, "125%")
        XCTAssertEqual(session.readout?.length, 100)
        model.selectUnit(.pixel)
        XCTAssertEqual(session.readout?.length, 250)
        model.selectUnit(.point)
        XCTAssertEqual(session.readout?.length, 125)
        model.selectUnit(.rem)
        XCTAssertEqual(session.readout?.length, 6.25)
        model.selectUnit(.pica)
        XCTAssertEqual(session.readout?.length, 6.25)
        model.selectUnit(.css)
        let third = try Raster(width: 500, height: 240) { context in
            context.setFillColor(gray: 0.5, alpha: 1)
            context.fill(CGRect(x: 1, y: 1, width: 4, height: 4))
        }
        try session.press(at: CGPoint(x: 30, y: 80), on: right, raster: third, flags: .shift)
        session.release(at: CGPoint(x: 130, y: 80))
        XCTAssertEqual(session.readout?.length, 80)
        XCTAssertEqual(session.readout?.comparison?.difference, -20)
        XCTAssertEqual(board.current.calibration.webScaleLabel, "125%")
        let selection = try XCTUnwrap(model.prepareSaveSelection())
        selection.chooseGroup()
        let data = try MeasurementSet(board, unit: .css, including: selection.included, lines: selection.selectedLines).encode()
        let reopened = Board(try MeasurementSet(data: data), title: "Web")
        XCTAssertEqual(reopened.pictures.count, 2)
        XCTAssertEqual(reopened.pictures.map { $0.calibration.webScaleLabel }, ["125%", "125%"])
        XCTAssertEqual(reopened.journal.readings.map { reopened.length($0, in: .css) }, [80, 100, 80])
        XCTAssertEqual(LiveMeasurement(model: model).pageZoomLabel, "100%")
    }

    func testPageZoomBeforeDrawingAppliesToPreviewsAndIgnoresChangesDuringADrag() async throws {
        let model = RulerModel()
        model.snap = false
        model.selectUnit(.css)
        let live = LiveMeasurement(model: model)
        model.live = live
        live.isStarting = false
        let screen = try LiveScreen(id: 3, frame: CGRect(x: 0, y: 0, width: 260, height: 100), scale: 2)
        let image = try Raster(width: 520, height: 200) { _ in }
        live.setPageZoom(percent: 0)
        XCTAssertEqual(live.pageZoomLabel, "100%")
        live.setPageZoom(percent: 125)
        XCTAssertEqual(live.pageZoomLabel, "125%")
        try live.press(at: CGPoint(x: 20, y: 60), on: screen, raster: image)
        live.drag(to: CGPoint(x: 145, y: 60))
        XCTAssertEqual(live.readout?.length, 100)
        live.setPageZoom(percent: 200)
        XCTAssertEqual(live.pageZoomLabel, "125%")
        live.release(at: CGPoint(x: 145, y: 60))
        XCTAssertEqual(live.readout?.length, 100)
        let board = model.board
        XCTAssertFalse(board.history.undoScale)
        live.setPageZoom(percent: 125)
        XCTAssertFalse(board.history.undoScale)
        live.setPageZoom(percent: 200)
        XCTAssertTrue(board.history.undoScale)
        XCTAssertEqual(live.readout?.length, 62.5)
        board.undo()
        XCTAssertEqual(live.pageZoomLabel, "125%")
        XCTAssertEqual(live.readout?.length, 100)
    }

    func testClosingOnePictureKeepsScaleUndoForTheRemainingPicture() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        model.live = live
        live.isStarting = false
        for shade: CGFloat in [0, 1] {
            let screen = try LiveScreen(id: 4 + UInt32(shade), frame: CGRect(x: 0, y: 0, width: 130, height: 60), scale: 2)
            let image = try Raster(width: 260, height: 120) {
                $0.setFillColor(gray: shade, alpha: 1)
                $0.fill(CGRect(x: 0, y: 0, width: 260, height: 120))
            }
            try live.press(at: CGPoint(x: 10, y: 30), on: screen, raster: image, flags: .shift)
            live.release(at: CGPoint(x: 110, y: 30))
        }
        live.setPageZoom(percent: 125)
        model.liveControl.finish()
        model.closePicture()
        let board = model.board
        XCTAssertEqual(board.pictures.count, 1)
        XCTAssertEqual(board.current.calibration.webScaleLabel, "125%")
        board.undo()
        XCTAssertEqual(board.current.calibration.webScaleLabel, "100%")
        board.redo()
        XCTAssertEqual(board.current.calibration.webScaleLabel, "125%")
        XCTAssertEqual(board.pictures.count, 1)
    }
}
