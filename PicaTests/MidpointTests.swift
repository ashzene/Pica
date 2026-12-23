import XCTest
import CoreGraphics
@testable import Pica

final class MidpointTests: XCTestCase {
    private func stripes(horizontal: Bool, inverted: Bool = false,
                         spans: [Range<Int>] = [64..<65, 120..<122], length: Int = 140) throws -> Raster {
        try Raster(width: 210, height: 210) { context in
            context.translateBy(x: 0, y: 210)
            context.scaleBy(x: 1, y: -1)
            context.setFillColor(CGColor(gray: inverted ? 0 : 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 210, height: 210))
            context.setFillColor(CGColor(gray: inverted ? 0.18 : 0.8, alpha: 1))
            for range in spans {
                let rect = horizontal
                    ? CGRect(x: 30, y: range.lowerBound, width: length, height: range.count)
                    : CGRect(x: range.lowerBound, y: 30, width: range.count, height: length)
                context.fill(rect)
            }
        }
    }

    func testUnequalStrokesUseCentersWithoutQuantizing() throws {
        for horizontal in [true, false] {
            for inverted in [true, false] {
                let r = try stripes(horizontal: horizontal, inverted: inverted)
                for scale: CGFloat in [0.25, 0.5, 1, 2, 4] {
                    let cursor = horizontal ? CGPoint(x: 85, y: 93) : CGPoint(x: 93, y: 85)
                    let result = EdgeFinder.resolve(cursor, raster: r, zoom: scale)
                    let guide = try XCTUnwrap(result.midpoint)
                    XCTAssertEqual(guide.first, 64.5)
                    XCTAssertEqual(guide.last, 121)
                    XCTAssertEqual(guide.middle, 92.75)
                    XCTAssertEqual(guide.middle / 2, 46.375)
                    XCTAssertEqual(guide.ends(through: result.point).midpoint, result.point)
                    XCTAssertEqual(guide.axis, horizontal ? .vertical : .horizontal)
                    XCTAssertEqual(horizontal ? result.point.y : result.point.x, guide.middle)
                    XCTAssertEqual(result.hint, "Midpoint")
                    XCTAssertEqual(result.guidesY, horizontal)
                    XCTAssertEqual(result.guidesX, !horizontal)
                    XCTAssertTrue(result.hasSnap)
                    XCTAssertFalse(result.hasEdge)
                }
            }
        }
    }

    func testFreeMotionAndAxisLock() throws {
        let raster = try stripes(horizontal: true)
        let cursor = CGPoint(x: 91, y: 94)
        let free = EdgeFinder.resolve(cursor, raster: raster, zoom: 1, snap: false)
        XCTAssertEqual(free.point, cursor)
        XCTAssertNil(free.midpoint)
        let x = EdgeFinder.resolve(cursor, raster: raster, zoom: 1, anchor: CGPoint(x: 3, y: 92), lockAxis: true)
        XCTAssertEqual(x.point.y, 92)
        XCTAssertNil(x.midpoint)
        let y = EdgeFinder.resolve(cursor, raster: raster, zoom: 1, anchor: CGPoint(x: 88, y: 0), lockAxis: true)
        XCTAssertEqual(y.point, CGPoint(x: 88, y: 92.75))
        XCTAssertNil(EdgeFinder.resolve(CGPoint(x: 88, y: 99), raster: raster, zoom: 1).midpoint)
        XCTAssertNil(EdgeFinder.resolve(cursor, raster: raster, zoom: 4).midpoint)
        XCTAssertNil(EdgeFinder.resolve(CGPoint(x: 12, y: 93), raster: raster, zoom: 1).midpoint)
    }

    func testNearerEdgeAndShortFragmentsWinOverFalseMiddle() throws {
        let r = try stripes(horizontal: true, spans: [64..<65, 92..<93, 120..<122])
        let near = EdgeFinder.resolve(CGPoint(x: 90, y: 92), raster: r, zoom: 1)
        XCTAssertTrue(near.horizontalEdge)
        XCTAssertNil(near.midpoint)
        let short = try stripes(horizontal: true, length: 7)
        XCTAssertNil(EdgeFinder.resolve(CGPoint(x: 34, y: 93), raster: short, zoom: 1).midpoint)
    }

    func testMarkedParallelSegmentsUseTheirOverlapAndNearestPair() throws {
        let raster = try Raster(width: 300, height: 300) { _ in }
        func rule(_ y: CGFloat) -> Segment {
            Segment(start: CGPoint(x: 190, y: y), end: CGPoint(x: 30, y: y))
        }
        let lines = [rule(143), rule(48.5), rule(100), Segment(start: .zero, end: CGPoint(x: 180, y: 148))]
        let cursor = CGPoint(x: 128, y: 75)
        let result = EdgeFinder.resolve(cursor, raster: raster, zoom: 1, lines: lines)
        XCTAssertEqual(result.point, CGPoint(x: 128, y: 74.25))
        XCTAssertEqual(result.midpoint?.last, 100)
        XCTAssertNil(EdgeFinder.resolve(CGPoint(x: 193, y: 75), raster: raster, zoom: 1, lines: lines).midpoint)
        XCTAssertNil(EdgeFinder.resolve(cursor, raster: raster, zoom: 1, snap: false, lines: lines).midpoint)
        let rotated = lines.map { Segment(start: CGPoint(x: $0.start.y, y: $0.start.x),
                                           end: CGPoint(x: $0.end.y, y: $0.end.x)) }
        let other = EdgeFinder.resolve(CGPoint(x: 75, y: 128), raster: raster, zoom: 1, lines: rotated)
        XCTAssertEqual(other.point, CGPoint(x: 74.25, y: 128))
    }

    @MainActor
    func testStudyCenterInBothDirections() async throws {
        let r = SpacingStudy.make().current.raster
        for x in [780, 860] {
            let top = EdgeFinder.resolve(CGPoint(x: x, y: 105), raster: r, zoom: 0.5)
            XCTAssertEqual(top.point.y, 104)
            let center = EdgeFinder.resolve(CGPoint(x: x, y: 408), raster: r, zoom: 0.5, anchor: top.point)
            XCTAssertEqual(center.point, CGPoint(x: x, y: 411))
            let guide = try XCTUnwrap(center.midpoint)
            XCTAssertEqual(guide.first, 341)
            XCTAssertEqual(guide.last, 481)
            XCTAssertEqual(guide.ends(through: center.point).length / 2, 70)
            XCTAssertEqual((center.point.y - top.point.y) / 2, 153.5)
            let reverse = EdgeFinder.resolve(CGPoint(x: x, y: 414), raster: r, zoom: 0.5)
            XCTAssertEqual(center.point, reverse.point)
        }
    }
}
