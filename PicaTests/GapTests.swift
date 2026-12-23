import XCTest
import CoreGraphics
@testable import Pica

final class GapTests: XCTestCase {
    func testGapToACharacterUsesItsProjectingStrokeAndDoesNotCrossTheNextRow() throws {
        // A T-shaped glyph. At the pointer height the stem begins at 28,
        // but the top bar begins at 20. Another label above begins at 14.
        for vertical in [false, true] {
            for reverse in [false, true] {
                for dark in [false, true] {
                    for scale in [1, 2] {
                        let size = 100 * scale
                        let side = CGFloat(scale)
                        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                            let along = (reverse ? 100 - x : x) * side
                            return vertical ? CGPoint(x: y * side, y: along) : CGPoint(x: along, y: y * side)
                        }
                        let image = try Raster(width: size, height: size) { ctx in
                            ctx.translateBy(x: 0, y: CGFloat(size))
                            ctx.scaleBy(x: 1, y: -1)
                            ctx.setFillColor(gray: dark ? 0 : 1, alpha: 1)
                            ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
                            ctx.setFillColor(gray: dark ? 1 : 0, alpha: 1)
                            for (x, y, width, height): (CGFloat, CGFloat, CGFloat, CGFloat) in [
                                (14, 18, 20, 6), (20, 30, 19, 4), (28, 34, 3, 20)
                            ] {
                                let a = point(x, y), b = point(x + width, y + height)
                                ctx.fill(CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                                                width: abs(a.x - b.x), height: abs(a.y - b.y)))
                            }
                        }
                        let pointer = point(9, 44)
                        let gap = try XCTUnwrap(GapFinder.resolve(pointer, raster: image, zoom: 1 / side))
                        XCTAssertEqual(gap.horizontal, !vertical)
                        XCTAssertEqual(gap.line.length, 20 * side)
                        let cross = vertical ? gap.line.start.x : gap.line.start.y
                        XCTAssertTrue((30 * side..<34 * side).contains(cross))
                        XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 1 / side)?.line, gap.line)
                        // An ordinary drag may intentionally measure to the stem.
                        let manual = EdgeFinder.resolve(point(27, 44), raster: image, zoom: 1 / side,
                                                        anchor: point(0, 44), lockAxis: true)
                        XCTAssertEqual(manual.point.distance(to: point(0, 44)), 28 * side)
                    }
                }
            }
        }
    }

    func testGapAntialiasedShoulderDoesNotCountAsASolidBar() throws {
        // The largest color step is at x=20 but the bar doesn't reach half
        // of the full stroke contrast until x=21. Aim first at its stem.
        let image = try Raster(width: 92, height: 100) { ctx in
            ctx.translateBy(x: 0, y: 100)
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 92, height: 100))
            for (x, value): (Int, CGFloat) in [(20, 93), (21, 159), (22, 245)] {
                ctx.setFillColor(gray: value / 255, alpha: 1)
                ctx.fill(CGRect(x: x, y: 20, width: 40 - x, height: 3))
            }
            ctx.fill(CGRect(x: 28, y: 23, width: 4, height: 19))
        }
        let gap = try XCTUnwrap(GapFinder.resolve(CGPoint(x: 10, y: 36), raster: image, zoom: 1))
        XCTAssertTrue(gap.horizontal)
        XCTAssertEqual(gap.line.end.x, 21)
        XCTAssertTrue((20..<23).contains(gap.line.end.y))
        XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 1), gap)
    }

    func testOnePixelStemKeepsItsNearEdgeEvenWhenTheFarSideIsSharper() throws {
        // Antialiasing puts a little ink in the previous cell. The step
        // out of this one-pixel stroke is stronger than the step into it.
        for reverse in [false, true] {
            for vertical in [false, true] {
                let image = try Raster(width: 80, height: 80) { ctx in
                    ctx.translateBy(x: 0, y: 80)
                    ctx.scaleBy(x: 1, y: -1)
                    ctx.setFillColor(gray: 0, alpha: 1)
                    ctx.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
                    for (x, value): (Int, CGFloat) in [(20, 31), (21, 245), (28, 245)] {
                        ctx.setFillColor(gray: value / 255, alpha: 1)
                        let offset = reverse ? 79 - x : x
                        ctx.fill(vertical ? CGRect(x: 26, y: offset, width: 13, height: 1)
                                          : CGRect(x: offset, y: 26, width: 1, height: 13))
                    }
                }
                let offset = reverse ? 70 : 10
                let p = vertical ? CGPoint(x: 33, y: offset) : CGPoint(x: offset, y: 33)
                let gap = try XCTUnwrap(GapFinder.resolve(p, raster: image, zoom: 1))
                XCTAssertEqual(gap.horizontal, !vertical)
                XCTAssertEqual(gap.line.length, 21)
                XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 1), gap)
            }
        }
    }

    func testAWeakTipCanFinishOnTheStrongerNeighboringRow() throws {
        let image = try Raster(width: 112, height: 72) { ctx in
            ctx.translateBy(x: 0, y: 72)
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 112, height: 72))
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 24, y: 24, width: 2, height: 21))
            ctx.fill(CGRect(x: 21, y: 36, width: 3, height: 1))
            ctx.setFillColor(gray: 0.4, alpha: 1)
            ctx.fill(CGRect(x: 20, y: 35, width: 2, height: 1))
        }
        let gap = try XCTUnwrap(GapFinder.resolve(CGPoint(x: 10, y: 35), raster: image, zoom: 1))
        XCTAssertEqual(gap.line.end, CGPoint(x: 21, y: 36))
        XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 1), gap)
    }

    func testSmallRoundMarkRepeatsAtItsWidestRowWithoutJumpingToTheNextMark() throws {
        let image = try Raster(width: 80, height: 60) { ctx in
            ctx.translateBy(x: 0, y: 60)
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 22, y: 22, width: 2, height: 3))
            ctx.fill(CGRect(x: 21, y: 23, width: 4, height: 1))
            ctx.fill(CGRect(x: 19, y: 33, width: 4, height: 3))
        }
        let gap = try XCTUnwrap(GapFinder.resolve(CGPoint(x: 11, y: 26), raster: image, zoom: 1))
        XCTAssertEqual(gap.line.end, CGPoint(x: 21, y: 23))
        XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 1), gap)
        XCTAssertNil(GapFinder.resolve(CGPoint(x: 11, y: 29), raster: image, zoom: 1))
    }

    func testDisconnectedGlyphNeedsEvidenceOfTheSameTextLine() throws {
        // The lower part projects further toward the wall. A second glyph
        // connects the rows of text, but it must not bridge a large gap.
        for (space, continuation, expected) in [(2, true, 19), (2, false, 27), (7, true, 27)] {
            let image = try Raster(width: 156, height: 110) { ctx in
                ctx.translateBy(x: 0, y: 110)
                ctx.scaleBy(x: 1, y: -1)
                ctx.setFillColor(gray: 1, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: 156, height: 110))
                ctx.setFillColor(gray: 0, alpha: 1)
                ctx.fill(CGRect(x: 27, y: 24, width: 29, height: 22))
                ctx.fill(CGRect(x: 19, y: 46 + space, width: 46, height: 17))
                if continuation { ctx.fill(CGRect(x: 89, y: 24, width: 4, height: 47)) }
            }
            let p = CGPoint(x: 10, y: 37)
            let gap = try XCTUnwrap(GapFinder.resolve(p, raster: image, zoom: 0.5))
            XCTAssertEqual(gap.line.length, CGFloat(expected))
            XCTAssertEqual(GapFinder.resolve(gap.line.midpoint, raster: image, zoom: 0.5), gap)
            let direct = EdgeFinder.resolve(CGPoint(x: 26, y: 37), raster: image, zoom: 0.5,
                                            anchor: CGPoint(x: 0, y: 37), lockAxis: true)
            XCTAssertEqual(direct.point, CGPoint(x: 27, y: 37))
        }
    }

    func testGapMustKeepItsAnchorAndNeverJumpAcrossThePointer() throws {
        let image = try Raster(width: 120, height: 90) { ctx in
            ctx.translateBy(x: 0, y: 90)
            ctx.scaleBy(x: 1, y: -1)
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 120, height: 90))
            ctx.setFillColor(gray: 0, alpha: 1)
            ctx.fill(CGRect(x: 10, y: 0, width: 8, height: 90))
            ctx.fill(CGRect(x: 34, y: 20, width: 18, height: 3))
            ctx.fill(CGRect(x: 44, y: 23, width: 4, height: 20))
        }
        let margin = try XCTUnwrap(GapFinder.resolve(CGPoint(x: 25, y: 34), raster: image, zoom: 1))
        XCTAssertEqual(margin.line.start.x, 18)
        XCTAssertEqual(margin.line.length, 16)
        let inside = try XCTUnwrap(GapFinder.resolve(CGPoint(x: 41, y: 34), raster: image, zoom: 1))
        XCTAssertEqual(inside.line.start.x, 18)
        XCTAssertEqual(inside.line.length, 26)
    }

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
