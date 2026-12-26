import AppKit

/// A drawing on the existing overlay, never another window or mouse target.
/// The meter and this loupe read the same crop, including during a drag.
@MainActor
enum LivePointerLoupe {
    static func frame(at point: CGPoint, cursor: CGPoint, avoiding obstacles: [CGRect], in bounds: CGRect) -> CGRect? {
        let blocked = obstacles + [CGRect(origin: cursor, size: .zero).insetBy(dx: -10, dy: -10)]
        for size in [CGSize(width: 196, height: 164), CGSize(width: 152, height: 128), CGSize(width: 116, height: 100)] {
            guard bounds.width >= size.width + 12, bounds.height >= size.height + 12 else { continue }
            let result = LoupePlacement.frame(near: point, size: size, avoiding: blocked, inside: bounds)
            guard bounds.contains(result), !result.insetBy(dx: -10, dy: -10).contains(point),
                  !blocked.contains(where: { $0.intersects(result) }) else { continue }
            return result
        }
        // On a very small or crowded surface the meter remains available.
        return nil
    }

    static func draw(_ lens: LiveLens, for session: LiveMeasurement, in viewport: Viewport,
                     avoiding obstacles: [CGRect], lines: [Segment], backing: CGFloat) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let point = viewport.view(lens.source.point)
        let cursor = session.pointer.map { viewport.view(lens.screen.source($0)) } ?? point
        var blockers = obstacles
        for line in lines {
            let a = line.start, b = line.end
            if line.length <= 80 || abs(line.dx) < 4 || abs(line.dy) < 4 {
                blockers.append(CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
                                       width: abs(line.dx), height: abs(line.dy)).insetBy(dx: -8, dy: -8))
            } else {
                for p in [a, b] { blockers.append(CGRect(origin: p, size: .zero).insetBy(dx: -8, dy: -8)) }
            }
        }
        guard let rect = frame(at: point, cursor: cursor, avoiding: blockers, in: viewport.bounds) else { return }
        RulerCanvas.drawLoupeBody(rect, context: ctx)
        let aperture = CGRect(x: rect.minX + 5, y: rect.minY + 5, width: rect.width - 10, height: rect.height - 34)
        let cell = CGFloat(session.power) / backing
        RulerCanvas.drawPixels(of: lens.raster, centeredAt: lens.local.point, inside: aperture,
                               cell: cell, backing: backing, context: ctx, hit: lens.local)
        if session.outlinesActive {
            NearbyEdges.drawRim(lens, aperture: aperture, cell: cell, in: ctx)
        }
        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        let power = Ink.text("\(session.power)×", font: font, color: .white)
        let y = aperture.maxY + 6
        power.draw(at: CGPoint(x: rect.maxX - power.size().width - 10, y: y))
        let hit = lens.source
        let hint = session.adjustedLine != nil ? session.model.board.activeEnd.rawValue :
            (hit.midpoint != nil ? "Midpoint" : (hit.hasEdge ? "Edge" : "Free"))
        let status = Ink.text(session.model.text(hint), font: font,
                              color: hit.hasSnap ? NSColor(srgbRed: 1, green: 0.72, blue: 0.3, alpha: 1) : .white)
        if status.size().width + power.size().width + 25 <= rect.width {
            status.draw(at: CGPoint(x: rect.minX + 10, y: y))
        }
    }
}
