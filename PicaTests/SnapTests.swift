import XCTest
import CoreGraphics
@testable import Pica

final class SnapTests: XCTestCase {
    func sample() throws -> Raster {
        try Raster(width: 240, height: 180) { c in
            c.translateBy(x: 0, y: 180)
            c.scaleBy(x: 1, y: -1)
            c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
            c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
            c.fill(CGRect(x: 20, y: 24, width: 100, height: 60))
            c.setFillColor(CGColor(srgbRed: 0.87, green: 0.87, blue: 0.87, alpha: 1))
            c.fill(CGRect(x: 60, y: 120, width: 81, height: 1))
            c.setFillColor(CGColor(srgbRed: 0.97, green: 0.97, blue: 0.97, alpha: 1))
            c.fill(CGRect(x: 20, y: 154, width: 190, height: 7))
        }
    }

    func testCorrectOrientationAndRoundTrip() throws {
        let original = try sample()
        let copy = try Raster(original.image)
        for raster in [original, copy] {
            XCTAssertEqual(raster.hex(at: CGPoint(x: 20, y: 24)), "#000000")
            XCTAssertEqual(raster.hex(at: CGPoint(x: 19, y: 24)), "#FFFFFF")
            XCTAssertEqual(raster.hex(at: CGPoint(x: 20, y: 23)), "#FFFFFF")
            XCTAssertEqual(raster.hex(at: CGPoint(x: 20, y: 156)), "#F7F7F7")
            XCTAssertEqual(raster.hex(at: CGPoint(x: 240, y: 180)), "#FFFFFF")
        }
    }

    func testCornersWidthsAndCenters() throws {
        let raster = try sample()
        let a = EdgeFinder.resolve(CGPoint(x: 19, y: 22), raster: raster, zoom: 1)
        let b = EdgeFinder.resolve(CGPoint(x: 122, y: 86), raster: raster, zoom: 1)
        XCTAssertEqual(a.point, CGPoint(x: 20, y: 24))
        XCTAssertEqual(b.point, CGPoint(x: 120, y: 84))
        XCTAssertEqual(a.hint, "Corner")
        XCTAssertEqual(Segment(start: a.point, end: b.point).midpoint, CGPoint(x: 70, y: 54))
    }

    func testHairlineEndpointBothDirections() throws {
        let raster = try sample()
        for zoom: CGFloat in [0.5, 1, 2] {
            let a = EdgeFinder.resolve(CGPoint(x: 58, y: 120.25), raster: raster, zoom: zoom)
            let b = EdgeFinder.resolve(CGPoint(x: 143, y: 120.25), raster: raster, zoom: zoom)
            XCTAssertEqual(a.point.x, 60)
            XCTAssertEqual(b.point.x, 141)
            XCTAssertEqual(b.point.x - a.point.x, 81)
        }
    }

    func testOptionShiftAndStraightening() throws {
        let raster = try sample()
        let raw = CGPoint(x: 118, y: 25)
        let anchor = CGPoint(x: 20, y: 26)
        let free = EdgeFinder.resolve(raw, raster: raster, zoom: 1, anchor: anchor, snap: false)
        XCTAssertEqual(free.point, raw)
        XCTAssertFalse(free.hasEdge)
        let locked = EdgeFinder.resolve(raw, raster: raster, zoom: 1, anchor: anchor, snap: false, lockAxis: true)
        XCTAssertEqual(locked.point, CGPoint(x: 118, y: 26))
        let straight = EdgeFinder.resolve(raw, raster: raster, zoom: 1, anchor: anchor)
        XCTAssertEqual(straight.point, CGPoint(x: 120, y: 26))
        XCTAssertEqual(straight.alignment, .horizontal)
        let diagonal = EdgeFinder.resolve(raw, raster: raster, zoom: 1, anchor: .zero)
        XCTAssertEqual(diagonal.point, CGPoint(x: 120, y: 24))
    }

