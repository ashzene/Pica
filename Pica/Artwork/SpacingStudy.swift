import AppKit

/// A small, local test image. Pica has no access to Photos. Every cover is drawn in Core Graphics.
@MainActor
enum SpacingStudy {
    static let size = CGSize(width: 620, height: 380)
    static let density: CGFloat = 2
    static let panel = CGRect(x: 148, y: 52, width: 324, height: 276)
    static let inset: CGFloat = 16
    static let rules: [CGFloat] = [170, 240]
    static let names = ["Upper inset", "Lower inset"]

    static func raster(text: AppText) -> Raster {
        try! Raster(width: Int(size.width * density), height: Int(size.height * density)) { context in
            context.translateBy(x: 0, y: size.height * density)
            context.scaleBy(x: density, y: -density)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            defer { NSGraphicsContext.restoreGraphicsState() }
            StudyArt.background(in: context, size: size)
            drawList(in: context, strings: text)
        }
    }

    static func make(text: AppText = .english) -> Board {
        let raster = raster(text: text)
        let picture = Picture(name: "Spacing study", raster: raster, kind: .practice,
                              calibration: Calibration(pixelsPerPoint: density), scaleHint: "Built-in sample")
        let board = Board(picture)
        board.add(measure(0, on: raster), name: names[0], studyLabel: true)
        return board
    }

    /// Start beside the marks, then use the same edge detector as a freehand drag.
    static func measure(_ index: Int, on raster: Raster) -> Segment {
        let x = panel.minX * density
        let y = rules[index] * density
        let start = EdgeFinder.resolve(CGPoint(x: x - 2, y: y), raster: raster, zoom: 1).point
        let probe = CGPoint(x: x + inset * density - 2, y: y)
        let end = EdgeFinder.resolve(probe, raster: raster, zoom: 1, anchor: start, lockAxis: true).point
        return Segment(start: start, end: end)
    }

    static func matches(_ reading: Reading, inset index: Int) -> Bool {
        let x = panel.minX * density
        let width = inset * density + CGFloat(index)
        let line = reading.line
        return min(line.start.x, line.end.x) == x && max(line.start.x, line.end.x) == x + width
            && abs(line.midpoint.y - (rules[index] * density + 1)) <= 3 && line.dy == 0
    }

    private static func drawList(in context: CGContext, strings: AppText) {
        let card = NSBezierPath(roundedRect: panel, xRadius: 16, yRadius: 16)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -7), blur: 22,
                          color: NSColor.black.withAlphaComponent(0.17).cgColor)
        NSColor(white: 0.993, alpha: 1).setFill()
        card.fill()
        context.restoreGState()
        let x = panel.minX + inset
        func text(_ string: String, at point: CGPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
            (string as NSString).draw(at: point, withAttributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color
            ])
        }
        let ink = NSColor(srgbRed: 0.10, green: 0.105, blue: 0.12, alpha: 1)
        let secondary = NSColor(srgbRed: 0.40, green: 0.405, blue: 0.43, alpha: 1)
        text(strings("Albums"), at: CGPoint(x: x, y: panel.minY + 14), size: 22, weight: .bold, color: ink)
        let albums = [("Pacific Coast", 24), ("High Sierra", 18), ("Mojave", 32)]
        for (i, album) in albums.enumerated() {
            let y = rules[0] - 35 + CGFloat(i) * (rules[1] - rules[0])
            StudyArt.cover(i, in: context, frame: CGRect(x: x, y: y - 24, width: 48, height: 48))
            text(strings(album.0), at: CGPoint(x: x + 61, y: y - 18), size: 15, weight: .semibold, color: ink)
            text(strings("%@ photos", String(album.1)), at: CGPoint(x: x + 61, y: y + 3), size: 12, weight: .regular, color: secondary)
        }
        for (i, y) in rules.enumerated() {
            let start = x + CGFloat(i) / density
            NSColor(srgbRed: 0.82, green: 0.82, blue: 0.84, alpha: 1).setFill()
            CGRect(x: start, y: y, width: panel.maxX - inset - start, height: 1).fill()
        }
    }
}
