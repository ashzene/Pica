import Foundation

/// One angle on the current image. Geometry stays in the original pixel grid,
/// even when the user changes units, precision or the zoom of the canvas.
struct AngleMark: Equatable, Sendable {
    let vertex: CGPoint
    let start: CGFloat
    let sweep: CGFloat
    let extent: CGFloat
    var degrees: CGFloat { abs(sweep) * 180 / .pi }

    init?(in readings: [Reading], activeID: Int?, fixedID: Int?) {
        guard readings.count > 1 else { return nil }
        guard let active = readings.lastIndex(where: { $0.id == activeID && $0.id != fixedID })
                ?? readings.lastIndex(where: { $0.id != fixedID }) else { return nil }
        let other: Int
        if let fixedID {
            // A reference on a different display can compare lengths but
            // shares no physical vertex with any stroke on this one.
            guard let pinned = readings.firstIndex(where: { $0.id == fixedID }) else { return nil }
            other = pinned
        } else {
            // A user can continue an older line from its context menu.
            // Prefer a real joint without changing the length comparison.
            let current = readings[active]
            func joined(_ line: Reading) -> Bool {
                line.source == current.source && Self.joint(line.line, current.line) != nil
            }
            other = readings[..<active].lastIndex(where: joined)
                ?? readings[(active + 1)...].firstIndex(where: joined)
                ?? (active > 0 ? active - 1 : 1)
        }
        let a = readings[other], b = readings[active]
        guard a.source == b.source else { return nil }
        self.init(a.line, b.line)
    }

    private static func joint(_ a: Segment, _ b: Segment) -> CGPoint? {
        if a.end == b.start || a.end == b.end { return a.end }
        if a.start == b.start || a.start == b.end { return a.start }
        return nil
    }

    init?(_ a: Segment, _ b: Segment) {
        guard a.length > 0, b.length > 0, a.length.isFinite, b.length.isFinite else { return nil }
        let cross = a.dx * b.dy - a.dy * b.dx
        let dot = a.dx * b.dx + a.dy * b.dy
        guard cross.isFinite, dot.isFinite else { return nil }
        let directionA: CGFloat, directionB: CGFloat
        if let joint = Self.joint(a, b) {
            // Point both rays away from the joint. Subtracting two bearings
            // would give the turn taken by the pointer instead of the corner.
            vertex = joint
            directionA = joint == a.end ? -1 : 1
            directionB = joint == b.end ? -1 : 1
            extent = min(a.length, b.length)
        } else {
            guard cross != 0 else { return nil }
            let x = b.start.x - a.start.x, y = b.start.y - a.start.y
            let t = (x * b.dy - y * b.dx) / cross
            let s = (x * a.dy - y * a.dx) / cross
            guard (0...1).contains(t), (0...1).contains(s) else { return nil }
            vertex = CGPoint(x: a.start.x + a.dx * t, y: a.start.y + a.dy * t)
            // At a crossing choose the smaller angle. Of the equal sectors
            // use the one with the most space on both strokes for the arc.
            var best: (a: CGFloat, b: CGFloat, length: CGFloat)?
            for u: CGFloat in [1, -1] {
                for v: CGFloat in [1, -1] where u * v * dot >= 0 {
                    let reach = min((u > 0 ? 1 - t : t) * a.length, (v > 0 ? 1 - s : s) * b.length)
                    if reach > (best?.length ?? 0) { best = (u, v, reach) }
                }
            }
            guard let best else { return nil }
            (directionA, directionB, extent) = best
        }
        start = atan2(directionA * a.dy, directionA * a.dx)
        let sign = directionA * directionB
        sweep = atan2(sign * cross, sign * dot)
    }
}
