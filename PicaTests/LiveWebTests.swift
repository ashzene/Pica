import AppKit
import XCTest
@testable import Pica

@MainActor
final class LiveWebTests: XCTestCase {
    func testChangingPageZoomIsAtomicAndDoesNotModifyEarlierScreenshotsOrPixels() async throws {
        let model = RulerModel()
        model.snap = false
        model.selectUnit(.css)
        let old = Picture(name: "Previous", raster: try Raster(width: 80, height: 80) { _ in }, kind: .capture,
                          calibration: Calibration(pixelsPerPoint: 1, browserZoom: 1.5), scaleHint: "Previous")
        XCTAssertTrue(model.accept(old))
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
        XCTAssertEqual(board.pictures.map { $0.calibration.webScaleLabel }, ["150%", "125%", "125%"])
        XCTAssertEqual(board.journal, lines)
        XCTAssertTrue(board.history.undoScale)
        XCTAssertTrue(board.current.raster === second)
        model.lensPower = 64
        session.inspecting = true
        XCTAssertEqual(session.readout?.length, 100)
        board.undo()
        XCTAssertEqual(board.pictures.map { $0.calibration.webScaleLabel }, ["150%", "100%", "100%"])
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
        XCTAssertEqual(reopened.pictures.count, 3)
        XCTAssertEqual(reopened.pictures.map { $0.calibration.webScaleLabel }, ["125%", "125%", "125%"])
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
        let screen = try LiveScreen(id: 4, frame: CGRect(x: 0, y: 0, width: 130, height: 60), scale: 2)
        for shade: CGFloat in [0, 1] {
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
