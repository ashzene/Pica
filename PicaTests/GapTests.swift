import XCTest
import CoreGraphics
@testable import Pica

final class GapTests: XCTestCase {
    func testVisibleRunAndReverseAxis() throws {
        let raster = try Raster(width: 200, height: 120) { c in
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 200, height: 120))
            c.setFillColor(CGColor(gray: 0.2, alpha: 1))
            for rect in [CGRect(x: 15, y: 10, width: 60, height: 100),
                         CGRect(x: 116, y: 10, width: 45, height: 100),
                         CGRect(x: 10, y: 15, width: 180, height: 2),
                         CGRect(x: 10, y: 104, width: 180, height: 1)] { c.fill(rect) }
        }
        for zoom: CGFloat in [0.2, 0.5, 1, 3, 8] {
            let center = CGPoint(x: 98, y: 60)
            let h = try XCTUnwrap(GapFinder.resolve(center, raster: raster, zoom: zoom))
            XCTAssertTrue(h.horizontal)
            XCTAssertEqual(h.line.start.y, center.y)
            for y in [center.y.nextUp, center.y.nextDown] {
                let nearby = CGPoint(x: center.x, y: y)
                XCTAssertEqual(GapFinder.resolve(nearby, raster: raster, zoom: zoom), h)
            }
            XCTAssertEqual(GapFinder.resolve(h.line.midpoint, raster: raster, zoom: zoom), h)
            XCTAssertEqual(h.line.start.x, 75)
            XCTAssertEqual(h.line.end.x, 116)
            XCTAssertEqual(h.line.length, 41)
            XCTAssertTrue(h.nearestEnd(to: center).verticalEdge)
            let v = try XCTUnwrap(GapFinder.resolve(center, raster: raster, zoom: zoom, alternate: true))
            XCTAssertFalse(v.horizontal)
            XCTAssertEqual(v.line.start.x, center.x)
            XCTAssertEqual(GapFinder.resolve(v.line.midpoint, raster: raster, zoom: zoom, alternate: true), v)
            XCTAssertEqual(v.line.start.y, 16)
            XCTAssertEqual(v.line.end.y, 103)
            XCTAssertEqual(v.line.length, 87)
        }
    }

    func testFeaturelessImagesAndBounds() throws {
        for (w, h) in [(1, 1), (1, 40), (300, 1), (500, 240)] {
            let empty = try Raster(width: w, height: h) { _ in }
            for p in [CGPoint.zero, CGPoint(x: w, y: h), CGPoint(x: -1, y: -1), CGPoint(x: CGFloat.nan, y: 0)] {
                XCTAssertNil(GapFinder.resolve(p, raster: empty, zoom: 0.5))
            }
        }
    }

    @MainActor
    func testHoldingAndReleasingDoesNotSaveButAClickDoes() async throws {
        let model = RulerModel()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        canvas.frame = CGRect(x: 0, y: 0, width: 790, height: 520)
        canvas.refresh()
        let v = try XCTUnwrap(canvas.viewport)
        let cursor = v.view(CGPoint(x: 312, y: 478))
        let before = model.board.journal
        canvas.setGapHeld(true, at: cursor)
        XCTAssertEqual(canvas.gap?.line.length, 33)
        canvas.setGapHeld(false)
        XCTAssertEqual(model.board.journal, before)
        XCTAssertNil(canvas.gap)
        canvas.setGapHeld(true, at: cursor)
        canvas.keepGap()
        canvas.setGapHeld(false)
        let line = try XCTUnwrap(model.board.selected)
        XCTAssertEqual(line.name, "Lower inset")
        XCTAssertEqual(model.board.comparison(line, in: .point)?.difference, 0.5)
        model.board.undo()
        XCTAssertEqual(model.board.journal, before)
        canvas.anchor = .zero
        canvas.setGapHeld(true, at: cursor)
        XCTAssertFalse(canvas.gapHeld)
    }
}
