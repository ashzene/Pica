import AppKit

struct LoupePlacement {
    static func frame(near target: CGPoint, size: CGSize, avoiding obstacles: [CGRect], inside bounds: CGRect) -> CGRect {
        let margin: CGFloat = 18
        let room = bounds.insetBy(dx: 6, dy: 6)
        var best = CGRect.zero
        var cost = CGFloat.infinity
        for dx in [margin, -size.width - margin] {
            for dy in [-size.height - margin, margin, -size.height / 2] {
                let x = target.x + dx
                let y = target.y + dy
                let origin = CGPoint(x: min(room.maxX - size.width, max(room.minX, x.rounded())),
                                     y: min(room.maxY - size.height, max(room.minY, y.rounded())))
                let candidate = CGRect(origin: origin, size: size)
                var weight = (abs(x - origin.x) + abs(y - origin.y)) * 0.05
                if candidate.insetBy(dx: -10, dy: -10).contains(target) { weight += 10000 }
                if dy == -size.height / 2 { weight += 12 }
                for obstacle in obstacles {
                    let overlap = obstacle.intersection(candidate)
                    if !overlap.isEmpty { weight += overlap.width * overlap.height }
                }
                if weight < cost { best = candidate; cost = weight }
            }
        }
        return best
    }
}

extension RulerCanvas {
    func drawLoupe(_ viewport: Viewport, hit: SnapResult, avoiding labels: [CGRect], in safeArea: CGRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let at = viewport.view(hit.point)
        var blockers = labels
        if let anchor { blockers.append(CGRect(origin: viewport.view(anchor), size: .zero).insetBy(dx: -10, dy: -10)) }
        if let pointer { blockers.append(CGRect(origin: pointer, size: .zero).insetBy(dx: -8, dy: -8)) }
        if fullScreen {
            blockers.append(CGRect(x: bounds.midX - 285, y: model.barAtTop ? 0 : bounds.maxY - 96,
                                   width: 570, height: model.barAtTop ? 114 : 96))
        }
        let small = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        let coords = model.number(hit.point.x) + ", " + model.number(hit.point.y) + " px"
        let source = Ink.text(coords, font: small, color: .white)
        let muted = NSColor.white.withAlphaComponent(0.82)
        let color = Ink.text(picture.raster.hex(at: hit.point),
                             font: .monospacedSystemFont(ofSize: 10.5, weight: .medium), color: muted)
        // Keep the lens still when the cursor crosses, for example, x = 999 → 1000.
        let digits = max(2, model.precision)
        let sample = String(repeating: "0", count: 5) + "." + String(repeating: "0", count: digits)
        let maximum = Ink.text(sample + ", " + sample + " px", font: small, color: .white)
        let width = 2 * ceil((max(maximum.size().width, source.size().width) + color.size().width + 30) / 2)
        let panel = LoupePlacement.frame(near: at, size: CGSize(width: width, height: 174),
                                         avoiding: blockers, inside: safeArea)
        let body = NSBezierPath(roundedRect: panel, xRadius: 13, yRadius: 13)
        ctx.saveGState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowBlurRadius = 14
        shadow.shadowOffset = CGSize(width: 0, height: -3)
        shadow.set()
        NSColor(srgbRed: 0.105, green: 0.11, blue: 0.13, alpha: 0.97).setFill()
        body.fill()
        ctx.restoreGState()
        NSColor.white.withAlphaComponent(0.54).setStroke()
        body.lineWidth = 0.8
        body.stroke()
        let aperture = CGRect(x: panel.minX + 5, y: panel.minY + 5, width: panel.width - 10, height: 118)
        let backing = window?.backingScaleFactor ?? 2
        // This ratio is display backing pixels per source pixel, independent of canvas zoom.
        let power = max(model.lensPower, Int(ceil(viewport.scale * backing)))
        let cell = CGFloat(power) / backing
        Self.drawPixels(of: picture.raster, centeredAt: hit.point, inside: aperture,
                        cell: cell, backing: backing, context: ctx, hit: hit)
        let font = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
        let foreground = NSColor.white
        let info = gapHeld ? (gap == nil ? "No edge pair" : "Click to keep")
            : (keyboardTarget ? (anchor == nil ? board.activeEnd.rawValue : "Endpoint") : hit.hint)
        let status = Ink.text(info, font: font, color: hit.hasSnap ? .systemOrange : foreground)
        status.draw(at: CGPoint(x: panel.minX + 10, y: aperture.maxY + 5))
        let zoom = Ink.text("\(power)×", font: font, color: muted)
        zoom.draw(at: CGPoint(x: panel.maxX - 10 - zoom.size().width, y: aperture.maxY + 5))
        source.draw(at: CGPoint(x: panel.minX + 10, y: aperture.maxY + 26))
        color.draw(at: CGPoint(x: panel.maxX - 10 - color.size().width, y: aperture.maxY + 26))
    }

    static func drawPixels(of raster: Raster, centeredAt point: CGPoint, inside aperture: CGRect,
                           cell: CGFloat, backing: CGFloat, context ctx: CGContext, hit: SnapResult) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        NSBezierPath(roundedRect: aperture, xRadius: 8, yRadius: 8).addClip()
        NSColor(white: 0.34, alpha: 1).setFill()
        aperture.fill()
        let across = ceil(aperture.width / cell / 2) + 1
        let down = ceil(aperture.height / cell / 2) + 1
        let source = CGRect(x: point.x - across, y: point.y - down, width: 2 * across, height: 2 * down)
            .integral.intersection(CGRect(origin: .zero, size: raster.size))
        guard let crop = raster.image.cropping(to: source) else { return }
        let imageRect = CGRect(x: aperture.midX + (source.minX - point.x) * cell,
                               y: aperture.midY + (source.minY - point.y) * cell,
                               width: source.width * cell, height: source.height * cell)
        ctx.saveGState()
        ctx.translateBy(x: imageRect.minX, y: imageRect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .none
        ctx.draw(crop, in: CGRect(origin: .zero, size: imageRect.size))
        ctx.restoreGState()
        let grid = NSBezierPath()
        for x in 0...Int(source.width) {
            let p = imageRect.minX + CGFloat(x) * cell
            grid.move(to: CGPoint(x: p, y: imageRect.minY))
            grid.line(to: CGPoint(x: p, y: imageRect.maxY))
        }
        for y in 0...Int(source.height) {
            let p = imageRect.minY + CGFloat(y) * cell
            grid.move(to: CGPoint(x: imageRect.minX, y: p))
            grid.line(to: CGPoint(x: imageRect.maxX, y: p))
        }
        NSColor.gray.withAlphaComponent(0.55).setStroke()
        grid.lineWidth = 1 / backing
        grid.stroke()
        // The crosshair is on the selected coordinate, never half a cell away.
        for vertical in [true, false] {
            let a = vertical ? CGPoint(x: aperture.midX, y: aperture.minY) : CGPoint(x: aperture.minX, y: aperture.midY)
            let b = vertical ? CGPoint(x: aperture.midX, y: aperture.maxY) : CGPoint(x: aperture.maxX, y: aperture.midY)
            let snapped = vertical ? hit.guidesX : hit.guidesY
            Ink.path(a, b, NSColor.white.withAlphaComponent(0.86), width: 3 / backing)
            Ink.path(a, b, snapped ? Ink.orange : Ink.blue, width: 1.5 / backing)
        }
    }
}
