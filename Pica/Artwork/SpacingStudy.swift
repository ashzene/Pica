import AppKit

/// An original, reproducible test scene. The right divider is deliberately offset
/// by one image pixel. This is a teaching example, not a screenshot of either app.
@MainActor
enum SpacingStudy {
    static let panelX: [CGFloat] = [36, 326]
    static let panelY: CGFloat = 96
    static let dividerY: CGFloat = 204
    static let upperDividerY = dividerY - 53
    static let size = CGSize(width: 620, height: 380)
    static let density: CGFloat = 2

    static func make() -> Board {
        // The fixed-size fixture uses less than 4 MB.
        let raster = try! Raster(width: Int(size.width * density), height: Int(size.height * density)) { context in
            context.translateBy(x: 0, y: size.height * density)
            context.scaleBy(x: density, y: -density)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            defer { NSGraphicsContext.restoreGraphicsState() }
            drawBackdrop(context)
            drawPanel(0, context: context)
            drawPanel(1, context: context)
        }
        let picture = Picture(name: "Spacing study", raster: raster, kind: .practice,
                              calibration: Calibration(pixelsPerPoint: density), scaleHint: "Built-in sample")
        let board = Board(picture)
        board.add(measure(0, on: raster), name: "Toss inset")
        return board
    }

    /// Use the same detector as a freehand drag, starting a few pixels beside the edges.
    static func measure(_ index: Int, on raster: Raster) -> Segment {
        let column = panelX[index] * density
        let row = dividerY * density
        let start = EdgeFinder.resolve(CGPoint(x: column - 2, y: row), raster: raster, zoom: 1).point
        let end = EdgeFinder.resolve(CGPoint(x: column + 38, y: row), raster: raster,
                                     zoom: 1, anchor: start, lockAxis: true).point
        return Segment(start: start, end: end)
    }

