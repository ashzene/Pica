import CoreGraphics
import Foundation

/// A cropped window gives a detector the outer boundary for free. Instead place
/// the unmodified offscreen fixture inside a larger image with known margins.
/// The probes use window geometry only to specify pointer paths and check the result.
@main enum CheckWindowEdges {
    struct Failure: Error { let detail: String }

    private struct Probe {
        let start: CGPoint
        let end: CGPoint
        var horizontal: Bool { start.y == end.y }
        var sign: CGFloat { start.x + start.y < end.x + end.y ? 1 : -1 }

        func moved(_ point: CGPoint, along: CGFloat, cross: CGFloat) -> CGPoint {
            CGPoint(x: point.x + (horizontal ? along * sign : cross),
                    y: point.y + (horizontal ? cross : along * sign))
        }

        func matchesSpan(_ line: Segment) -> Bool {
            let a = horizontal ? line.start.x : line.start.y
            let b = horizontal ? line.end.x : line.end.y
            let first = horizontal ? start.x : start.y
            let last = horizontal ? end.x : end.y
            return min(a, b) == min(first, last) && max(a, b) == max(first, last)
                && (horizontal ? line.dy == 0 : line.dx == 0)
        }

        func matches(_ line: Segment, scale: CGFloat) -> Bool {
            matchesSpan(line) && line.midpoint.distance(to: Segment(start: start, end: end).midpoint) <= 1.5 * scale
        }
    }

    /// The first pointer sample varies around the window border. Independently
    /// vary where the second sample falls along and across the target, then
    /// repeat in reverse. Aiming past the near edge deliberately introduces
    /// ambiguity. Report that subset separately, without assuming the user
    /// always intended the inner or the outer side of a stroke.
    private struct Trials {
        var total = 0
        var exact = 0

        mutating func add(_ hit: Bool) {
            total += 1
            if hit { exact += 1 }
        }
    }

    static func main() throws {
        var approach = Trials()
        var past = [CGFloat: Trials]()
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        var drags = 0, gaps = 0, centers = 0
        for factor in [1, 2] {
            for mode in ["dark", "light"] {
                let name = "menu-zh-Hans-\(mode)-1-idle@\(factor)x.png"
                let image = try ImportedImage.decode(Data(contentsOf: root.appendingPathComponent(name)), name: name)
                let d = image.scale
                let x = 87 * d, y = 65 * d
                let w = image.raster.size.width, h = image.raster.size.height
                guard w == 340*d, h == 201*d else { throw Failure(detail: "Unexpected fixture size") }
                let title = x + floor(26.5*d)
                let probes = [
                    Probe(start: CGPoint(x: title, y: y), end: CGPoint(x: title, y: y+26*d)),
                    Probe(start: CGPoint(x: x+50*d, y: y+h), end: CGPoint(x: x+50*d, y: y+h-26*d)),
                    Probe(start: CGPoint(x: x, y: y+90*d), end: CGPoint(x: x+20*d, y: y+90*d)),
                    Probe(start: CGPoint(x: x+w, y: y+133*d), end: CGPoint(x: x+w-20*d, y: y+133*d))
                ]
                let backgrounds: [(gray: CGFloat, shadow: CGFloat)] = [
                    (0.58, 0.25), (0.30, 0), (mode == "light" ? 0.88 : 0.14, 0.18),
                    (mode == "light" ? 1 : 0.043, 0)
                ]
                for background in backgrounds {
                    let width = Int(w + x*2), height = Int(h + y*2)
                    let raster = try Raster(width: width, height: height) { context in
                        context.setFillColor(CGColor(gray: background.gray, alpha: 1))
                        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                        if background.shadow > 0 {
                            context.setShadow(offset: CGSize(width: 0, height: -6*d), blur: 15*d,
                                              color: CGColor(gray: 0, alpha: background.shadow))
                        }
                        context.interpolationQuality = .none
                        context.draw(image.raster.image, in: CGRect(x: x, y: y, width: w, height: h))
                    }
                    for magnification: CGFloat in [0.5, 1, 1.75] {
                        let zoom = magnification / d
                        let trial = "\(name) at \(magnification) on gray \(background.gray)"
                        for probe in probes {
                            let midpoint = Segment(start: probe.start, end: probe.end).midpoint
                            for cross: CGFloat in [-d, 0, d] {
                                let tip = probe.moved(midpoint, along: 0, cross: cross)
                                guard let gap = GapFinder.resolve(tip, raster: raster, zoom: zoom),
                                      probe.matches(gap.line, scale: d) else {
                                    throw Failure(detail: "Gap \(trial) at \(tip)")
                                }
                                gaps += 1
                                for error: CGFloat in [-d, 0, d] {
                                    let first = probe.moved(probe.start, along: error, cross: cross)
                                    let second = probe.moved(probe.end, along: -d, cross: cross)
                                    let a = EdgeFinder.resolve(first, raster: raster, zoom: zoom)
                                    let b = EdgeFinder.resolve(second, raster: raster, zoom: zoom, anchor: a.point)
                                    guard a.hasEdge, b.hasEdge,
                                          probe.matches(Segment(start: a.point, end: b.point), scale: d) else {
                                        throw Failure(detail: "Drag \(trial) from \(first) to \(second)")
                                    }
                                    drags += 1

                                    for distance: CGFloat in [-2, -1, -0.5, 0, 0.5, 1, 2] {
                                        for offset: CGFloat in [-d, 0, d] {
                                            let aim = probe.moved(probe.end, along: distance*d, cross: offset)
                                            for reversed in [false, true] {
                                                let start = reversed
                                                    ? EdgeFinder.resolve(aim, raster: raster, zoom: zoom) : a
                                                let end = EdgeFinder.resolve(reversed ? first : aim, raster: raster,
                                                                            zoom: zoom, anchor: start.point)
                                                let hit = probe.matchesSpan(Segment(start: start.point, end: end.point))
                                                if distance <= 0 { approach.add(hit) }
                                                else { past[distance, default: Trials()].add(hit) }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        let point = CGPoint(x: x+164*d, y: y+112*d)
                        let hit = EdgeFinder.resolve(point, raster: raster, zoom: zoom)
                        guard hit.midpoint?.axis == .vertical, hit.point.y == point.y else {
                            throw Failure(detail: "Midpoint \(trial) at \(point)")
                        }
                        centers += 1
                    }
                }
            }
        }
        print("Composited window checks passed for \(drags) drags, \(gaps) gaps and \(centers) midpoints")
        print("Approach from the gap, either direction: \(approach.exact)/\(approach.total) exact spans")
        for distance in past.keys.sorted() {
            let result = past[distance]!
            print("Aim \(distance) pt past the boundary: \(result.exact)/\(result.total) chose the near edge")
        }
        guard approach.total == 41_472, approach.exact == approach.total else {
            throw Failure(detail: "Unexpected drift at the near edge")
        }
    }
}
