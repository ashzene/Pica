import CoreGraphics

/// Original illustrations with a fixed sRGB appearance. A switch to Dark Mode changes
/// Pica's controls, but leaves the image being measured and all its sampled colors intact.
enum StudyArt {
    private static func rgb(_ value: Int, alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((value >> 16) & 255) / 255, green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: alpha)
    }

    private static func gradient(_ colors: [CGColor]) -> CGGradient {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
    }

    static func background(in ctx: CGContext, size: CGSize) {
        ctx.drawLinearGradient(gradient([rgb(0x9DBAED), rgb(0x679BE2), rgb(0x7ABDE9)]), start: .zero,
                               end: CGPoint(x: size.width, y: size.height), options: [.drawsAfterEndLocation])
        func light(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ hex: Int) {
            let point = CGPoint(x: x, y: y)
            ctx.drawRadialGradient(gradient([rgb(hex), rgb(hex, alpha: 0)]), startCenter: point, startRadius: 0,
                                   endCenter: point, endRadius: radius, options: [])
        }
        light(70, 24, 376, 0xDAF3FF)
        light(600, -18, 365, 0xAAA7FF)
        light(560, 367, 247, 0x5F86E8)
        light(43, 337, 287, 0x6999F3)
        func ridge(_ start: CGFloat, _ controls: [CGPoint], _ color: Int, _ tint: Int) {
            ctx.saveGState()
            ctx.move(to: CGPoint(x: 0, y: start))
            ctx.addCurve(to: controls[2], control1: controls[0], control2: controls[1])
            ctx.addLine(to: CGPoint(x: size.width, y: size.height))
            ctx.addLine(to: CGPoint(x: 0, y: size.height))
            ctx.closePath()
            ctx.clip()
            ctx.drawLinearGradient(gradient([rgb(color, alpha: 0.78), rgb(tint, alpha: 0.12)]),
                                   start: CGPoint(x: 255,y: 155), end: CGPoint(x: 300,y: 362),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            ctx.restoreGState()
        }
        ridge(260, [CGPoint(x: 285, y: 377), CGPoint(x: 332, y: 51), CGPoint(x: 620, y: 53)], 0xA4E9FF, 0x3070C7)
        ridge(330, [CGPoint(x: 251, y: 396), CGPoint(x: 379, y: 148), CGPoint(x: 620, y: 114)], 0x5A9AFB, 0x2345BD)
    }

    static func cover(_ index: Int, in ctx: CGContext, frame: CGRect) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: frame.minX, y: frame.minY)
        ctx.scaleBy(x: frame.width / 96, y: frame.height / 96)
        ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: 96, height: 96),
                           cornerWidth: 14, cornerHeight: 14, transform: nil))
        ctx.clip()
        func wash(_ colors: [Int], from a: CGFloat, to b: CGFloat) {
            ctx.drawLinearGradient(gradient(colors.map { rgb($0) }), start: CGPoint(x: 0, y: a),
                                   end: CGPoint(x: 0, y: b), options: [.drawsAfterEndLocation])
        }
        func disc(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: Int) {
            ctx.setFillColor(rgb(color))
            ctx.fillEllipse(in: CGRect(x: x-radius, y: y-radius, width: radius*2, height: radius*2))
        }
        func shape(_ color: Int, _ vertices: [(CGFloat, CGFloat)]) {
            ctx.addLines(between: vertices.map { CGPoint(x: $0.0, y: $0.1) })
            ctx.closePath()
            ctx.setFillColor(rgb(color))
            ctx.fillPath()
        }
        switch index {
        case 0:
            wash([0x42B5E8, 0xF6E6B3], from: 0, to: 43)
            disc(64, 27, 8, 0xFFFCDA)
            wash([0x227D9C, 0x43CCD3, 0x18628E], from: 42, to: 96)
            shape(0x386177, [(0,21),(14,26),(16,32),(25,33),(45,52),(0,56)])
            shape(0x123442, [(0,35),(17,39),(21,51),(31,53),(35,58),(0,62)])
            shape(0xF1FFF9, [(0,62),(57,66),(75,60),(56,69),(0,65)])
            shape(0xF1D8A7, [(0,63),(49,69),(66,78),(79,94),(92,98),(0,97)])
            shape(0x205B4E, [(0,56),(12,60),(14,66),(31,69),(50,79),(53,90),(70,97),(0,97)])
            shape(0x0E3539, [(0,67),(29,82),(37,93),(58,97),(0,97)])
        case 1:
            wash([0x193474, 0x84C3E9, 0xFFD7A5], from: 0, to: 57)
            shape(0x517AA4, [(0,65),(18,45),(28,48),(52,13),(60,27),(65,29),(76,48),(96,27),(96,96),(0,96)])
            shape(0xFCFBF1, [(23,55),(52,13),(61,28),(65,29),(78,53),(59,34),(57,37),(51,27),(41,46),(44,31)])
            shape(0xA9D4EB, [(52,14),(48,28),(52,26),(55,39),(44,55),(53,29),(42,44),(44,33),(34,44)])
            shape(0x254273, [(0,39),(25,66),(34,62),(56,50),(80,58),(96,35),(96,96),(0,96)])
            shape(0x193B4A, [(0,56),(41,80),(89,59),(96,58),(96,96),(0,96)])
            wash([0x629AA7, 0x133249], from: 80, to: 96)
            for x in stride(from: 0, through: 100, by: 4) {
                let a = CGFloat(x), y = 54 + min(a, 100-a) / 2 + CGFloat((x * 7) % 11)
                shape(0x102935, [(a-4,86),(a,y),(a+4,86)])
            }
        default:
            wash([0x7953AC, 0xF58A85, 0xFFD181], from: 0, to: 58)
            disc(36, 41, 15, 0xFFF5BA)
            shape(0xB95354, [(0,51),(30,55),(41,48),(49,49),(54,30),(70,29),(76,52),(96,44),(96,96),(0,96)])
            shape(0xF99055, [(49,49),(54,30),(65,29),(57,33),(57,46)])
            shape(0x7D364E, [(0,43),(15,45),(26,60),(51,67),(82,56),(85,40),(96,41),(96,96),(0,96)])
            shape(0xDD6944, [(0,66),(27,75),(80,65),(96,68),(96,96),(0,96)])
            shape(0x56213D, [(0,75),(27,85),(66,79),(84,68),(96,65),(96,97),(0,97)])
        }
    }
}
