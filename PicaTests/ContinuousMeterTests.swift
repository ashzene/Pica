import AppKit
import XCTest
@testable import Pica

@MainActor
final class ContinuousMeterTests: XCTestCase {
    func testTurningOffEdgeSnapKeepsTwoClickAlignmentAndLetsDragsStayFree() async throws {
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 120, height: 120), scale: 2)
        let raster = try Raster(width: 240, height: 240) { _ in }
        let start = CGPoint(x: 40, y: 40)
        for target in [CGPoint(x: 70, y: 41), CGPoint(x: 39, y: 70)] {
            for clicks in [false, true] {
                for flags: NSEvent.ModifierFlags in [[], .option] {
                    for straighten in [false, true] {
                        let model = RulerModel()
                        model.snap = false
                        model.straighten = straighten
                        let live = LiveMeasurement(model: model)
                        try live.press(at: start, on: screen, raster: raster)
                        if clicks { live.release(at: start) }
                        live.drag(to: target, flags: flags)
                        let length: CGFloat = clicks && straighten && flags.isEmpty ? 30 : hypot(30, 1)
                        let preview = try XCTUnwrap(live.readout)
                        XCTAssertEqual(preview.length, length)
                        if clicks { try live.press(at: target, on: screen, raster: raster, flags: flags) }
                        live.release(at: target, flags: flags)
                        XCTAssertEqual(model.personal?.selected?.line, preview.reading.line)
                        XCTAssertEqual(live.readout?.length, length)
                    }
                }
            }
        }
    }

    func testClickDiagonalsKeepBothCoordinatesInEveryDirectionAndScale() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 7, frame: CGRect(x: -320, y: -100, width: 320, height: 200), scale: scale)
            let raster = try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { _ in }
            let a = CGPoint(x: -160, y: 0)
            for offset in [CGPoint(x: 25, y: 25), CGPoint(x: -25, y: 25), CGPoint(x: 25, y: -25),
                           CGPoint(x: -25, y: -25), CGPoint(x: 1 / scale, y: 1 / scale),
                           CGPoint(x: 120, y: 7), CGPoint(x: -7, y: -80)] {
                let model = RulerModel()
                let live = LiveMeasurement(model: model)
                let b = CGPoint(x: a.x + offset.x, y: a.y + offset.y)
                try live.press(at: a, on: screen, raster: raster)
                live.release(at: a)
                live.drag(to: CGPoint(x: a.x + 30, y: 1))
                XCTAssertEqual(live.readout?.length, 30)
                live.drag(to: b)
                let preview = try XCTUnwrap(live.readout)
                XCTAssertEqual(preview.reading.line, Segment(start: screen.source(a), end: screen.source(b)))
                XCTAssertEqual(try XCTUnwrap(preview.length), hypot(offset.x, offset.y), accuracy: 1e-10)
                try live.press(at: b, on: screen, raster: raster)
                live.release(at: b)
                XCTAssertEqual(model.personal?.selected?.line, preview.reading.line)
                model.selectUnit(.pixel)
                XCTAssertEqual(live.readout?.length, preview.reading.line.length)
            }
        }
    }

    func testClicksAllowFourPointsOfDriftAtAShortInsetButKeepASteeperLine() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 5, frame: CGRect(x: 0, y: 0, width: 100, height: 100), scale: 2)
        let image = try Raster(width: 200, height: 200) { c in
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 40, y: 0, width: 160, height: 200))
        }
        // A 20 pt inset with both clicks one point inside the gap. The
        // horizontal distance to the pointer is only 19 pt before snapping.
        let start = CGPoint(x: 1, y: 50)
        try live.press(at: start, on: screen, raster: image)
        live.release(at: start)
        live.drag(to: CGPoint(x: 19, y: 54))
        XCTAssertEqual(live.readout?.length, 20)
        live.drag(to: CGPoint(x: 19, y: 55))
        XCTAssertEqual(live.readout?.length, hypot(20, 5))
        let end = CGPoint(x: 19, y: 46)
        try live.press(at: end, on: screen, raster: image)
        live.release(at: end)
        XCTAssertEqual(live.readout?.length, 20)
        XCTAssertEqual(model.personal?.selected?.line.dy, 0)
    }

    func testOnlyClicksGetExtraAlignmentToleranceAndOptionBypassesIt() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 160, height: 100), scale: 2)
        let image = try Raster(width: 320, height: 200) { _ in }
        let a = CGPoint(x: 30, y: 30)
        let b = CGPoint(x: 60, y: 36)
        try live.press(at: a, on: screen, raster: image)
        live.drag(to: b)
        XCTAssertEqual(live.readout?.length, hypot(30, 6))
        live.release(at: a)
        live.drag(to: b)
        XCTAssertEqual(live.readout?.length, 30)
        live.drag(to: b, flags: .option)
        XCTAssertEqual(live.readout?.length, hypot(30, 6))
        model.snapRadius = 2
        live.drag(to: b)
        XCTAssertEqual(live.readout?.length, hypot(30, 6))
        model.snapRadius = 12
        live.drag(to: CGPoint(x: 130, y: 37))
        XCTAssertEqual(live.readout?.length, hypot(100, 7))
        model.straighten = false
        live.drag(to: b)
        XCTAssertEqual(live.readout?.length, hypot(30, 6))
        let diagonal = CGPoint(x: 55, y: 55)
        live.drag(to: diagonal, flags: .control)
        XCTAssertEqual(live.readout?.length, 25)
        try live.press(at: diagonal, on: screen, raster: image, flags: .control)
        live.release(at: diagonal, flags: .control)
        XCTAssertEqual(model.personal?.selected?.line.dy, 0)
    }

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
