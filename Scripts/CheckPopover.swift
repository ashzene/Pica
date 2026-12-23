// Compare direct drag, G and midpoint snaps with an independent scan of a Toss raster.
// No design values are passed to edge or gap detection.
import Foundation

@main enum CheckPopover {
    enum Problem: Error { case missing, notTwoRules, noClearColumn, noFont, noButton }

    static func span(in range: Range<Int>, matches: (Int) -> Bool) -> [Range<Int>] {
        var found: [Range<Int>] = []
        var from: Int?
        for i in range {
            if matches(i) {
                if from == nil { from = i }
            } else if let a = from {
                found.append(a..<i)
                from = nil
            }
        }
        if let a = from { found.append(a..<range.upperBound) }
        return found
    }

    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("menu-") && $0.pathExtension == "png" }
            .sorted { $0.path < $1.path }
        guard !files.isEmpty else { throw Problem.missing }
        print("Fixture,Pixels per point,Width pt,Height pt,Top pt,Bottom pt,Upper left pt,Upper right pt,Lower left pt,Lower right pt,Upper rule pt,Lower rule pt,Midpoint y pt,Test x px,Edge probes passed of 24,Gap probes passed of 24,Midpoint probes passed of 8,Failed probes")
        for url in files {
            let name = url.lastPathComponent
            let source = try ImportedImage.decode(Data(contentsOf: url), name: name)
            let s = Int(source.scale), r = source.raster, w = r.width, h = r.height
            let dark = name.contains("-dark-")
            let reference = try r.withPixels { p -> (Int, Int, [Range<Int>], [Range<Int>], Int) in
                func red(_ x: Int, _ y: Int) -> Int { Int(p.bytes[4 * (y * p.width + x)]) }
                func differs(_ x: Int, _ y: Int) -> Bool { abs(red(x, y) - red(8 * s, y)) >= 12 }
                guard let top = (12*s..<46*s).first(where: { y in
                    (14*s..<80*s).contains { x in dark ? red(x, y) > 127 : red(x, y) < 128 }
                }) else { throw Problem.noFont }
                guard let bottom = (h-55*s..<h-3*s).last(where: { y in
                    abs(red(50*s, y) - red(50*s, h-5*s)) >= 12
                }) else { throw Problem.noButton }
                let rules = span(in: 40*s..<(h-55*s)) { y in
                    stride(from: 35*s, through: w-35*s, by: 9*s).allSatisfy { differs($0, y) }
                }
                guard rules.count == 2 else { throw Problem.notTwoRules }
                let limits = rules.map { row in
                    span(in: 0..<w) { x in differs(x, row.lowerBound) }.max { $0.count < $1.count }!
                }
                // Probe the middle of the largest uninterrupted blank space between the dividers.
                let columns = span(in: limits[0]) { x in
                    (rules[0].upperBound..<rules[1].lowerBound).allSatisfy { !differs(x, $0) }
                }
                guard let open = columns.max(by: { $0.count < $1.count }) else { throw Problem.noClearColumn }
                return (top, bottom + 1, rules, limits, (open.lowerBound + open.upperBound) / 2)
            }
            let (top, bottom, rules, limits, x) = reference
            let middle = CGFloat(rules[0].lowerBound + rules[0].upperBound + rules[1].lowerBound + rules[1].upperBound) / 4
            var edges = 0, gaps = 0, midpoints = 0
            var failures: [String] = []
            for scale: CGFloat in [0.25, 0.5, 1, 2] {
                let d = min(3, Int(floor(5 / scale)))
                let probes: [(String, Bool, Int, Int, Int)] = [
                    ("T", true, Int(CGFloat(26.5) * source.scale), top, 0), ("B", true, 50*s, bottom, h),
                    ("L1", false, rules[0].lowerBound, limits[0].lowerBound, 0),
                    ("R1", false, rules[0].lowerBound, limits[0].upperBound, w),
                    ("L2", false, rules[1].lowerBound, limits[1].lowerBound, 0),
                    ("R2", false, rules[1].lowerBound, limits[1].upperBound, w)
                ]
                for (label, vertical, cross, edge, border) in probes {
                    func point(_ position: Int) -> CGPoint {
                        vertical ? CGPoint(x: cross, y: position) : CGPoint(x: position, y: cross)
                    }
                    let anchor = EdgeFinder.resolve(point(border), raster: r, zoom: scale).point
                    let hit = EdgeFinder.resolve(point(edge + (border == 0 ? -d : d)), raster: r, zoom: scale,
                                                 anchor: anchor, lockAxis: true)
                    let match = vertical ? hit.horizontalEdge && hit.point.y == CGFloat(edge) && anchor.y == CGFloat(border)
                        : hit.verticalEdge && hit.point.x == CGFloat(edge) && anchor.x == CGFloat(border)
                    if match { edges += 1 } else { failures.append("edge-\(label)@\(scale)") }
                    let gap = GapFinder.resolve(point((edge + border) / 2), raster: r, zoom: scale)
                    if let gap, gap.horizontal == !vertical, gap.line.length == CGFloat(abs(border - edge)),
                       GapFinder.resolve(gap.line.midpoint, raster: r, zoom: scale)?.line == gap.line { gaps += 1 }
                    else { failures.append("gap-\(label)@\(scale)") }
                }
                for offset: CGFloat in [-1, 1] {
                    let hit = EdgeFinder.resolve(CGPoint(x: CGFloat(x), y: middle + offset), raster: r, zoom: scale)
                    if hit.midpoint?.axis == .vertical, hit.point.y == middle { midpoints += 1 }
                    else { failures.append("mid@\(scale)/\(offset)") }
                }
            }
            let columns = [w, h, top, h-bottom, limits[0].lowerBound, w-limits[0].upperBound, limits[1].lowerBound,
                           w-limits[1].upperBound, rules[0].count, rules[1].count]
                .map { String(Double($0) / Double(s)) }.joined(separator: ",")
            print("\(name),\(s),\(columns),\(middle/source.scale),\(x),\(edges),\(gaps),\(midpoints),\(failures.joined(separator: " "))")
        }
    }
}
