import AppKit
import XCTest
@testable import Pica

@MainActor
final class DesktopGroupTests: XCTestCase {
    private func start(_ model: RulerModel) -> LiveMeasurement {
        model.meter.screen = .stopped
        model.snap = false
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        return live
    }

    private func sample(_ screen: LiveScreen, index: Int) throws -> Raster {
        try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { c in
            c.setFillColor(gray: 0.35, alpha: 1)
            c.fill(CGRect(origin: .zero, size: screen.pixels))
            c.setFillColor(gray: 1, alpha: 1)
            c.fill(CGRect(x: 20 + index, y: 33, width: 1, height: 13))
        }
    }

    private func line(_ live: LiveMeasurement, _ screen: LiveScreen, _ frame: Raster,
                      row: CGFloat, width: CGFloat) throws {
        try live.press(at: CGPoint(x: 30, y: row), on: screen, raster: frame)
        live.release(at: CGPoint(x: 30 + width, y: row))
    }

    func testEscapeStartsTheNextGroupAtAOnlyAfterACompleteNewLine() async throws {
        let model = RulerModel()
        let display = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 360, height: 250), scale: 2)
        let original = try sample(display, index: 0)
        let live = start(model)
        try line(live, display, original, row: 48, width: 26)
        try line(live, display, original, row: 130, width: 26.5)
        model.board.setReference(1)
        let id = model.board.id
        let first = model.board.journal
        model.liveControl.finish()
        XCTAssertEqual(model.board.lastLiveGroup, [1, 2])
        XCTAssertEqual(model.sets.count, 1)
        let canceled = start(model)
        let p = CGPoint(x: 80, y: 140)
        try canceled.press(at: p, on: display, raster: original)
        canceled.release(at: p)
        canceled.drag(to: CGPoint(x: 106, y: 142))
        XCTAssertEqual(canceled.readout?.reading.tag, "A")
        XCTAssertNil(canceled.readout?.comparison)
        model.liveControl.finish()
        XCTAssertEqual(model.sets.count, 1)
        XCTAssertEqual(model.board.id, id)
        XCTAssertEqual(model.board.journal, first)
        let next = start(model)
        try line(next, display, sample(display, index: 1), row: 85, width: 20)
        XCTAssertEqual(next.ink(on: display).map(\.tag), ["A"])
        XCTAssertNil(next.readout?.comparison)
        XCTAssertEqual(model.sets.count, 2)
        XCTAssertNotEqual(id, model.board.id)
        model.liveControl.finish()
        let saved = try XCTUnwrap(model.sets.first)
        model.activate(saved)
        XCTAssertEqual(model.board.id, id)
        XCTAssertEqual(model.board.journal, first)
        XCTAssertTrue(model.board.current.raster.matches(original))
        XCTAssertEqual(model.board.lastLiveGroup, [1, 2])
        model.board.undo()
        XCTAssertNil(model.board.journal.fixedID)
        model.board.redo()
        XCTAssertEqual(model.board.journal, first)
        XCTAssertTrue(try model.library.store.list().isEmpty)
    }
}
