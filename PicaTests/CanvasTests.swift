import AppKit
import Observation
import XCTest
@testable import Pica

@MainActor
final class CanvasTests: XCTestCase {
    func testWhiteCaptionContrastOverLightAndDarkPixels() async throws {
        func luminance(_ component: CGFloat) -> CGFloat {
            component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        // The labels are drawn over user-supplied pixels. Test even the
        // translucent plate on pure black and white, including linear compositing.
        for ink in [Ink.blue, Ink.orange, Ink.graphite] {
            let c = try XCTUnwrap(ink.usingColorSpace(.sRGB))
            let y = 0.2126 * luminance(c.redComponent) + 0.7152 * luminance(c.greenComponent)
                + 0.0722 * luminance(c.blueComponent)
            for backdrop: CGFloat in [0, 1] {
                let composite = c.alphaComponent * y + (1 - c.alphaComponent) * backdrop
                XCTAssertGreaterThanOrEqual(1.05 / (0.05 + composite), 4.5)
            }
        }
    }

    /// Draw in an isolated bitmap. This never inspects the desktop or moves the user's pointer.
    private func draw(width: Int, height: Int, _ body: (CGContext) -> Void) throws -> Raster {
        try Raster(width: width, height: height) { context in
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            defer { NSGraphicsContext.restoreGraphicsState() }
            body(context)
        }
    }

    func testPixelLensUsesTheSameTopLeftGridAsTheSampler() async throws {
        let source = try draw(width: 20, height: 20) { context in
            for y in 0..<20 {
                for x in 0..<20 {
                    context.setFillColor(CGColor(srgbRed: CGFloat(x)/20, green: CGFloat(y)/20, blue: 0.2, alpha: 1))
                    context.fill(CGRect(x: x, y: y, width: 1, height: 1))
                }
            }
        }
        for point in [CGPoint(x: 10, y: 9), CGPoint(x: 11.5, y: 12.5)] {
            let image = try draw(width: 120, height: 120) { context in
                RulerCanvas.drawPixels(of: source, centeredAt: point, inside: CGRect(x: 0, y: 0, width: 120, height: 120),
                                       cell: 12, backing: 2, context: context, hit: SnapResult(point: point))
            }
            for y: CGFloat in [-39, -27, 27, 39] {
                for x: CGFloat in [-39, -27, 27, 39] {
                    let sample = CGPoint(x: point.x + x / 12, y: point.y + y / 12)
                    XCTAssertEqual(image.hex(at: CGPoint(x: 60+x, y: 60+y)), source.hex(at: sample))
                }
            }
        }
    }

    func testStaticMarksAndLiveDraftAreIndependent() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 790, height: 520)
        canvas.markings.frame = canvas.frame
        canvas.refresh()
        let old = try XCTUnwrap(model.board.selected)
        let v = try XCTUnwrap(canvas.viewport)
        let edge = v.view(old.line.midpoint)
        func marks() throws -> Raster {
            try draw(width: 790, height: 520) { _ in canvas.markings.draw(canvas.bounds) }
        }
        let before = try marks()
        XCTAssertEqual(canvas.markings.labels.count, 2)
        XCTAssertNotEqual(before.hex(at: edge), "Clear")
        canvas.editing = (old.id, .end)
        canvas.anchor = old.line.start
        // Move left so the new horizontal guide cannot cover the old rightward stroke.
        let end = CGPoint(x: 80, y: 612)
        canvas.updateTarget(at: v.view(end), flags: [.option])
        let changing = try marks()
        XCTAssertEqual(canvas.markings.labels.count, 1)
        XCTAssertEqual(changing.hex(at: edge), "Clear")
        XCTAssertEqual(model.board.selected?.line, old.line)
        let moving = try draw(width: 790, height: 520) { _ in canvas.drawScene(in: v) }
        let draft = try XCTUnwrap(canvas.draft)
        XCTAssertNotEqual(moving.hex(at: v.view(draft.midpoint)), "Clear")
        canvas.commitDraft()
        canvas.refresh()
        XCTAssertEqual(model.board.selected?.line.end, end)
        let after = try marks()
        XCTAssertEqual(canvas.markings.labels.count, 4, "The lens avoids both lengths, the arc and its angle")
        XCTAssertEqual(after.hex(at: edge), "Clear")
        model.board.undo()
        canvas.refresh()
        XCTAssertNotEqual(try marks().hex(at: edge), "Clear")
        XCTAssertEqual(model.board.selected, old)
        canvas.zoomToSelection()
        XCTAssertNotEqual(canvas.viewport, v)
        XCTAssertEqual(model.board.selected, old)
        model.showLabels = false
        _ = try marks()
        XCTAssertTrue(canvas.markings.labels.isEmpty)
    }

    func testEditingACornerUpdatesThePageAndTheExportWithoutChangingTheSource() throws {
        let model = RulerModel()
        model.rulers = false
        model.showLabels = true
        let blank = try Raster(width: 500, height: 340) { _ in }
        let p = Picture(name: "Canvas", raster: blank, kind: .capture,
                        calibration: Calibration(pixelsPerPoint: 1), scaleHint: "")
        XCTAssertTrue(model.accept(p))
        let corner = CGPoint(x: 260, y: 72)
        let first = Segment(start: CGPoint(x: 70, y: 72), end: corner)
        let second = Segment(start: corner, end: CGPoint(x: 260, y: 282))
        model.board.add(first)
        model.board.add(second)
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 500, height: 340)
        let v = Viewport(size: blank.size, bounds: canvas.bounds, scale: 1, origin: .zero)
        func marks() throws -> Raster {
            try draw(width: 500, height: 340) { _ in _ = canvas.drawMarks(in: v) }
        }
        func hasArc(_ raster: Raster) -> Bool {
            (9...23).contains { raster.hex(at: CGPoint(x: 260 - $0, y: 72 + $0)) != "Clear" }
        }
        XCTAssertTrue(hasArc(try marks()))
        XCTAssertTrue(hasArc(try ImportedImage.decode(model.markedImage(), name: "Export.png").raster))
        canvas.editing = (try XCTUnwrap(model.board.selected).id, .end)
        canvas.draft = second
        XCTAssertFalse(hasArc(try marks()), "The former corner must not stick to the cached background")
        XCTAssertTrue(hasArc(try draw(width: 500, height: 340) { _ in canvas.drawScene(in: v) }))
        canvas.draft = Segment(start: corner, end: CGPoint(x: 260, y: 18))
        XCTAssertFalse(hasArc(try draw(width: 500, height: 340) { _ in canvas.drawScene(in: v) }))
        XCTAssertTrue(model.board.current.raster === blank)
    }

    func testExportedPNGRespectsHiddenLabelsAndKeepsTheLine() throws {
        let model = RulerModel()
        let blank = try Raster(width: 420, height: 240) { _ in }
        let source = Picture(name: "Blank", raster: blank, kind: .file,
                             calibration: Calibration(pixelsPerPoint: 1), scaleHint: "")
        XCTAssertTrue(model.accept(source))
        model.board.add(Segment(start: CGPoint(x: 40, y: 120), end: CGPoint(x: 380, y: 120)))
        func exported(_ labels: Bool) throws -> Raster {
            model.showLabels = labels
            return try ImportedImage.decode(model.markedImage(), name: "Marked.png").raster
        }
        func hasCaption(_ image: Raster) -> Bool {
            // Only the label and its leader can draw outside the end ticks.
            image.withPixels { pixels in
                for y in 0..<image.height where abs(y - 120) > 9 {
                    for x in 0..<image.width where pixels.bytes[y * pixels.bytesPerRow + x * 4 + 3] != 0 {
                        return true
                    }
                }
                return false
            }
        }
        let hidden = try exported(false)
        XCTAssertNotEqual(hidden.hex(at: CGPoint(x: 210, y: 120)), "Clear")
        XCTAssertFalse(hasCaption(hidden))
        XCTAssertTrue(hasCaption(try exported(true)))
        XCTAssertEqual(blank.hex(at: CGPoint(x: 210, y: 120)), "Clear")
    }

    func testExportLeavesRoomForBothLabelsWhenParallelMeasurementsAreClose() throws {
        let model = RulerModel()
        let image = try Raster(width: 960, height: 540) { _ in }
        model.showLabels = true
        XCTAssertTrue(model.accept(Picture(name: "Parallel", raster: image, kind: .file,
                                           calibration: Calibration(pixelsPerPoint: 2), scaleHint: "", verified: true)))
        for y in [280, 244] {
            model.board.add(Segment(start: CGPoint(x: 80, y: y), end: CGPoint(x: 880, y: y)))
        }
        let png = try ImportedImage.decode(model.markedImage(), name: "Parallel.png").raster
        // A thin leader may meet a stroke. A number plate must not straddle it.
        func ink(on y: Int) -> Int {
            (425...535).filter { png.hex(at: CGPoint(x: $0, y: y)) != "Clear" }.count
        }
        for y in [280, 244] {
            XCTAssertGreaterThan(ink(on: y), 100)
            XCTAssertLessThan(ink(on: y - 8), 10)
            XCTAssertLessThan(ink(on: y + 8), 10)
        }
        XCTAssertGreaterThan(ink(on: 208), 60)
        XCTAssertGreaterThan(ink(on: 316), 60)
    }

    func testAngleCaptionIncludesAllImageBoundariesButSkipsOffscreenVertices() throws {
        let model = RulerModel()
        model.showLabels = true
        let bounds = CGRect(x: 0, y: 0, width: 480, height: 270)
        let view = Viewport(size: CGSize(width: 960, height: 540), bounds: bounds, scale: 0.5, origin: .zero)
        for x in [0, 480, 960, 961] {
            for y in [0, 270, 540, 541] where x != 480 || y != 270 {
                let line = Segment(start: CGPoint(x: x, y: y), end: CGPoint(x: 275, y: 195))
                let mark = try XCTUnwrap(AngleMark(inclination: line))
                var pen = Annotations(viewport: view, bounds: bounds, alignCallouts: true)
                pen.protectStroke(Segment(start: view.view(line.start), end: view.view(line.end)))
                _ = try draw(width: 480, height: 270) { _ in pen.angle(mark, model: model) }
                if x <= 960 && y <= 540 {
                    let label = try XCTUnwrap(pen.occupied.last, "Missing degrees at \(line.start)")
                    XCTAssertTrue(bounds.contains(label))
                } else {
                    XCTAssertTrue(pen.occupied.isEmpty)
                }
            }
        }
    }

    func testTinyDiagonalShowsDegreesWithoutPaintingAcrossTheHandles() throws {
        let model = RulerModel()
        model.showLabels = true
        let bounds = CGRect(x: 0, y: 0, width: 400, height: 300)
        let view = Viewport(size: bounds.size, bounds: bounds, scale: 1, origin: .zero)
        let line = Segment(start: CGPoint(x: 200, y: 150), end: CGPoint(x: 212, y: 142))
        let mark = try XCTUnwrap(AngleMark(inclination: line))
        let layer = try draw(width: 400, height: 300) { _ in
            var pen = Annotations(viewport: view, bounds: bounds)
            pen.protectStroke(line)
            pen.angle(mark, model: model)
        }
        for x in 198...216 {
            XCTAssertEqual(layer.hex(at: CGPoint(x: x, y: 150)), "Clear")
        }
        let hasCaption = stride(from: 100, through: 300, by: 6).contains { x in
            stride(from: 90, through: 210, by: 5).contains { y in
                layer.hex(at: CGPoint(x: x, y: y)) != "Clear"
            }
        }
        XCTAssertTrue(hasCaption)
    }

    func testInclinationStaysBesideTheRayWhenTheLengthBlocksTheBisector() throws {
        let model = RulerModel()
        model.showLabels = true
        model.precision = 2
        let bounds = CGRect(x: 0, y: 0, width: 620, height: 380)
        let view = Viewport(size: bounds.size, bounds: bounds, scale: 1, origin: .zero)
        let joint = CGPoint(x: 456, y: 170)
        let diagonal = Segment(start: joint, end: CGPoint(x: 396, y: 90))
        let slope = try XCTUnwrap(AngleMark(inclination: diagonal))
        let layer = try draw(width: 620, height: 380) { _ in
            var pen = Annotations(viewport: view, bounds: bounds, labelFontSize: 13)
            pen.protectStroke(diagonal)
            pen.protectStroke(Segment(start: joint, end: CGPoint(x: 456, y: 240)))
            pen.reserve(CGRect(x: 318, y: 116, width: 80, height: 28))
            pen.reserve(CGRect(x: 339, y: 192, width: 112, height: 27))
            pen.angle(slope, model: model)
        }
        XCTAssertNotEqual(layer.hex(at: CGPoint(x: 380, y: 170)), "Clear")
        XCTAssertEqual(layer.hex(at: CGPoint(x: 510, y: 170)), "Clear")
    }

    func testShortSecondLineLeavesRoomForTheArcBesideItsLength() throws {
        let model = RulerModel()
        let bounds = CGRect(x: 0, y: 0, width: 620, height: 380)
        let v = Viewport(size: bounds.size, bounds: bounds, scale: 1, origin: .zero)
        let joint = CGPoint(x: 456, y: 170)
        let a = Segment(start: CGPoint(x: 396, y: 90), end: joint)
        let b = Segment(start: joint, end: CGPoint(x: 456, y: 240))
        let caption = CGRect(x: 339, y: 192, width: 113, height: 27)
        let mark = try XCTUnwrap(AngleMark(a, b))
        let layer = try draw(width: 620, height: 380) { _ in
            var pen = Annotations(viewport: v, bounds: bounds, labelFontSize: 13, alignCallouts: true)
            pen.protectStroke(a)
            pen.protectStroke(b)
            pen.reserve(caption)
            pen.angle(mark, model: model)
        }
        XCTAssertTrue((7...26).contains { layer.hex(at: CGPoint(x: 456 - $0, y: 170)) != "Clear" })
        for y in 192..<219 {
            XCTAssertFalse((339..<452).contains { layer.hex(at: CGPoint(x: $0, y: y)) != "Clear" })
        }
    }

    func testNarrowAngleWithNoRoomBetweenStrokesKeepsItsLabelByTheVertex() throws {
        let model = RulerModel()
        let image = try Raster(width: 500, height: 320) { _ in }
        XCTAssertTrue(model.accept(Picture(name: "Thin", raster: image, kind: .capture,
                                           calibration: Calibration(pixelsPerPoint: 1), scaleHint: "")))
        model.rulers = false
        model.precision = 2
        let joint = CGPoint(x: 400, y: 140)
        model.board.add(Segment(start: CGPoint(x: 30, y: 140), end: joint))
        model.board.add(Segment(start: joint, end: CGPoint(x: 36, y: 124)))
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(origin: .zero, size: image.size)
        let v = Viewport(size: image.size, bounds: canvas.bounds, scale: 1, origin: .zero)
        let marks = try draw(width: 500, height: 320) { _ in _ = canvas.drawMarks(in: v) }
        let adjacent = (80...200).filter { y in
            abs(y - 140) > 10 && marks.hex(at: CGPoint(x: 400, y: y)) != "Clear"
        }
        XCTAssertGreaterThan(adjacent.count, 15, "Keep the degree caption beside the tip of the wedge")
    }

    func testCommandMAndPlainMUseTheSelectedMidpointAndCommandJUsesTheEnd() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 600),
                              styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = canvas
        XCTAssertTrue(window.makeFirstResponder(canvas))
        canvas.refresh()
        let line = Segment(start: CGPoint(x: 169.5, y: 162), end: CGPoint(x: 70, y: 43))
        model.board.add(line)
        let selected = try XCTUnwrap(model.board.selected?.id)
        model.board.add(Segment(start: CGPoint(x: 16, y: 72), end: CGPoint(x: 39, y: 72)))
        model.board.select(selected, end: .start)
        func key(_ key: String, _ flags: NSEvent.ModifierFlags, repeatKey: Bool = false) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: repeatKey, keyCode: key == "m" ? 46 : 38))
            return flags.contains(.command) ? canvas.performKeyEquivalent(with: event) : canvas.handleKey(event)
        }
        XCTAssertFalse(try key("m", [.command, .shift]))
        XCTAssertFalse(try key("j", [.command, .option]))
        XCTAssertTrue(try key("m", .command, repeatKey: true))
        XCTAssertNil(canvas.anchor)
        XCTAssertTrue(try key("m", .command))
        XCTAssertTrue(canvas.awaiting)
        XCTAssertEqual(canvas.anchor, CGPoint(x: 119.75, y: 102.5))
        XCTAssertTrue(try key("j", .command))
        XCTAssertEqual(canvas.anchor, CGPoint(x: 119.75, y: 102.5))
        canvas.cancelDraft()
        XCTAssertTrue(try key("j", .command))
        XCTAssertEqual(canvas.anchor, line.end)
        canvas.cancelDraft()
        XCTAssertTrue(try key("m", []))
        XCTAssertEqual(canvas.anchor, CGPoint(x: 119.75, y: 102.5))
        XCTAssertFalse(window.isMiniaturized)
    }

    func testMeasureMenuTracksCanvasAttachmentDraftAndCancellation() throws {
        let model = RulerModel()
        model.showStudyDifference()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        func checkUpdate(to enabled: Bool, _ change: () -> Void) {
            let updated = XCTestExpectation(description: "Update both line actions")
            let before = withObservationTracking {
                model.canvas?.canBeginLine == true
            } onChange: {
                updated.fulfill()
            }
            XCTAssertNotEqual(before, enabled)
            change()
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 0.1), .completed)
            XCTAssertEqual(model.canvas?.canBeginLine, enabled)
        }
        checkUpdate(to: true) { model.workCanvas = canvas }
        checkUpdate(to: false) { canvas.beginLine(at: .midpoint) }
        checkUpdate(to: true) { canvas.cancelDraft() }
        checkUpdate(to: false) { canvas.setGapHeld(true) }
        checkUpdate(to: true) { canvas.setGapHeld(false) }
    }

    func testStartingFromAnotherControlKeepsAnUnfinishedLine() throws {
        let model = RulerModel()
        model.showStudyDifference()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        canvas.refresh()
        canvas.beginLine(at: .end)
        let v = try XCTUnwrap(canvas.viewport)
        canvas.updateTarget(at: v.view(CGPoint(x: 380, y: 520)), flags: .option)
        let draft = try XCTUnwrap(canvas.draft)
        XCTAssertGreaterThan(draft.length, 0)
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: 0, context: nil, characters: "m",
            charactersIgnoringModifiers: "m", isARepeat: false, keyCode: 46))
        XCTAssertTrue(canvas.handleKey(event))
        XCTAssertEqual(canvas.draft, draft)
        canvas.beginLine(at: .midpoint)
        XCTAssertEqual(canvas.draft, draft)
        canvas.commitDraft()
        XCTAssertEqual(model.board.selected?.line, draft)
    }

    func testFocusedCanvasRevealsAHiddenMidpointWithoutMovingAnAlreadyVisiblePoint() throws {
        let model = RulerModel()
        model.showStudyDifference()
        let line = Segment(start: CGPoint(x: 90, y: 270), end: CGPoint(x: 890, y: 274.5))
        model.board.add(line)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 720, height: 500),
                              styleMask: [.titled, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let container = CanvasContainer(model: model, fullScreen: false)
        window.contentView = container
        container.layoutSubtreeIfNeeded()
        let canvas = container.canvas
        canvas.refresh()
        XCTAssertTrue(window.makeFirstResponder(canvas))
        let fitted = try XCTUnwrap(canvas.viewport)
        canvas.zoom(to: 8, at: fitted.view(line.start))
        let zoomed = try XCTUnwrap(canvas.viewport)
        XCTAssertFalse(zoomed.bounds.contains(zoomed.view(line.midpoint)))
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: "m", charactersIgnoringModifiers: "m", isARepeat: false, keyCode: 46))
        XCTAssertTrue(window.performKeyEquivalent(with: event))
        let shown = try XCTUnwrap(canvas.viewport)
        XCTAssertTrue(shown.bounds.contains(shown.view(line.midpoint)))
        XCTAssertEqual(canvas.anchor, line.midpoint)
        XCTAssertEqual(shown.scale, zoomed.scale)
        XCTAssertTrue(canvas.cancelInteraction())
        XCTAssertTrue(window.performKeyEquivalent(with: event))
        XCTAssertEqual(canvas.viewport, shown)
        XCTAssertFalse(window.isMiniaturized)
    }

    func testRightClickingAnEarlierLabelUsesThatLineForBothAnchors() throws {
        let model = RulerModel()
        model.showLabels = true
        let image = try Raster(width: 800, height: 500) { _ in }
        XCTAssertTrue(model.accept(Picture(name: "Lines", raster: image, kind: .capture,
                                           calibration: Calibration(pixelsPerPoint: 1), scaleHint: "")))
        let first = Segment(start: CGPoint(x: 125, y: 96), end: CGPoint(x: 375, y: 96))
        model.board.add(first)
        model.board.add(Segment(start: CGPoint(x: 430, y: 365), end: CGPoint(x: 650, y: 365)))
        model.board.setReference(2)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 800, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        window.contentView = canvas
        canvas.markings.frame = canvas.bounds
        for action in LineAnchor.allCases {
            model.board.select(2)
            canvas.refresh()
            _ = try draw(width: 800, height: 500) { _ in canvas.markings.draw(canvas.bounds) }
            XCTAssertEqual(canvas.markings.labels.count, 2)
            let box = try XCTUnwrap(canvas.markings.labels.min { $0.midY < $1.midY })
            let at = CGPoint(x: box.midX, y: box.midY)
            let v = try XCTUnwrap(canvas.viewport)
            XCTAssertGreaterThan(first.distance(to: v.source(at)) * v.scale, 8)
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown,
                location: canvas.convert(at, to: nil), modifierFlags: [], timestamp: 0,
                windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            let menu = try XCTUnwrap(canvas.menu(for: event))
            let item = try XCTUnwrap(menu.items.firstIndex { $0.title == model.text(action.title) })
            menu.performActionForItem(at: item)
            XCTAssertEqual(canvas.anchor, action == .midpoint ? first.midpoint : first.end)
            XCTAssertEqual(model.board.journal.fixedID, 2)
            XCTAssertTrue(canvas.cancelInteraction())
        }
    }

    func testOneSourcePixelAcrossViewScalesAndExactMidpoint() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 800, height: 600)
        canvas.refresh()
        canvas.beginLine(at: .midpoint)
        XCTAssertEqual(canvas.anchor?.x, 312.5)
        canvas.cancelDraft()
        for scale: CGFloat in [0.25, 0.5, 1, 4, 32] {
            canvas.zoom(to: scale)
            let view = try XCTUnwrap(canvas.viewport)
            let start = CGPoint(x: 620, y: 380)
            canvas.anchor = start
            canvas.updateTarget(at: view.view(CGPoint(x: 621, y: 380)), flags: [.option])
            canvas.commitDraft()
            let reading = try XCTUnwrap(model.board.selected)
            XCTAssertEqual(reading.line.length, 1)
            XCTAssertEqual(model.board.length(reading, in: .point), 0.5)
        }
    }
}