    func testStraighteningAllowsSmallDriftOnlyAcrossAnUnbrokenGap() throws {
        for vertical in [false, true] {
            func point(_ main: CGFloat, _ cross: CGFloat) -> CGPoint {
                vertical ? CGPoint(x: cross, y: main) : CGPoint(x: main, y: cross)
            }
            for interrupted in [false, true] {
                let bitmap = try Raster(width: 240, height: 240) { context in
                    context.translateBy(x: 0, y: 240)
                    context.scaleBy(x: 1, y: -1)
                    context.setFillColor(CGColor(gray: 1, alpha: 1))
                    context.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
                    context.setFillColor(CGColor(gray: 0, alpha: 1))
                    let bands = interrupted ? [20, 70, 110] : [20, 110]
                    for band in bands {
                        let a = point(CGFloat(band), 35)
                        let b = point(CGFloat(band + 20), 140)
                        context.fill(CGRect(x: a.x, y: a.y, width: b.x-a.x, height: b.y-a.y))
                    }
                }
                for reverse in [false, true] {
                    let anchor = point(reverse ? 110 : 40, 80)
                    let end: CGFloat = reverse ? 40 : 110
                    let tip = point(end, 84)
                    let result = EdgeFinder.resolve(tip, raster: bitmap, zoom: 1, anchor: anchor)
                    XCTAssertEqual(result.point, point(end, interrupted ? 84 : 80))
                    XCTAssertEqual(result.alignment, interrupted ? nil : (vertical ? .vertical : .horizontal))
                    for free in [
                        EdgeFinder.resolve(tip, raster: bitmap, zoom: 1, anchor: anchor, snap: false),
                        EdgeFinder.resolve(tip, raster: bitmap, zoom: 1, anchor: anchor, straighten: false),
                        EdgeFinder.resolve(tip, raster: bitmap, zoom: 1, anchor: anchor, radius: 2),
                        EdgeFinder.resolve(tip, raster: bitmap, zoom: 2, anchor: anchor)
                    ] {
                        XCTAssertNil(free.alignment)
                        XCTAssertEqual(free.point, tip)
                    }
                    let unrelated = EdgeFinder.resolve(point(110, 84), raster: bitmap, zoom: 1, anchor: point(55, 80))
                    XCTAssertNil(unrelated.alignment)
                }
            }
        }
    }

    func testShadowRejectionAndRadius() throws {
        let raster = try sample()
        XCTAssertFalse(EdgeFinder.resolve(CGPoint(x: 70, y: 155), raster: raster, zoom: 1).hasEdge)
        XCTAssertFalse(EdgeFinder.resolve(CGPoint(x: 122, y: 48), raster: raster, zoom: 8).hasEdge)
        XCTAssertEqual(EdgeFinder.resolve(CGPoint(x: -5, y: 185), raster: raster, zoom: 1).point, CGPoint(x: 0, y: 180))
    }

    func testFaintFlatWindowEdgesInBothOrientationsAndThemes() throws {
        for vertical in [false, true] {
            for dark in [false, true] {
                func p(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
                    vertical ? CGPoint(x: across, y: along) : CGPoint(x: along, y: across)
                }
                let image = try Raster(width: 190, height: 190) { c in
                    c.translateBy(x: 0, y: 190)
                    c.scaleBy(x: 1, y: -1)
                    func paint(_ value: CGFloat, at start: CGFloat) {
                        let channel = value / 255
                        c.setFillColor(CGColor(srgbRed: channel, green: channel, blue: channel, alpha: 1))
                        let size = vertical ? CGSize(width: 190, height: 190-start) : CGSize(width: 190-start, height: 190)
                        c.fill(CGRect(origin: p(start, 0), size: size))
                    }
                    paint(dark ? 11 : 255, at: 0)
                    paint(dark ? 6 : 250, at: 60)
                    paint(dark ? 210 : 30, at: 92)
                }
                for zoom: CGFloat in [0.3, 0.5, 1, 2] {
                    let edge = EdgeFinder.resolve(p(58, 48), raster: image, zoom: zoom)
                    XCTAssertTrue(edge.hasEdge)
                    XCTAssertEqual(edge.point, p(60, 48))
                    let gap = try XCTUnwrap(GapFinder.resolve(p(81, 48), raster: image, zoom: zoom))
                    XCTAssertEqual(gap.line, Segment(start: p(60, 48), end: p(92, 48)))
                }
            }
        }
    }

