import Foundation

/// Build a local, editable QA example from four offscreen fixtures. It stays
/// outside the application and its review archive. No screen capture is used.
@main @MainActor enum MakeTossReview {
    enum Failure: Error {
        case arguments, source, raster, noGap, mismatch(String), document
    }

    static func main() throws {
        guard CommandLine.arguments.count == 3 else { throw Failure.arguments }
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        guard try String(contentsOf: directory.appendingPathComponent("source.txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines) == "737ee0807da563d54aa1be822980b0db8ab1a3e8"
        else { throw Failure.source }

        func picture(_ theme: String, _ factor: Int) throws -> Picture {
            let filename = "menu-zh-Hans-\(theme)-1-idle@\(factor)x.png"
            let url = directory.appendingPathComponent("extended").appendingPathComponent(filename)
            let source = try ImportedImage.decode(Data(contentsOf: url), name: filename)
            guard source.raster.width == 340 * factor, source.raster.height == 201 * factor,
                  source.scale == CGFloat(factor) else { throw Failure.raster }
            let name = "Toss 230 · \(theme.capitalized) \(factor)×"
            return Picture(name: name, raster: source.raster, kind: .file,
                           calibration: Calibration(pixelsPerPoint: source.scale), scaleHint: "Fixture", verified: true)
        }

        let first = try picture("light", 2)
        let board = Board(first)
        let copies = try [first, picture("dark", 2), picture("light", 1), picture("dark", 1)]
        for image in copies {
            if image.id != first.id { board.append(image) }
            let d = image.calibration.pixelsPerPoint
            // Points inside the four blank areas, never the authored endpoints.
            let probes: [(String, CGFloat, CGFloat, Bool)] = [
                ("Title", 26.5, 14, false), ("Button", 50, 188, false),
                ("Left", 10, 90, true), ("Right", 330, 90, true)
            ]
            for (name, x, y, horizontal) in probes {
                let probe = CGPoint(x: floor(x*d), y: floor(y*d))
                guard let gap = GapFinder.resolve(probe, raster: image.raster, zoom: 1 / d),
                      gap.horizontal == horizontal else { throw Failure.noGap }
                guard gap.line.length == d * (horizontal ? 20 : 26) else {
                    throw Failure.mismatch(image.name + " " + name + " " + String(describing: gap))
                }
                board.add(gap.line, name: name)
            }
        }
        board.setTarget(TargetLength(20, unit: .point, vertical: 26)!)
        board.select(1)
        let document = try MeasurementSet(board, unit: .point, including: Set(copies.map(\.id)))
        let data = try document.encode()
        let restored = try MeasurementSet(data: data)
        let review = Board(restored, title: "Toss 230")
        guard review.journal.readings.count == 16, review.visible.count == 4, review.pictures.count == 4,
              review.selected?.id == 1, review.current.name == first.name else { throw Failure.document }
        for line in review.journal.readings {
            guard review.comparison(line, in: .point)?.difference == 0,
                  review.comparison(line, in: .pixel)?.difference == 0,
                  let source = review.picture(line.source),
                  GapFinder.resolve(line.line.midpoint, raster: source.raster,
                                    zoom: 1 / source.calibration.pixelsPerPoint)?.line == line.line
            else { throw Failure.mismatch(String(describing: line)) }
        }
        try data.write(to: output, options: .withoutOverwriting)
        print("Validated 16 measured gaps across four images at 1× and 2× in \(data.count) bytes")
    }
}