extension CanvasTests {
    func testFullScreenFreezeMapsEveryBoundaryToNativeBackingPixels() async throws {
        for density: CGFloat in [1, 2] {
            let model = RulerModel()
            let image = try Raster(width: Int(1024 * density), height: Int(682 * density)) { context in
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: 1024 * density, height: 682 * density))
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 110 * density, y: 20 * density, width: 1, height: 640 * density))
            }
            XCTAssertTrue(model.accept(Picture(name: "Display", raster: image, kind: .capture,
                                               calibration: Calibration(pixelsPerPoint: density), scaleHint: "Known")))
            let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: true)
            canvas.frame = CGRect(x: 0, y: 0, width: 1024, height: 682)
            canvas.refresh()
            let v = try XCTUnwrap(canvas.viewport)
            XCTAssertEqual(v.imageRect, canvas.bounds)
            XCTAssertEqual(v.scale, 1 / density)
            XCTAssertFalse(canvas.hasRulers)
            let edge = CGPoint(x: 110 * density, y: 280 * density)
            XCTAssertEqual(image.hex(at: edge), "#000000")
            for top in [true, false] {
                model.barAtTop = top
                canvas.refresh()
                canvas.zoom(factor: 10)
                XCTAssertEqual(canvas.viewport, v)
                let mark = CGPoint(x: 110, y: 280)
                canvas.updateTarget(at: mark, flags: [])
                XCTAssertEqual(canvas.target?.point, edge)
                canvas.anchor = edge
                canvas.updateTarget(at: CGPoint(x: mark.x + 1 / density, y: mark.y), flags: [.option])
                let pixels = try draw(width: 1024, height: 682) { _ in canvas.drawScene(in: v) }
                XCTAssertNotEqual(pixels.hex(at: mark), "Clear")
                canvas.commitDraft()
                let line = try XCTUnwrap(model.board.selected)
                XCTAssertEqual(line.line.length, 1)
                XCTAssertEqual(model.board.length(line, in: .point), 1 / density)
                XCTAssertEqual(image.hex(at: edge), "#000000")
                XCTAssertEqual(image.hex(at: line.line.end), "#FFFFFF")
            }
        }
    }

    func testReviewingCloselySpacedLinesKeepsEveryEndpointReadable() async throws {
        let image = try Raster(width: 840, height: 520) { _ in }
        let model = RulerModel()
        model.rulers = false
        model.showLabels = true
        XCTAssertTrue(model.accept(Picture(name: "Display", raster: image, kind: .capture,
                                           calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Test")))
        for (index, width) in [52, 53, 40].enumerated() {
            let y = 180 + 44 * index
            model.board.add(Segment(start: CGPoint(x: 312, y: y), end: CGPoint(x: 312 + width, y: y)))
        }
        model.board.add(Segment(start: CGPoint(x: 232, y: 234), end: CGPoint(x: 232, y: 270)))
        model.board.setReference(1)
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 420, height: 260)
        let v = Viewport(size: image.size, bounds: canvas.bounds, scale: 0.5, origin: .zero)
        for id in 1...4 {
            model.board.select(id)
            var labels = [CGRect]()
            _ = try draw(width: 420, height: 260) { _ in labels = canvas.drawMarks(in: v) }
            XCTAssertEqual(labels.count, 4)
            for (index, box) in labels.enumerated() {
                XCTAssertTrue(canvas.bounds.contains(box))
                XCTAssertFalse(labels.prefix(index).contains { box.intersects($0) })
                for item in model.board.visible {
                    for p in [item.line.start, item.line.midpoint, item.line.end] {
                        XCTAssertFalse(box.contains(v.view(p)), "Label \(box) covers \(item.tag) with \(id) selected")
                    }
                }
            }
        }
    }

    func testLeaderNeverDrawsAcrossAnExistingNumber() async throws {
        let bounds = CGRect(x: 0, y: 0, width: 410, height: 150)
        let previous = CGRect(x: 150, y: 96, width: 112, height: 28)
        let viewport = Viewport(size: bounds.size, bounds: bounds, scale: 1, origin: .zero)
        var pen = Annotations(viewport: viewport, bounds: bounds, occupied: [previous], alignCallouts: true)
        let line = Segment(start: CGPoint(x: 180, y: 132), end: CGPoint(x: 232, y: 132))
        pen.protectStroke(line)
        let result = try draw(width: 410, height: 150) { _ in
            pen.line(line, tag: "C", caption: "20 pt", color: Ink.graphite)
        }
        XCTAssertEqual(pen.occupied.count, 2)
        let middle = CGPoint(x: previous.midX, y: previous.midY)
        XCTAssertEqual(result.hex(at: middle), "Clear")
        XCTAssertEqual(result.hex(at: CGPoint(x: middle.x - 1, y: middle.y)), "Clear")
    }
}