    func testFaintNoiseAndGradientsDoNotBecomeWindowBoundaries() throws {
        let texture = try Raster(width: 144, height: 128) { c in
            for x in 0..<144 {
                let channel = CGFloat(x / 3 * 5) / 255
                c.setFillColor(CGColor(srgbRed: channel, green: channel, blue: channel, alpha: 1))
                c.fill(CGRect(x: x, y: 0, width: 1, height: 128))
            }
        }
        for x in 10..<126 {
            let p = CGPoint(x: x, y: 44)
            XCTAssertFalse(EdgeFinder.resolve(p, raster: texture, zoom: 1).hasSnap)
            XCTAssertNil(GapFinder.resolve(p, raster: texture, zoom: 1))
        }
        let isolated = try Raster(width: 128, height: 128) { c in
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            c.setFillColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 1))
            c.fill(CGRect(x: 38, y: 55, width: 57, height: 4))
        }
        XCTAssertFalse(EdgeFinder.resolve(CGPoint(x: 38, y: 71), raster: isolated, zoom: 1).hasSnap)
        XCTAssertNil(GapFinder.resolve(CGPoint(x: 32, y: 71), raster: isolated, zoom: 1))
    }

    func testAxisLockSamplesTheIntendedRowInsteadOfAnUnrelatedEdge() throws {
        for vertical in [false, true] {
            func point(_ axis: CGFloat, _ cross: CGFloat) -> CGPoint {
                vertical ? CGPoint(x: cross, y: axis) : CGPoint(x: axis, y: cross)
            }
            let raster = try Raster(width: 240, height: 240) { c in
                c.translateBy(x: 0, y: 240)
                c.scaleBy(x: 1, y: -1)
                c.setFillColor(CGColor(gray: 1, alpha: 1))
                c.fill(CGRect(x: 0, y: 0, width: 240, height: 240))
                c.setFillColor(CGColor(gray: 0.2, alpha: 1))
                let size = vertical ? CGSize(width: 1, height: 100) : CGSize(width: 100, height: 1)
                c.fill(CGRect(origin: point(44, 60), size: size))
                c.fill(CGRect(origin: point(42, 86), size: size))
            }
            for zoom: CGFloat in [0.25, 0.5, 1, 2, 3] {
                let hit = EdgeFinder.resolve(point(42, 86), raster: raster, zoom: zoom,
                                             anchor: point(0, 60), lockAxis: true)
                XCTAssertEqual(hit.point, point(44, 60))
                XCTAssertTrue(hit.hasEdge)
                let clear = EdgeFinder.resolve(point(43, 86), raster: raster, zoom: zoom,
                                               anchor: point(0, 100), lockAxis: true)
                XCTAssertEqual(clear.point, point(43, 100))
                XCTAssertFalse(clear.hasEdge)
            }
        }
    }

    func testFlatWindowEdgeKeepsTheIntendedColumnPastARoundedCorner() throws {
        // A close estimate of a window corner: the first rows grow wider.
        // A stroke sits inside the straight part of the window's top edge.
        for vertical in [true, false] {
            func point(_ cross: CGFloat, _ axis: CGFloat) -> CGPoint {
                vertical ? CGPoint(x: cross, y: axis) : CGPoint(x: axis, y: cross)
            }
            for inset: CGFloat in [0, 40] {
                let raster = try Raster(width: 160, height: 160) { c in
                    c.translateBy(x: 0, y: 160)
                    c.scaleBy(x: 1, y: -1)
                    c.setFillColor(CGColor(gray: 0.4, alpha: 1))
                    c.fill(CGRect(x: 0, y: 0, width: 160, height: 160))
                    c.setFillColor(CGColor(gray: 1, alpha: 1))
                    for row in 0..<80 {
                        let start = CGFloat(max(0, 11 - row * 3))
                        let size = vertical ? CGSize(width: 145, height: 1) : CGSize(width: 1, height: 145)
                        c.fill(CGRect(origin: point(start, inset + CGFloat(row)), size: size))
                    }
                    c.setFillColor(CGColor(gray: 0, alpha: 1))
                    let size = vertical ? CGSize(width: 15, height: 3) : CGSize(width: 3, height: 15)
                    c.fill(CGRect(origin: point(23, inset+29), size: size))
                }
                for zoom: CGFloat in [0.2, 0.25, 1.0/3, 0.5, 1, 2] {
                    for offset: CGFloat in [0, 0.5, 1] {
                        let a = EdgeFinder.resolve(point(29, inset+offset), raster: raster, zoom: zoom)
                        XCTAssertEqual(a.point, point(29, inset))
                        let b = EdgeFinder.resolve(point(30, inset+27), raster: raster, zoom: zoom,
                                                   anchor: a.point, lockAxis: true)
                        XCTAssertEqual(b.point, point(29, inset+29))
                        XCTAssertTrue(b.hasEdge)
                    }
                }
            }
        }
    }

    func testSmallestImageAndOuterEdges() throws {
        for (w, h) in [(1, 1), (2, 1), (1, 50), (50, 1), (51, 62)] {
            let image = try Raster(width: w, height: h) { _ in }
            for x in [-2, 0, 1, w - 1, w, w + 2] {
                for y in [-1, 0, 1, h - 1, h, h + 1] {
                    let snapped = EdgeFinder.resolve(CGPoint(x: x, y: y), raster: image, zoom: 0.5)
                    XCTAssertEqual(snapped.point, snapped.point.clamped(to: image.size))
                }
            }
        }
    }
}
