import AppKit
import XCTest
@testable import Pica

@MainActor
final class LivePointerLoupeTests: XCTestCase {
    func testZTemporarilyShowsTheLensAtTheMovingEndpointAndLCanKeepIt() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        model.live = session
        let grid = try LiveScreen(id: 7, frame: CGRect(x: -620, y: 63, width: 620, height: 380), scale: 2)
        session.useStudy(on: grid)
        session.isStarting = false
        defer { model.liveControl.finish() }
        let start = CGPoint(x: -473, y: 203), end = CGPoint(x: -456, y: 203)
        func key(_ c: String, _ type: NSEvent.EventType = .keyDown) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
                characters: c, charactersIgnoringModifiers: c, isARepeat: false, keyCode: c == "l" ? 37 : 6))
            XCTAssertTrue(model.liveControl.handle(event))
        }
        session.hoverStudy(at: start, flags: [])
        XCTAssertNil(session.pointerLoupe)
        try key("z")
        XCTAssertEqual(session.pointerLoupe?.source.point.x, 296)
        XCTAssertEqual(session.power, 24)
        try session.press(at: start, on: grid, raster: model.practice.current.raster, flags: .shift)
        session.drag(to: end)
        XCTAssertEqual(session.pointerLoupe?.source.point.x, 329)
        let preview = try XCTUnwrap(session.readout)
        try key("z", .keyUp)
        XCTAssertNil(session.pointerLoupe)
        try key("l")
        XCTAssertEqual(session.pointerLoupe?.source.point.x, 329)
        XCTAssertEqual(session.power, 12)
        session.release(at: end)
        let saved = try XCTUnwrap(session.readout)
        XCTAssertEqual(saved.reading.source, preview.reading.source)
        XCTAssertEqual(saved.reading.line, preview.reading.line)
        XCTAssertEqual(saved.reading.id, preview.reading.id)
        XCTAssertTrue(saved.reading.studyLabel)
        XCTAssertEqual(saved.length, preview.length)
        XCTAssertEqual(saved.comparison, preview.comparison)
        XCTAssertEqual(session.readout?.length, 16.5)
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        XCTAssertTrue(session.adjust(by: CGPoint(x: -1, y: 0), at: end))
        XCTAssertEqual(session.pointerLoupe?.source.point.x, 328)
        XCTAssertEqual(session.readout?.length, 16)
        try key("z")
        try key("z", .keyUp)
        XCTAssertNotNil(session.pointerLoupe)
        try key("l")
        XCTAssertNil(session.pointerLoupe)
        XCTAssertTrue(model.loupe)
        XCTAssertEqual(model.board.journal.readings.count, 2)
    }

    func testPointerLensShowsOriginalCellsAcrossACornerAtBothBackingScales() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        session.inspecting = true
        model.snap = false
        let bounds = CGRect(x: 0, y: 0, width: 620, height: 380)
        let screen = try LiveScreen(id: 81, frame: bounds, scale: 2)
        let point = CGPoint(x: 240, y: 200)
        let pointer = CGPoint(x: point.x, y: bounds.height - point.y)
        let raster = try Raster(width: 1240, height: 760) { ctx in
            ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 1240, height: 760))
            ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 480, y: 0, width: 1, height: 360))
        }
        try session.press(at: pointer, on: screen, raster: raster)
        let loupe = try XCTUnwrap(LivePointerLoupe.frame(at: point, cursor: point, avoiding: [], in: bounds))
        let projected = try XCTUnwrap(session.pointerLoupe)
        XCTAssertEqual(projected.source.point, CGPoint(x: 480, y: 400))
        XCTAssertEqual(projected.color, "#000000")
        for backing: CGFloat in [1, 2] {
            let image = try Raster(width: Int(bounds.width * backing), height: Int(bounds.height * backing)) { ctx in
                ctx.translateBy(x: 0, y: bounds.height * backing)
                ctx.scaleBy(x: backing, y: -backing)
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
                let labels = LiveRuler(session: session, screen: screen).draw(in: bounds, avoiding: nil, backing: backing)
                XCTAssertTrue(labels.isEmpty)
            }
            func color(_ dx: CGFloat, _ dy: CGFloat) -> String {
                image.hex(at: CGPoint(x: loupe.midX * backing + dx, y: (loupe.midY - 12) * backing + dy))
            }
            // Default 12× with Z makes a source pixel 24 backing pixels wide.
            XCTAssertEqual(color(12, 12), "#000000")
            XCTAssertEqual(color(-12, 12), "#FFFFFF")
            XCTAssertEqual(color(12, -12), "#FFFFFF")
            XCTAssertEqual(color(36, 12), "#FFFFFF")
            XCTAssertEqual(image.hex(at: CGPoint(x: point.x * backing, y: point.y * backing)), "Clear")
        }
        session.release(at: pointer)
        XCTAssertNil(model.personal)
        session.leaveSurface()
        XCTAssertNil(session.pointerLoupe)
    }

    func testTheLensLeavesRoomForTheCursorBothEndpointsAndNumbers() async throws {
        let bounds = CGRect(x: 0, y: 0, width: 620, height: 380)
        let reserved = [CGRect(x: 90, y: 155, width: 147, height: 30),
                        CGRect(x: 205, y: 72, width: 34, height: 41), CGRect(x: 402, y: 0, width: 218, height: 148)]
        for x in stride(from: 0, through: 620, by: 31) {
            for y in stride(from: 0, through: 380, by: 19) {
                let point = CGPoint(x: x, y: y)
                let pointer = CGPoint(x: x + 10, y: y - 9)
                let lens = try XCTUnwrap(LivePointerLoupe.frame(at: point, cursor: pointer, avoiding: reserved, in: bounds),
                                         "point \(point)")
                XCTAssertTrue(bounds.contains(lens))
                XCTAssertFalse(lens.insetBy(dx: -9, dy: -9).contains(point))
                XCTAssertFalse(lens.insetBy(dx: -8, dy: -8).contains(pointer))
                XCTAssertTrue(reserved.allSatisfy { !$0.intersects(lens) })
                XCTAssertEqual(lens.midX.rounded(), lens.midX)
                XCTAssertEqual(lens.midY.rounded(), lens.midY)
            }
        }
        XCTAssertNil(LivePointerLoupe.frame(at: .zero, cursor: .zero, avoiding: [bounds], in: bounds))
        XCTAssertNil(LivePointerLoupe.frame(at: .zero, cursor: .zero, avoiding: [], in: CGRect(x: 0, y: 0, width: 85, height: 78)))
    }
}
