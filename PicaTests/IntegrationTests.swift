import AppKit
import XCTest
@preconcurrency import ScreenCaptureKit
@testable import Pica

@MainActor
final class IntegrationTests: XCTestCase {
    func testOfflineStudyUsesRasterEdges() async throws {
        let model = RulerModel()
        let a = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(a.line.length, 32)
        model.showStudyDifference()
        let b = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(b.line.length, 33)
        XCTAssertEqual(model.board.comparison(b, in: .point)?.difference, 0.5)
        XCTAssertEqual(model.board.comparison(b, in: .pixel)?.difference, 1)
        XCTAssertEqual(model.studyPair.0, a)
        XCTAssertEqual(model.studyPair.1, b)
        model.showStudyDifference()
        XCTAssertEqual(model.board.journal.readings.count, 2)
        let csv = model.table(separator: ",")
        XCTAssertTrue(csv.contains("B,\"Lower inset\",\"Spacing study\""))
        XCTAssertTrue(csv.contains(",A,0.5,3.125"))
        let marked = try model.markedImage()
        let result = try ImportedImage.decode(marked, name: "Marked.png")
        XCTAssertEqual(result.raster.size, model.board.current.raster.size)
        XCTAssertEqual(result.scale, 2)
        let unchanged = CGPoint(x: 400, y: 410)
        XCTAssertEqual(result.raster.hex(at: unchanged), model.board.current.raster.hex(at: unchanged))
        XCTAssertNotEqual(result.raster.hex(at: b.line.midpoint), model.board.current.raster.hex(at: b.line.midpoint))
    }

    func testMarkedImageRetainsFourTimesScaleWhenReopenedWithoutAFilenameHint() throws {
        let model = RulerModel()
        let image = try Raster(width: 960, height: 480) { _ in }
        let picture = Picture(name: "Original@4x.png", raster: image, kind: .file,
                              calibration: Calibration(pixelsPerPoint: 4), scaleHint: "From the filename")
        XCTAssertTrue(model.accept(picture))
        model.board.add(Segment(start: CGPoint(x: 80, y: 240), end: CGPoint(x: 880, y: 240)))
        let png = try model.markedImage()
        let result = try ImportedImage.decode(png, name: "Pica Markup.png")
        XCTAssertEqual(result.raster.size, image.size)
        XCTAssertEqual(result.scale, 4)
    }

    func testImageIsolationAndReferenceAcrossImages() async throws {
        let model = RulerModel()
        let bitmap = try Raster(width: 100, height: 100) { _ in }
        let a = Picture(name: "Example", raster: bitmap, kind: .file,
                        calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Test")
        let b = Picture(name: "Example", raster: bitmap, kind: .capture,
                        calibration: Calibration(pixelsPerPoint: 1), scaleHint: "Test")
        XCTAssertTrue(model.accept(a))
        XCTAssertTrue(model.board.journal.readings.isEmpty)
        model.board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
        let first = try XCTUnwrap(model.board.selected)
        model.board.setReference(first.id)
        XCTAssertTrue(model.accept(b))
        XCTAssertTrue(model.board.visible.isEmpty)
        XCTAssertEqual(model.board.current.name, "Example 2")
        model.board.add(Segment(start: .zero, end: CGPoint(x: 20, y: 0)), name: "=1+1")
        XCTAssertTrue(model.table(separator: ",").contains("\"'=1+1\""))
        let second = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(model.board.comparison(second, in: .point)?.difference, 0)
        model.board.select(first.id)
        XCTAssertEqual(model.board.currentID, a.id)
        model.board.updateScale(Calibration(pixelsPerPoint: 1))
        XCTAssertEqual(model.board.comparison(second, in: .point)?.difference, -20)
        XCTAssertEqual(model.board.scale(b.id)?.pixelsPerPoint, 1)
        model.closePicture()
        XCTAssertEqual(model.board.currentID, b.id)
        XCTAssertNil(model.board.journal.fixedID)
        XCTAssertTrue(model.board.canUndo)
        model.board.undo()
        XCTAssertTrue(model.board.journal.readings.isEmpty)
        XCTAssertFalse(model.board.canUndo)
        model.forgetPersonal()
        XCTAssertNil(model.personal)
        XCTAssertTrue(model.isPractice)
        XCTAssertEqual(model.practice.journal.readings.count, 1)
    }

    func testEndpointBoundsAndExactMidpoints() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let board = model.board
        let item = try XCTUnwrap(board.selected)
        let midpoint = item.line.midpoint
        XCTAssertEqual(midpoint.x, 312.5)
        board.activeEnd = .start
        board.nudge(dx: -0.5, dy: 0)
        XCTAssertEqual(board.selected?.line.length, 33.5)
        board.nudge(dx: -1000, dy: -1000)
        XCTAssertEqual(board.selected?.line.start, .zero)
        board.undo()
        board.undo()
        XCTAssertEqual(board.selected?.line.start, item.line.start)
        board.activeEnd = .end
        board.nudge(dx: 4000, dy: 4000)
        XCTAssertEqual(board.selected?.line.end, CGPoint(x: 1240, y: 760))
        XCTAssertEqual(Input.number("67,75"), 67.75)
        XCTAssertNil(Input.number("NaN"))
        XCTAssertNil(Input.number("1e500"))
        XCTAssertNil(Input.positive("-1", within: 0...100))
    }

