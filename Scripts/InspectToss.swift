// Private local regression check. Not a resource or a dependency of the Pica target.
// Compile with Pica/Core/*.swift and pass the Toss offscreen fixture folder.
import Foundation

@main
enum InspectToss {
    enum FixtureError: Error { case wrongImageCount, unknownLayout, missingBoundary, mismatch }

    static func main() throws {
        guard CommandLine.arguments.count == 2 else { throw FixtureError.unknownLayout }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("menu-") && $0.pathExtension == "png" }
            .sorted { $0.path < $1.path }
        guard files.count == 12 else { throw FixtureError.wrongImageCount }
        var total = 0
        var matched = 0
        print("Fixture,Width px,Height px,Pixels per point,View pt per source px,Side,Probe x,Probe y,Expected boundary px,Detected boundary px,Inset pt,Design pt,Measured minus design pt,Matches independent scan,Gap px,Gap matches independent scan")
        for url in files {
            let name = url.lastPathComponent
            let input = try ImportedImage.decode(Data(contentsOf: url), name: name)
            let r = input.raster
            let w = r.width, h = r.height
            guard w == 840 || w == 680, (300...460).contains(h), input.scale == 2 else {
                throw FixtureError.unknownLayout
            }

            // An independent threshold scan finds title ink at x=53 and the pill at x=100.
            // Detect the separator by looking for a long, level run with a different background.
            let edges = r.withPixels { plane -> (Int, Int, Int, Int, Int)? in
                func red(_ x: Int, _ y: Int) -> Int { Int(plane.bytes[(y * w + x) * 4]) }
                func outside(_ x: Int, _ y: Int) -> Bool { abs(red(x, y) - red(8, y)) >= 12 }
                guard let top = (4..<95).first(where: {
                    name.contains("-dark-") ? red(53, $0) > 127 : red(53, $0) < 128
                }), let bottom = stride(from: h-1, through: h-95, by: -1).first(where: {
                    abs(red(100, $0) - red(100, h-3)) >= 12
                }), let row = (90..<(h-95)).first(where: { y in
                    stride(from: 65, through: w-65, by: 9).allSatisfy { outside($0, y) }
                }), let left = (10..<80).first(where: { outside($0, row) }),
                let right = stride(from: w-10, through: w-80, by: -1).first(where: { outside($0, row) })
                else { return nil }
                return (top, bottom + 1, row, left, right + 1)
            }
            guard let (top, bottom, row, left, right) = edges else { throw FixtureError.missingBoundary }
            for zoom: CGFloat in [0.25, 0.5, 1, 2] {
                let d = min(3, Int(floor(5 / zoom)))
                let probes = [("Top", 53, top-d, top, 0), ("Bottom", 100, bottom+d, bottom, h),
                              ("Left", left-d, row, left, 0), ("Right", right+d, row+1, right, w)]
                for (side, x, y, expected, origin) in probes {
                    let hit = EdgeFinder.resolve(CGPoint(x: x, y: y), raster: r, zoom: zoom)
                    let horizontal = side == "Top" || side == "Bottom"
                    let value = horizontal ? hit.point.y : hit.point.x
                    let snapped = horizontal ? hit.horizontalEdge : hit.verticalEdge
                    let match = snapped && value == CGFloat(expected)
                    let inset = abs(CGFloat(origin) - value) / input.scale
                    let target = horizontal ? LayoutGuide.verticalInset.rawValue : LayoutGuide.horizontalInset.rawValue
                    let difference = Readout.delta(inset, target)
                    let midpoint = CGFloat(origin + expected) / 2
                    let center = horizontal ? CGPoint(x: CGFloat(x), y: midpoint) : CGPoint(x: midpoint, y: CGFloat(y))
                    let gap = GapFinder.resolve(center, raster: r, zoom: zoom)
                    let correctGap = gap?.horizontal == !horizontal && gap?.line.length == CGFloat(abs(origin - expected))
                    if match && correctGap { matched += 1 }
                    total += 1
                    print("\(name),\(w),\(h),\(input.scale),\(zoom),\(side),\(x),\(y),\(expected),\(value),\(inset),\(target),\(difference),\(match),\(gap?.line.length ?? -1),\(correctGap)")
                }
            }
        }
        guard total == 192, matched == total else { throw FixtureError.mismatch }
    }
}
