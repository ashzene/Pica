import AppKit
import XCTest
@testable import Pica

@MainActor
final class LiveEditingTests: XCTestCase {
    func testUndoAnUnshiftedDragRecoversTheVisibleGroupAndReference() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        let a = CGPoint(x: 31, y: 80)
        try set.session.press(at: a, on: set.screen, raster: set.raster)
        set.session.release(at: a)
        try set.drag(row: 2, width: 20)
        XCTAssertEqual(set.tags, ["C"])
        model.board.undo()
        XCTAssertEqual(set.tags, ["A", "B"])
        XCTAssertEqual(set.session.readout?.reading.tag, "B")
        XCTAssertEqual(set.session.readout?.comparison?.reference, "A")
        XCTAssertEqual(set.session.readout?.comparison?.difference, 0.5)
        model.board.redo()
        XCTAssertEqual(set.tags, ["C"])
        model.board.undo()
        try set.drag(row: 3, width: 41, adding: true)
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        XCTAssertEqual(set.session.readout?.comparison?.difference, 15)
        XCTAssertFalse(model.board.canRedo)
        set.session.clearInk()
        model.board.undo()
        XCTAssertTrue(set.tags.isEmpty)
        XCTAssertNil(set.session.readout)
    }
}

@MainActor
private struct Measurements {
    let session: LiveMeasurement
    let screen: LiveScreen
    let raster: Raster

    init(_ model: RulerModel) throws {
        model.snap = false
        session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        screen = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 160, height: 100), scale: 2)
        raster = try Raster(width: 320, height: 200) { _ in }
    }

    var tags: [String] { session.ink(on: screen).map(\.tag) }

    func drag(row: Int, width: CGFloat, adding: Bool = false) throws {
        let y = CGFloat(80 - row * 20)
        try session.press(at: CGPoint(x: 20, y: y), on: screen, raster: raster, flags: adding ? .shift : [])
        let tip = CGPoint(x: 20 + width, y: y)
        session.drag(to: tip)
        session.release(at: tip)
    }
}
