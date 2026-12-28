import AppKit
import XCTest
@testable import Pica

@MainActor
final class LiveLabelTests: XCTestCase {
    func testTwoClicksShowOnlyTheNearHorizontalRayAndArcInTheLibrary() throws {
        let model = RulerModel()
        model.showLabels = true
        model.snap = false
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        defer { model.liveControl.finish() }
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 340)
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 4, frame: bounds, scale: scale)
            let image = try Raster(width: Int(500 * scale), height: Int(340 * scale)) { _ in }
            for direction in [-1, 1] {
                session.clearInk()
                let end = CGPoint(x: 250 + 160 * direction, y: 250)
                for p in [CGPoint(x: 250, y: 90), end] {
                    try session.press(at: p, on: screen, raster: image)
                    session.release(at: p)
                }
                let shot = try MarkedScreen(session, screen: screen, frame: image)
                XCTAssertTrue(shot.source.matches(image))
                XCTAssertEqual(shot.set.journal.readings.count, 1)
                func rayInk(_ sign: Int) -> Int {
                    (10...21).filter { i in
                        let x = CGFloat(250 + sign * i) * scale
                        return shot.marks.hex(at: CGPoint(x: x, y: 250 * scale)) != "Clear"
                    }.count
                }
                XCTAssertGreaterThan(rayInk(direction), 3)
                XCTAssertEqual(rayInk(-direction), 0)
                let arc = CGPoint(x: CGFloat(250 + 24 * direction) * scale, y: 240 * scale)
                XCTAssertNotEqual(shot.marks.hex(at: arc), "Clear")
            }
        }
    }

    func testCornerArcInsideTheAngleIsVisibleOnScreenAndInTheLibraryWithoutCreatingAnotherHitTarget() throws {
        let model = RulerModel()
        model.showLabels = true
        model.snap = false
        model.liveLoupe = false
        model.precision = 0
        model.trailingZeros = false
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        defer { model.liveControl.finish() }
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 340)
        let screen = try LiveScreen(id: 4, frame: bounds, scale: 2)
        let image = try Raster(width: 1000, height: 680) { _ in }
        try session.press(at: CGPoint(x: 70, y: 268), on: screen, raster: image)
        session.release(at: CGPoint(x: 260, y: 268))
        XCTAssertTrue(try session.continueLine(at: .end) { _ in image })
        let tip = CGPoint(x: 260, y: 58)
        try session.press(at: tip, on: screen, raster: image)
        session.release(at: tip)
        let ruler = LiveRuler(session: session, screen: screen)
        let mark = try XCTUnwrap(ruler.angleMark)
        XCTAssertEqual(model.angleText(mark), "90°")
        let overlay = try Raster(width: 1000, height: 680) { context in
            context.translateBy(x: 0, y: 680)
            context.scaleBy(x: 2, y: -2)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let boxes = ruler.draw(in: bounds, avoiding: nil)
            XCTAssertEqual(boxes.map(\.id), [1, 2])
        }
        func ink(_ raster: Raster, _ range: ClosedRange<Int>, sign: Int = -1) -> Int {
            range.filter { raster.hex(at: CGPoint(x: 520 + sign * $0, y: 144 + $0)) != "Clear" }.count
        }
        let shot = try MarkedScreen(session, screen: screen, frame: image)
        for marks in [overlay, shot.marks] {
            XCTAssertGreaterThan(ink(marks, 15...48), 0, "An arc goes through the inside bisector")
            XCTAssertEqual(ink(marks, 15...48, sign: 1), 0, "No arc on the outside")
            XCTAssertGreaterThan(ink(marks, 50...125), 15, "The degree caption fits inside this corner")
        }
        XCTAssertTrue(shot.source.matches(image))
        XCTAssertEqual(shot.set.journal.readings.count, 2)
        model.showLabels = false
        let clean = try MarkedScreen(reviewing: model)
        XCTAssertEqual(ink(clean.marks, 15...125), 0)
    }

    func testHiddenLabelsShowOnlyTheHoveredReadingAndKeepTheNewestCrossingOnTop() throws {
        let model = RulerModel()
        model.showLabels = false
        model.snap = false
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        defer { model.liveControl.finish() }
        let canvas = CGRect(x: 0, y: 0, width: 480, height: 320)
        let screen = try LiveScreen(id: 3, frame: canvas, scale: 2)
        let raster = try Raster(width: 960, height: 640) { _ in }
        let center = CGPoint(x: 240, y: 160)
        for offset in [-60, 60] {
            try session.press(at: CGPoint(x: 160, y: 160 - offset), on: screen, raster: raster, flags: .option)
            session.release(at: CGPoint(x: 320, y: 160 + offset), flags: .option)
        }
        XCTAssertEqual(session.line(at: center, on: screen)?.id, 2)
        XCTAssertNil(session.line(at: .zero, on: screen))
        for (pointer, expected) in [(center, [2]), (CGPoint(x: 200, y: 190), [1]), (.zero, [])] {
            session.updateHighlight(at: pointer, on: screen)
            _ = try Raster(width: 960, height: 640) { context in
                context.translateBy(x: 0, y: 640)
                context.scaleBy(x: 2, y: -2)
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
                let boxes = LiveRuler(session: session, screen: screen).draw(in: canvas, avoiding: nil)
                XCTAssertEqual(boxes.map(\.id), expected)
            }
        }
        XCTAssertTrue(session.removeVisibleLine(2))
        XCTAssertEqual(session.line(at: center, on: screen)?.id, 1)
        model.board.undo()
        XCTAssertEqual(session.line(at: center, on: screen)?.id, 2)
    }

    func testLargeGroupsKeepEachNumberClearOfOtherStrokes() throws {
        let canvas = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let lines = (0..<102).map { i -> Segment in
            let x = CGFloat(65 + (i / 17) * 228)
            let y = CGFloat(64 + (i % 17) * 48)
            return Segment(start: CGPoint(x: x, y: y), end: CGPoint(x: x + 76, y: y))
        } + [Segment(start: CGPoint(x: 36, y: 45), end: CGPoint(x: 187, y: 45))]
        let boxes = try draw(lines, in: canvas, reserved: nil)
        XCTAssertEqual(Set(boxes.map(\.id)), Set(1...lines.count))
        for (index, box) in boxes.enumerated() {
            XCTAssertTrue(canvas.contains(box.rect))
            XCTAssertFalse(boxes.prefix(index).contains { $0.rect.intersects(box.rect) })
            XCTAssertFalse(lines.contains { line in
                box.rect.minY <= line.start.y && line.start.y <= box.rect.maxY &&
                    box.rect.minX <= line.end.x && line.start.x <= box.rect.maxX
            }, "Label \(box.id) overlaps a measurement")
        }
    }

    func testMixedDirectionsClearAStrokeThatRunsThroughManyRows() throws {
        let canvas = CGRect(x: 0, y: 0, width: 1024, height: 820)
        let meter = CGRect(x: 6, y: 6, width: 180, height: 86)
        var lines = [Segment(start: CGPoint(x: 512, y: 810), end: CGPoint(x: 512, y: 10))]
        for col in 0..<4 {
            for row in 0..<10 {
                let x = 212 + col * 202
                let y = 42 + 80 * row
                let line = Segment(start: CGPoint(x: x, y: y), end: CGPoint(x: x + 63, y: y + 18))
                lines.append(row.isMultiple(of: 2) ? line : Segment(start: line.end, end: line.start))
            }
        }
        let boxes = try draw(lines, in: canvas, reserved: meter)
        XCTAssertEqual(boxes.count, lines.count)
        for (i, box) in boxes.enumerated() {
            XCTAssertFalse(box.rect.intersects(meter))
            XCTAssertFalse(box.rect.minX <= 512 && box.rect.maxX >= 512)
            XCTAssertFalse(boxes.prefix(i).contains { $0.rect.intersects(box.rect) })
            for line in lines.dropFirst() {
                for step in 0...12 {
                    let t = CGFloat(step) / 12
                    let p = CGPoint(x: line.start.x + t * line.dx, y: line.start.y + t * line.dy)
                    XCTAssertFalse(box.rect.contains(p))
                }
            }
        }
    }

    func testTwelveCloseMeasurementsHaveSeparateClickableNumbersClearOfTheRuler() throws {
        for vertical in [false, true] {
            let canvas = CGRect(x: 0, y: 0, width: 620, height: 380)
            let meter = CGRect(x: 480, y: 0, width: 140, height: 100)
            let lines = (0..<12).map { i -> Segment in
                let x = CGFloat(248 + 10 * i), y = CGFloat(130 + 10 * i)
                let length = 26 + CGFloat(i % 4) / 2
                if vertical {
                    return Segment(start: CGPoint(x: x, y: 169), end: CGPoint(x: x, y: 169 + length))
                }
                return Segment(start: CGPoint(x: 290, y: y), end: CGPoint(x: 290 + length, y: y))
            }
            let boxes = try draw(lines, in: canvas, reserved: meter)
            XCTAssertEqual(boxes.map(\.id), Array(1...12))
            let collisions = boxes.enumerated().filter { i, box in
                boxes.prefix(i).contains { $0.rect.intersects(box.rect) }
            }
            XCTAssertTrue(collisions.isEmpty, "Overlapping labels \(collisions.map { $0.element.id })")
            let covered = boxes.filter { box in
                lines.contains { box.rect.contains($0.start) || box.rect.contains($0.end) || box.rect.contains($0.midpoint) }
            }
            XCTAssertTrue(covered.isEmpty, "Measurements obscured by \(covered.map(\.id))")
            XCTAssertTrue(boxes.allSatisfy { canvas.contains($0.rect) && !$0.rect.intersects(meter) })
            // Give each number its own place in a column. Leader lines must
            // never run through the text of a previously drawn measurement.
            let left = boxes.filter { $0.rect.maxX < 248 }, right = boxes.filter { $0.rect.minX > 358 }
            XCTAssertEqual(left.count, 6)
            XCTAssertEqual(right.count, 6)
            XCTAssertEqual(Set(left.map { $0.rect.maxX }).count, 1)
            XCTAssertEqual(Set(right.map { $0.rect.minX }).count, 1)
            if !vertical {
                XCTAssertEqual(left.map { $0.rect.midY }, left.map { $0.rect.midY }.sorted())
                XCTAssertEqual(right.map { $0.rect.midY }, right.map { $0.rect.midY }.sorted())
            }
        }
    }

    func testLongReadoutsOnASmallWindowStayInsideIt() throws {
        let canvas = CGRect(x: 0, y: 0, width: 140, height: 135)
        let lines = [Segment(start: CGPoint(x: 20, y: 43), end: CGPoint(x: 100.5, y: 43)),
                     Segment(start: CGPoint(x: 20, y: 80), end: CGPoint(x: 100, y: 80))]
        let boxes = try draw(lines, in: canvas, reserved: nil, longValues: true)
        XCTAssertEqual(boxes.map(\.id), [1, 2])
        XCTAssertTrue(boxes.allSatisfy { canvas.contains($0.rect) && $0.rect.width >= 22 })
        let first = try XCTUnwrap(boxes.first), last = try XCTUnwrap(boxes.last)
        XCTAssertFalse(first.rect.intersects(last.rect))
    }

    private func draw(_ lines: [Segment], in bounds: CGRect, reserved: CGRect?,
                      longValues: Bool = false) throws -> [(rect: CGRect, id: Int)] {
        let model = RulerModel()
        model.snap = false
        model.showLabels = true
        if longValues {
            model.precision = 6
            model.trailingZeros = true
            model.selectUnit(.css)
        }
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        defer { model.liveControl.finish() }
        let screen = try LiveScreen(id: 4, frame: bounds, scale: 2)
        let image = try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { _ in }
        func global(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: bounds.maxY - point.y) }
        for line in lines {
            try session.press(at: global(line.start), on: screen, raster: image, flags: .shift)
            session.release(at: global(line.end))
        }
        model.board.setReference(1)
        var labels = [(rect: CGRect, id: Int)]()
        _ = try Raster(width: image.width, height: image.height) { context in
            context.translateBy(x: 0, y: screen.pixels.height)
            context.scaleBy(x: 2, y: -2)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            labels = LiveRuler(session: session, screen: screen).draw(in: bounds, avoiding: reserved)
        }
        return labels
    }
}
