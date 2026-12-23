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

    /// A miniature landscape drawn directly into the exercise image. The
    /// same deterministic image is available offline and in either appearance.
    static func background(in ctx: CGContext, size: CGSize) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.scaleBy(x: size.width / 620, y: size.height / 380)
        func wash(_ colors: [Int], from: CGFloat, to: CGFloat) {
            ctx.drawLinearGradient(gradient(colors.map { rgb($0) }), start: CGPoint(x: 0, y: from),
                                   end: CGPoint(x: 0, y: to), options: [.drawsAfterEndLocation])
        }
        func ridge(_ start: CGFloat, _ nodes: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)],
                   colors: [Int], from: CGFloat, to: CGFloat) {
            ctx.saveGState()
            ctx.move(to: CGPoint(x: 0, y: start))
            for (x1, y1, x2, y2, x, y) in nodes {
                ctx.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1), control2: CGPoint(x: x2, y: y2))
            }
            ctx.addLine(to: CGPoint(x: 620, y: 380))
            ctx.addLine(to: CGPoint(x: 0, y: 380))
            ctx.closePath()
            ctx.clip()
            wash(colors, from: from, to: to)
            ctx.restoreGState()
        }
        wash([0x8AA3B0, 0xF1CDB2, 0xFFE6B6], from: 0, to: 150)
        let sun = CGPoint(x: 548, y: 92)
        ctx.drawRadialGradient(gradient([rgb(0xFFF4CC), rgb(0xFFD298, alpha: 0.56), rgb(0xFFCBB0, alpha: 0)]),
                               startCenter: sun, startRadius: 0, endCenter: sun, endRadius: 183, options: [])
        ctx.setFillColor(rgb(0xFFF9DE))
        ctx.fillEllipse(in: CGRect(x: sun.x - 19, y: sun.y - 19, width: 38, height: 38))
        ridge(85, [(37, 78, 55, 110, 89, 100), (121, 90, 128, 77, 211, 119),
                   (360, 181, 436, 106, 504, 141), (545, 162, 603, 101, 620, 109)],
              colors: [0xAB8F97, 0xF5B892, 0xFFD7A2], from: 70, to: 166)
        ridge(95, [(36, 98, 76, 133, 118, 142), (165, 154, 227, 100, 390, 141),
                   (489, 162, 481, 136, 524, 155), (558, 167, 588, 128, 620, 129)],
              colors: [0x856F83, 0xBB938F, 0xE9BF9C], from: 92, to: 194)

        // A narrow band of sunlight breaks into small reflections on the lake.
        wash([0xF6CCAB, 0x7DA8A7, 0x355F68], from: 163, to: 340)
        for i in 0..<117 {
            let depth = CGFloat(i) / 117
            let x = sun.x + sin(CGFloat(i * 48)) * (10 + depth * 17)
            let width = (4 + 17 * depth) * (1 + cos(CGFloat(i * 15)))
            ctx.setFillColor(rgb(0xFFF2C3, alpha: 0.64 - 0.54 * depth))
            ctx.fillEllipse(in: CGRect(x: x - width / 2, y: 164 + depth * 127, width: width, height: 0.9))
        }
        ridge(117, [(60, 147, 73, 133, 129, 158), (265, 223, 400, 151, 477, 163),
                    (498, 163, 519, 177, 533, 179), (495, 183, 416, 188, 396, 202),
                    (459, 207, 530, 215, 620, 207)],
              colors: [0x686E78, 0xA99A91, 0xB6B8A5], from: 116, to: 183)
        ridge(138, [(79, 157, 32, 190, 138, 195), (294, 210, 357, 209, 489, 219),
                    (511, 226, 549, 225, 556, 218), (568, 206, 602, 201, 620, 192)],
              colors: [0x565F6D, 0x697D7C, 0x95A99A], from: 136, to: 255)
        ridge(188, [(32, 188, 77, 235, 134, 239), (290, 253, 395, 292, 538, 252),
                    (562, 244, 599, 233, 620, 232)],
              colors: [0x3A575A, 0x568180, 0xACBF9F], from: 186, to: 334)
        ridge(245, [(70, 252, 68, 308, 196, 319), (330, 337, 478, 349, 620, 262)],
              colors: [0x244448, 0x395D56, 0x75896E], from: 245, to: 372)

        func fir(x: CGFloat, base: CGFloat, height: CGFloat, color: Int) {
            ctx.saveGState()
            ctx.translateBy(x: x, y: base - height)
            ctx.scaleBy(x: height, y: height)
            ctx.setFillColor(rgb(color))
            ctx.fill(CGRect(x: -0.009, y: 0.12, width: 0.018, height: 0.88))
            for side: CGFloat in [-1, 1] {
                for i in 1...19 {
                    let y = CGFloat(i) * 0.044
                    let width = (0.011 + 0.13 * y) * (0.94 + 0.18 * sin(CGFloat(i * 11) + x)) * side
                    ctx.move(to: CGPoint(x: 0, y: y - 0.056))
                    ctx.addLine(to: CGPoint(x: width, y: y + 0.068))
                    ctx.addLine(to: CGPoint(x: 0, y: y + 0.031))
                    ctx.closePath()
                    ctx.fillPath()
                }
            }
            ctx.restoreGState()
        }
        for x in stride(from: 0, through: 620, by: 4) {
            let pos = CGFloat(x)
            let root = 299 + 56 * sin(pos * .pi / 620) - 8 * cos(pos * .pi / 68)
            fir(x: pos, base: root + 5, height: 19 + 9 * sin(46 * pos + 2), color: 0x264647)
        }
        ridge(283, [(76, 298, 125, 341, 266, 349), (375, 355, 548, 320, 620, 288)],
              colors: [0x264647, 0x1E3A3B], from: 278, to: 380)
        for x in stride(from: 0, through: 620, by: 7) {
            let pos = CGFloat(x)
            let edge = pow(abs(pos - 310) / 310, 3)
            let height = 46 + 14 * sin(pos * 11) + (78 + 31 * cos(pos)) * edge
            fir(x: pos, base: 397, height: height, color: 0x152E32)
        }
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
