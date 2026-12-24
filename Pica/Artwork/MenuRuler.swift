import AppKit

/// A template stays legible over both menu bar appearances. The cuts are
/// transparent so the tick marks also read on a selected menu bar item.
@MainActor
enum MenuRuler {
    static let image: NSImage = {
        let template = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.saveGState()
            defer { ctx.restoreGState() }
            ctx.translateBy(x: bounds.midX, y: bounds.midY)
            ctx.rotate(by: 40 * .pi / 180)
            ctx.setFillColor(gray: 0, alpha: 1)
            let body = CGRect(x: -9.5, y: -3.75, width: 19, height: 7.5)
            ctx.addPath(CGPath(roundedRect: body, cornerWidth: 1.45, cornerHeight: 1.45, transform: nil))
            ctx.fillPath()
            ctx.setBlendMode(.clear)
            ctx.fillEllipse(in: CGRect(x: -8, y: -2, width: 2.35, height: 2.35))
            for i in 0..<5 {
                let x = -4.6 + CGFloat(i) * 2.85
                let depth: CGFloat = i.isMultiple(of: 2) ? 3.9 : 2.25
                ctx.fill(CGRect(x: x - 0.62, y: body.maxY - depth, width: 1.24, height: depth + 0.5))
            }
            return true
        }
        template.isTemplate = true
        template.accessibilityDescription = "Pica"
        return template
    }()
}