    func testLoupeStaysOnscreenAndOffTarget() async {
        let bounds = CGRect(x: 21, y: 21, width: 452, height: 350)
        for x in stride(from: 21, through: 473, by: 9) {
            for y in stride(from: 21, through: 371, by: 10) {
                let point = CGPoint(x: x, y: y)
                let panel = LoupePlacement.frame(near: point, size: CGSize(width: 170, height: 174), avoiding: [], inside: bounds)
                XCTAssertTrue(bounds.contains(panel))
                XCTAssertFalse(panel.contains(point))
            }
        }
    }

    func testLoupeAvoidsPriorReadingAndToolbarAtSixPlaces() async {
        let bounds = CGRect(x: 0, y: 0, width: 888, height: 560)
        let point = CGPoint(x: 235, y: 352)
        let labels = [
            CGRect(x: 237, y: 238, width: 116, height: 26),
            CGRect(x: 237, y: 338, width: 116, height: 26),
            CGRect(x: 143, y: 478, width: 602, height: 64)
        ]
        for width: CGFloat in [170, 220, 264] {
            let lens = LoupePlacement.frame(near: point, size: CGSize(width: width, height: 174),
                                             avoiding: labels, inside: bounds)
            XCTAssertTrue(bounds.contains(lens))
            XCTAssertFalse(lens.insetBy(dx: -10, dy: -10).contains(point))
            XCTAssertFalse(labels.contains { $0.intersects(lens) }, "The loupe at \(lens) covers A, B or the controls.")
        }
    }

    func testRoomForCrosshairEvenOnTheSmallestCanvas() async {
        for bounds in [CGRect(x: 21, y: 21, width: 489, height: 294),
                       CGRect(x: 21, y: 21, width: 489, height: 362),
                       CGRect(x: 21, y: 21, width: 602, height: 320)] {
            for width: CGFloat in [200, 220, 264] {
                let size = LoupePlacement.size(width: width, inside: bounds)
                for x in stride(from: bounds.minX, through: bounds.maxX, by: 11) {
                    for y in stride(from: bounds.minY, through: bounds.maxY, by: 9) {
                        let at = CGPoint(x: x, y: y)
                        let lens = LoupePlacement.frame(near: at, size: size, avoiding: [], inside: bounds)
                        XCTAssertTrue(bounds.contains(lens))
                        XCTAssertFalse(lens.insetBy(dx: -10, dy: -10).contains(at))
                    }
                }
            }
        }
    }

    func testStudyLabelsKeepCoversAndLettersVisible() async throws {
        let image = SpacingStudy.make().current.raster
        for width: CGFloat in [452, 602, 728, 932, 1140] {
            let visible = CGRect(x: 21, y: 21, width: width, height: 535)
            let v = Viewport.fitted(image.size, inside: visible.insetBy(dx: 18, dy: 18), displayScale: 2)
            var pen = Annotations(viewport: v, bounds: visible, raster: image)
            for index in 0...1 {
                let sample = SpacingStudy.measure(index, on: image)
                let line = Segment(start: v.view(sample.start), end: v.view(sample.end))
                let label = pen.place(CGSize(width: 72, height: 22), around: line.midpoint,
                                      normal: CGPoint(x: 0, y: 1), line: line)
                XCTAssertTrue(visible.contains(label))
                for y: CGFloat in [222, 362, 502] {
                    let start = v.view(CGPoint(x: 328, y: y))
                    let end = v.view(CGPoint(x: 674, y: y + 96))
                    let region = CGRect(origin: start, size: CGSize(width: end.x - start.x, height: end.y - start.y))
                    XCTAssertFalse(label.intersects(region), "At \(width) pt, \(label) obscures \(region)")
                }
                XCTAssertFalse(pen.occupied.contains { $0.intersects(label) })
                pen.reserve(label)
            }
        }
    }