    static func matches(_ reading: Reading, inset index: Int) -> Bool {
        // Compare against the geometry used to draw the fixture, independently of the detector.
        let x = panelX[index] * density
        let y = dividerY * density
        let target = Segment(start: CGPoint(x: x, y: y),
                             end: CGPoint(x: x + LayoutGuide.horizontalInset.rawValue * density + CGFloat(index), y: y))
        let line = reading.line
        return min(abs(line.start.x - target.start.x) + abs(line.end.x - target.end.x),
                   abs(line.end.x - target.start.x) + abs(line.start.x - target.end.x)) < 0.25
            && abs(line.midpoint.y - target.midpoint.y) <= 4 && abs(line.dy) < 0.25
    }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    private static func drawBackdrop(_ ctx: CGContext) {
        func gradient(_ stops: [Int], from start: CGPoint, to end: CGPoint) {
            let colors = stops.map { color($0).cgColor } as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: colors, locations: nil)!
            ctx.drawLinearGradient(gradient, start: start, end: end,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        gradient([0xE5EFFA, 0xBDD4F1, 0xA4BCE9], from: .zero, to: CGPoint(x: 450, y: 370))

        func fold(_ y: CGFloat, _ a: CGPoint, _ b: CGPoint, _ z: CGPoint,
                  _ stops: [Int], _ start: CGPoint, _ end: CGPoint) {
            ctx.saveGState()
            ctx.move(to: CGPoint(x: 0, y: y))
            ctx.addCurve(to: z, control1: a, control2: b)
            ctx.addLine(to: CGPoint(x: size.width, y: size.height))
            ctx.addLine(to: CGPoint(x: 0, y: size.height))
            ctx.closePath()
            ctx.clip()
            gradient(stops, from: start, to: end)
            ctx.restoreGState()
        }
        fold(240, CGPoint(x: 338, y: 262), CGPoint(x: 335, y: -4), CGPoint(x: 620, y: -57),
             [0xCCE5F7, 0x8BB9EF, 0x6A90DC], CGPoint(x: 372, y: 80), CGPoint(x: 480, y: 292))
        fold(293, CGPoint(x: 364, y: 304), CGPoint(x: 352, y: 138), CGPoint(x: 620, y: 39),
             [0xF1F8FB, 0xB6D8F4, 0x89A8DE], CGPoint(x: 323, y: 187), CGPoint(x: 402, y: 364))
        fold(358, CGPoint(x: 314, y: 366), CGPoint(x: 473, y: 265), CGPoint(x: 620, y: 159),
             [0xDBECFA, 0x91BAF5, 0x6D88D4], CGPoint(x: 402, y: 293), CGPoint(x: 483, y: 412))
    }

    /// Font metrics describe a line box. Two titles on the same baseline can have
    /// different visible heights. Place the first half-opaque row at the design inset.
    private static func drawTitle(_ title: String, font: NSFont, leading: CGFloat, in ctx: CGContext) {
        let label = NSAttributedString(string: title, attributes: [.font: font, .foregroundColor: color(0x141413)])
        let w = Int(ceil(label.size().width * density)) + 4
        let h = Int(ceil(label.size().height * density)) + 4
        let ink = try! Raster(width: w, height: h) { bitmap in
            bitmap.translateBy(x: 0, y: CGFloat(h))
            bitmap.scaleBy(x: density, y: -density)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
            label.draw(at: CGPoint(x: 1, y: 1))
            NSGraphicsContext.restoreGraphicsState()
        }
        let firstRow: Int = ink.withPixels { p in
            (0..<h).first { y in (0..<w).contains { x in p.bytes[(y * w + x) * 4 + 3] >= 128 } } ?? 0
        }
        let y = panelY + LayoutGuide.verticalInset.rawValue - CGFloat(firstRow) / density
        ctx.saveGState()
        ctx.translateBy(x: leading - 1, y: y + CGFloat(h) / density)
        ctx.scaleBy(x: 1 / density, y: -1 / density)
        ctx.interpolationQuality = .none
        ctx.draw(ink.image, in: CGRect(x: 0, y: 0, width: w, height: h))
        ctx.restoreGState()
    }

    private static func drawPanel(_ index: Int, context ctx: CGContext) {
        let x = panelX[index]
        let margin = LayoutGuide.horizontalInset.rawValue
        let inset = margin + CGFloat(index) / density
        let rect = CGRect(x: x, y: panelY, width: 258, height: 187)
        let path = NSBezierPath(roundedRect: rect, xRadius: 15, yRadius: 15)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 32, color: NSColor(srgbRed: 0.05, green: 0.16, blue: 0.34, alpha: 0.25).cgColor)
        color(0xFAF9F6).setFill()
        path.fill()
        ctx.restoreGState()

        let serif = NSFont.systemFont(ofSize: 22, weight: .semibold)
        let titleFont = NSFont(descriptor: serif.fontDescriptor.withDesign(.serif) ?? serif.fontDescriptor, size: 22) ?? serif
        let title = index == 0 ? "Toss" : "Pin"
        let ink = 0x141413
        let sub = 0x646462
        func text(_ string: String, _ point: CGPoint, _ font: NSFont, _ hex: Int) {
            (string as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color(hex)])
        }
        drawTitle(title, font: titleFont, leading: x + margin, in: ctx)
        color(0x2E9E5B).setFill()
        NSBezierPath(ovalIn: CGRect(x: x + margin, y: panelY + 63, width: 7, height: 7)).fill()
        text(index == 0 ? "Connected" : "Ready", CGPoint(x: x + 35, y: panelY + 58),
             .systemFont(ofSize: 13.5, weight: .medium), ink)
        text(index == 0 ? "Send a screenshot to your Mac." : "Keep a window in front.",
             CGPoint(x: x + margin, y: panelY + 79), .systemFont(ofSize: 12.5), sub)

        color(0xDCDAD2).setFill()
        CGRect(x: x + margin, y: upperDividerY, width: rect.width - 2 * margin, height: 1).fill()
        CGRect(x: x + inset, y: dividerY, width: rect.width - inset - margin, height: 1).fill()
        let pill = CGRect(x: x + margin, y: rect.maxY - LayoutGuide.verticalInset.rawValue - 27, width: 80, height: 27)
        color(0xD8D3C8).setStroke()
        let outline = NSBezierPath(roundedRect: pill.insetBy(dx: 0.5, dy: 0.5), xRadius: 13, yRadius: 13)
        outline.lineWidth = 1
        outline.stroke()
        let font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        let label = "Settings"
        let width = (label as NSString).size(withAttributes: [.font: font]).width
        text(label, CGPoint(x: pill.midX - width / 2, y: pill.minY + 5), font, ink)
        text("Quit", CGPoint(x: rect.maxX - 45, y: pill.minY + 5), .systemFont(ofSize: 12.5), sub)
    }
}
