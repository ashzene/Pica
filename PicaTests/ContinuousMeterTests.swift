import AppKit
import XCTest
@testable import Pica

@MainActor
final class ContinuousMeterTests: XCTestCase {
    func testPlainClicksAndDragsStayVisibleUntilExplicitlyCleared() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        let screen = try LiveScreen(id: 5, frame: CGRect(x: 0, y: 0, width: 180, height: 140), scale: 2)
        let raster = try Raster(width: 360, height: 280) { _ in }
        func click(_ x: CGFloat, _ y: CGFloat) throws {
            let p = CGPoint(x: x, y: y)
            try session.press(at: p, on: screen, raster: raster)
            session.release(at: p)
        }
        try click(30, 28)
        try click(56, 30)
        try click(30, 60)
        try click(56.5, 60)
        XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B"])
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        try click(44, 28)
        XCTAssertEqual(model.board.journal.fixed?.tag, "A")
        try session.press(at: CGPoint(x: 30, y: 90), on: screen, raster: raster)
        session.drag(to: CGPoint(x: 63, y: 134))
        XCTAssertEqual(session.ink(on: screen).count, 2)
        session.release(at: CGPoint(x: 63, y: 134))
        XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B", "C"])
        XCTAssertEqual(session.readout?.comparison?.difference, 29)
        session.allowClicksThrough(true)
        session.allowClicksThrough(false)
        XCTAssertEqual(session.ink(on: screen).count, 3)
        session.end()
        XCTAssertFalse(session.hasInk)
        XCTAssertEqual(model.board.lastLiveGroup, [1, 2, 3])
        XCTAssertEqual(model.board.journal.readings.count, 3)
    }

    func testChangingPixelsReuseOneScreenAndCancelCannotReplaceTheBackdrop() async throws {
        let model = RulerModel()
        model.snap = false
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        let screen = try LiveScreen(id: 6, frame: CGRect(x: 20, y: 40, width: 230, height: 160), scale: 2)
        let other = try LiveScreen(id: 7, frame: CGRect(x: -210, y: 40, width: 230, height: 160), scale: 2)
        let a = CGPoint(x: 25, y: 56)
        var previous: Raster?
        weak var first: Raster?
        for i in 0..<96 {
            let frame = try Raster(width: 460, height: 320) { c in
                c.setFillColor(gray: CGFloat(i) / 100, alpha: 1)
                c.fill(CGRect(x: 0, y: 0, width: 460, height: 320))
            }
            if i == 0 { first = frame }
            try live.press(at: a, on: screen, raster: frame, flags: .shift)
            live.release(at: CGPoint(x: a.x + CGFloat(i + 3), y: a.y))
            previous = frame
        }
        XCTAssertNil(first)
        XCTAssertEqual(live.ink(on: screen).count, 96)
        XCTAssertEqual(model.board.pictures.count, 1)
        XCTAssertEqual(model.usedBytes, 460 * 320 * 4)
        XCTAssertTrue(model.board.current.raster === previous)
        let next = try Raster(width: 460, height: 320) { _ in }
        try live.press(at: CGPoint(x: 50, y: 90), on: screen, raster: next)
        live.release(at: CGPoint(x: 50, y: 90))
        XCTAssertTrue(live.cancelStartPoint())
        XCTAssertTrue(model.board.current.raster === previous)
        try live.press(at: CGPoint(x: -80, y: 90), on: other, raster: next)
        live.release(at: CGPoint(x: -25, y: 90))
        XCTAssertTrue(model.board.current.raster === next)
        XCTAssertEqual(model.board.pictures.count, 2)
        XCTAssertEqual(model.usedBytes, 2 * 460 * 320 * 4)
        model.board.undo()
        XCTAssertTrue(model.board.current.raster === previous)
        XCTAssertEqual(live.ink(on: screen).first?.line.length, 6)
        XCTAssertNil(model.notice)
    }
}