    func testCaptureDimensionsAndScale() async throws {
        for (w, h, density) in [(1728, 1117, 2), (1680, 1050, 1), (2056, 1329, 2)] {
            let (px, py) = try ScreenImage.dimensions(points: CGSize(width: w, height: h), scale: CGFloat(density))
            XCTAssertEqual(px, w * density)
            XCTAssertEqual(py, h * density)
        }
        XCTAssertThrowsError(try ScreenImage.dimensions(points: .zero, scale: 1))
        XCTAssertThrowsError(try ScreenImage.dimensions(points: CGSize(width: 120, height: 100), scale: .nan))
    }

    /// Captures only our own known-size fixture. Never requests blanket screen permissions.
    func testScreenCaptureKitOnOwnWindow() async throws {
        guard let screen = NSScreen.main else { throw XCTSkip("No window server.") }
        let rect = CGRect(x: screen.visibleFrame.midX.rounded(), y: screen.visibleFrame.midY.rounded(),
                          width: 220, height: 120)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.contentView = Fixture(frame: CGRect(origin: .zero, size: rect.size))
        window.orderFrontRegardless()
        window.display()
        defer { window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(250))
        let shareable = try await SCShareableContent.currentProcess
        guard let own = shareable.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
            throw XCTSkip("This macOS session does not expose the test window to ScreenCaptureKit.")
        }
        let filter = SCContentFilter(desktopIndependentWindow: own)
        let scale = window.backingScaleFactor
        let picture = try await ScreenImage.take(filter, expectedSize: rect.size, expectedScale: scale)
        XCTAssertEqual(picture.raster.width, Int(220 * scale))
        XCTAssertEqual(picture.raster.height, Int(120 * scale))
        let a = EdgeFinder.resolve(CGPoint(x: 20 * scale - 1, y: 30 * scale), raster: picture.raster, zoom: 1 / scale)
        let b = EdgeFinder.resolve(CGPoint(x: 73 * scale + 1, y: 30 * scale), raster: picture.raster, zoom: 1 / scale)
        let c = EdgeFinder.resolve(CGPoint(x: 40 * scale, y: 18 * scale + 1), raster: picture.raster, zoom: 1 / scale)
        XCTAssertTrue(a.verticalEdge && b.verticalEdge && c.horizontalEdge)
        XCTAssertEqual(a.point.x, 20 * scale)
        XCTAssertEqual(c.point.y, 18 * scale)
        XCTAssertEqual(picture.calibration.convert(b.point.x - a.point.x, to: .point), 53)
        print("Pica test window: \(picture.sizeLabel), \(picture.densityLabel), endpoints \(a.point) → \(b.point).")
    }
}

@MainActor
private final class Fixture: NSView {
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        bounds.fill()
        NSColor.black.setFill()
        CGRect(x: 20, y: 18, width: 53, height: 37).fill()
    }
}

extension IntegrationTests {
    func testStudyVisibleLetterEdgesWithoutLayoutFrames() async throws {
        let image = SpacingStudy.make().current.raster
        // Find the first opaque title row directly in the rendered image. Test at
        // a horizontal run of dark pixels, avoiding the side stroke of a curve.
        let start = image.withPixels { plane -> CGPoint? in
            for y in 120..<185 {
                var width = 0
                for x in 315..<535 {
                    let red = plane.bytes[(y * plane.width + x) * 4]
                    width = red < 128 ? width + 1 : 0
                    if width == 5 { return CGPoint(x: x - 2, y: y) }
                }
            }
            return nil
        }
        let ink = try XCTUnwrap(start)
        let panel = EdgeFinder.resolve(CGPoint(x: ink.x, y: 106), raster: image, zoom: 0.5)
        XCTAssertEqual(panel.point.y, 104)
        let letter = EdgeFinder.resolve(CGPoint(x: ink.x, y: ink.y - 1), raster: image,
                                        zoom: 0.5, anchor: panel.point, lockAxis: true)
        XCTAssertTrue(letter.horizontalEdge)
        XCTAssertEqual(letter.point.y, ink.y)
        XCTAssertEqual(letter.point.x, panel.point.x)
    }
}

