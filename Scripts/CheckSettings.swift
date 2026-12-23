// Read the actual 2x settings view render and recover the dimensions from its pixels.
// Runs separately from the app and uses neither its capture APIs nor live user windows.
import Foundation

@main enum CheckSettings {
    enum Problem: Error { case missing, unexpectedSize, missingDividers, incompleteControl, missingReference }

    static func runs(_ range: Range<Int>, where matches: (Int) -> Bool) -> [Range<Int>] {
        var areas: [Range<Int>] = []
        for i in range where matches(i) {
            let start = areas.last?.upperBound == i ? areas.removeLast().lowerBound : i
            areas.append(start..<(i + 1))
        }
        return areas
    }

    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("settings-") && $0.pathExtension == "png" }
            .sorted { $0.path < $1.path }
        guard files.count == 8 else { throw Problem.missing }
        let keys = ["Width", "Height", "Title top", "Title left", "Title vertical midpoint", "Title to status",
                    "Last shortcut rule to setup ink", "Left", "Right", "Divider thickness", "Primary height",
                    "Keycap width", "Keycap height", "Footer height", "Footer gap 1", "Footer gap 2",
                    "Last divider to footer", "Underline to bottom", "Gap midpoint to bottom",
                    "Login switch width", "Login switch height", "Alerts switch width", "Alerts switch height",
                    "Appearance menu height", "Language menu height"]
        print("Fixture," + keys.map { $0 + " pt" }.joined(separator: ",") + ",Row center distances pt,Middle probes passed of 72,Clearance probes passed of 36")
        for url in files {
            let name = url.lastPathComponent
            let source = try ImportedImage.decode(Data(contentsOf: url), name: name)
            let r = source.raster, w = r.width, h = r.height
            guard w == 1280, h > 1600, source.scale == 2 else { throw Problem.unexpectedSize }
            let (items, rules) = try r.withPixels { p -> ([CGFloat], [Range<Int>]) in
                func red(_ x: Int, _ y: Int) -> Int { Int(p.bytes[(y * w + x) * 4]) }
                let background = red(3, 6)
                func painted(_ x: Int, _ y: Int, _ threshold: Int = 12) -> Bool {
                    abs(red(x, y) - background) >= threshold
                }
                func bounds(_ xs: Range<Int>, _ ys: Range<Int>, threshold: Int = 12) throws -> (Range<Int>, Range<Int>) {
                    let columns = xs.filter { x in ys.contains { y in painted(x, y, threshold) } }
                    let rows = ys.filter { y in xs.contains { x in painted(x, y, threshold) } }
                    guard let l = columns.first, let t = rows.first, let b = rows.last, let u = columns.last else {
                        throw Problem.incompleteControl
                    }
                    return (l..<(u + 1), t..<(b + 1))
                }
                func pt(_ pixels: Int) -> CGFloat { CGFloat(pixels) / source.scale }
                let title = try bounds(50..<265, 70..<183, threshold: 122)
                let subtitle = try bounds(94..<461, 187..<275, threshold: 75)
                let rules = runs(260..<(h-240)) { y in
                    stride(from: 95, to: w-95, by: 22).allSatisfy { painted($0, y) }
                }
                guard rules.count == 11 else { throw Problem.missingDividers }
                let limits = try rules.map { try bounds(0..<w, $0).0 }
                guard Set(limits).count == 1 && Set(rules.map(\.count)).count == 1 else { throw Problem.missingDividers }
                let setup = try bounds(65..<290, rules[2].upperBound..<rules[3].lowerBound, threshold: 122)
                let primary = try bounds(902..<w, 100..<275)
                let keycap = try bounds(1142..<w, rules[0].upperBound..<rules[1].lowerBound)
                let footer = try bounds(24..<710, (h-240)..<(h-140))
                let pills = runs(24..<710) { x in footer.1.contains { y in painted(x, y) } }
                guard pills.count == 3 else { throw Problem.incompleteControl }
                let uninstall = try bounds(30..<405, (h-135)..<h)
                let controls = try (6...9).map { i in try bounds(902..<w, rules[i].upperBound..<rules[i+1].lowerBound) }
                var items = [pt(w), pt(h), pt(title.1.lowerBound), pt(title.0.lowerBound),
                             pt(title.1.lowerBound + title.1.upperBound) / 2,
                             pt(subtitle.1.lowerBound - title.1.upperBound), pt(setup.1.lowerBound - rules[2].upperBound),
                             pt(limits[0].lowerBound), pt(w - limits[0].upperBound), pt(rules[0].count), pt(primary.1.count),
                             pt(keycap.0.count), pt(keycap.1.count), pt(footer.1.count),
                             pt(pills[1].lowerBound - pills[0].upperBound), pt(pills[2].lowerBound - pills[1].upperBound),
                             pt(footer.1.lowerBound - rules[10].upperBound), pt(h - uninstall.1.upperBound),
                             pt(h*2 - footer.1.upperBound - uninstall.1.lowerBound)/2]
                items += [pt(controls[0].0.count), pt(controls[0].1.count), pt(controls[1].0.count), pt(controls[1].1.count),
                          pt(controls[2].1.count), pt(controls[3].1.count)]
                return (items, rules)
            }
            var matches = 0, spaces = 0
            var lengths: [String] = []
            for i in [0,1,3,4,5,6,7,8,9] {
                let a = rules[i], b = rules[i+1]
                let centerA = CGFloat(a.lowerBound + a.upperBound) / 2
                let centerB = CGFloat(b.lowerBound + b.upperBound) / 2
                let mid = (centerA + centerB) / 2
                lengths.append(String(Double((centerB - centerA) / 2)))
                for zoom: CGFloat in [0.25, 0.5, 1, 2] {
                    for offset: CGFloat in [-1,1] {
                        let hit = EdgeFinder.resolve(CGPoint(x: 820, y: mid + offset), raster: r, zoom: zoom)
                        if hit.midpoint?.first == centerA && hit.midpoint?.last == centerB && hit.point.y == mid { matches += 1 }
                    }
                    let space = GapFinder.resolve(CGPoint(x: 820, y: mid), raster: r, zoom: zoom)
                    if let space, space.line.start.y == CGFloat(a.upperBound), space.line.end.y == CGFloat(b.lowerBound),
                       GapFinder.resolve(space.line.midpoint, raster: r, zoom: zoom)?.line == space.line { spaces += 1 }
                }
            }
            guard keys.count == items.count else { throw Problem.missingReference }
            let values = items.map { String(Double($0)) }.joined(separator: ",")
            print("\(name),\(values),\(lengths.joined(separator: " ")),\(matches),\(spaces)")
        }
    }
}