extension IntegrationTests {
    func testAxisTargetsCoverFourSidesWithoutChangingPreviousMode() async throws {
        let model = RulerModel()
        let board = model.board
        board.clear()
        let sides = [CGPoint(x: 0, y: 52), CGPoint(x: 0, y: -52),
                     CGPoint(x: 40, y: 0), CGPoint(x: -40, y: 0)]
        let origin = CGPoint(x: 240, y: 240)
        for point in sides {
            board.add(Segment(start: origin, end: CGPoint(x: origin.x+point.x, y: origin.y+point.y)))
        }
        let horizontal = board.visible[2]
        XCTAssertEqual(board.comparison(horizontal, in: .point)?.difference, -6)
        let goal = try XCTUnwrap(TargetLength(20, unit: .point, vertical: 26))
        board.setTarget(goal)
        for (index, item) in board.visible.enumerated() {
            let result = try XCTUnwrap(board.comparison(item, in: .pixel))
            XCTAssertEqual(result.value, index < 2 ? 52 : 40)
            XCTAssertEqual(result.difference, 0)
            XCTAssertEqual(result.reference, index < 2 ? "26 pt" : "20 pt")
        }
        board.nudge(dx: -1, dy: 0)
        let off = try XCTUnwrap(board.selected)
        XCTAssertEqual(board.comparison(off, in: .pixel)?.difference, 1)
        XCTAssertEqual(board.comparison(off, in: .point)?.difference, 0.5)
        XCTAssertTrue(model.table(separator: ",").contains(",20 pt,0.5,2.5"))
        board.add(Segment(start: .zero, end: CGPoint(x: 3, y: 4)))
        let diagonal = try XCTUnwrap(board.selected)
        XCTAssertNil(board.comparison(diagonal, in: .point))
        XCTAssertEqual(board.length(diagonal, in: .pixel), 5)
        board.clear()
        XCTAssertEqual(board.journal.target, goal)
        board.undo()
        board.setReference(horizontal.id)
        XCTAssertEqual(board.comparison(diagonal, in: .pixel)?.difference, -35)
        board.setReference(nil)
        XCTAssertEqual(board.comparison(horizontal, in: .point)?.difference, -6)
        XCTAssertNil(TargetLength(20, unit: .point, vertical: .nan))
    }
}

extension IntegrationTests {
    func testClosingANeverMeasuredImagePreservesHistory() async throws {
        let model = RulerModel()
        let raster = try Raster(width: 200, height: 180) { _ in }
        func input(_ name: String) -> Pica.Picture {
            Picture(name: name, raster: raster, kind: .file,
                    calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Check")
        }
        let first = input("First")
        XCTAssertTrue(model.accept(first))
        XCTAssertTrue(model.board.current.needsScaleCheck)
        model.board.updateScale(first.calibration)
        XCTAssertFalse(model.board.current.needsScaleCheck)
        model.board.add(Segment(start: .zero, end: CGPoint(x: 80, y: 0)))
        model.board.nudge(dx: 1, dy: 0)
        XCTAssertTrue(model.accept(input("Unused")))
        model.closePicture()
        XCTAssertTrue(model.board.canUndo)
        model.board.undo()
        XCTAssertEqual(model.board.selected?.line.length, 80)
        model.board.redo()
        XCTAssertEqual(model.board.selected?.line.length, 81)
        XCTAssertEqual(model.board.currentID, first.id)
        XCTAssertTrue(model.accept(input("With a line")))
        model.board.add(Segment(start: .zero, end: CGPoint(x: 0, y: 33)))
        model.board.undo()
        model.closePicture()
        XCTAssertFalse(model.board.canRedo, "A closed image cannot be brought back from an undo snapshot.")
    }
}
