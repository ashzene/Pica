import Foundation

/// One angle on the current image. Geometry stays in the original pixel grid,
/// even when the user changes units, precision or the zoom of the canvas.
struct AngleMark: Equatable, Sendable {
    let vertex: CGPoint
    let start: CGFloat
    let sweep: CGFloat
    let extent: CGFloat
    let isInclination: Bool
    var degrees: CGFloat { abs(sweep) * 180 / .pi }

    /// Use the horizontal ray pointing toward the tip, even for a leftward
    /// measurement. The sign only controls which side of the ray to draw on.
    init?(inclination line: Segment) {
        guard line.dx != 0, line.dy != 0, line.length.isFinite else { return nil }
        vertex = line.start
        start = line.dx > 0 ? 0 : .pi
        let slope = atan2(line.dy, abs(line.dx))
        sweep = line.dx > 0 ? slope : -slope
        extent = line.length
        isInclination = true
    }

    init?(in readings: [Reading], activeID: Int?, fixedID: Int?) {
        // A pending point or a selection on another display has no direction here.
        guard let active = readings.lastIndex(where: { activeID == nil || $0.id == activeID }) else { return nil }
        let current = readings[active]
        if readings.count == 1 {
            guard fixedID == nil || fixedID == current.id else { return nil }
            self.init(inclination: current.line)
            return
        }
        if let fixedID {
            let comparison = current.id == fixedID ? readings.last { $0.id != fixedID } : current
            guard let pinned = readings.first(where: { $0.id == fixedID }),
                  let other = comparison, pinned.source == other.source else { return nil }
            self.init(pinned.line, other.line)
            return
        }

        if let slope = AngleMark(inclination: current.line) {
            self = slope
            return
        }
        // Continuing a diagonal with a vertical (or horizontal) stroke
        // should keep the diagonal's inclination at their meeting point.
        func joined(_ item: Reading) -> Bool {
            item.source == current.source && Self.joint(item.line, current.line) != nil
        }
        func angle(with item: Reading) -> AngleMark? {
            let line = item.line
            guard item.source == current.source, let corner = AngleMark(line, current.line) else { return nil }
            guard line.dx != 0, line.dy != 0 else { return corner }
            let p = corner.vertex
            let tip = p.distance(to: line.start) > p.distance(to: line.end) ? line.start : line.end
            return AngleMark(inclination: Segment(start: p, end: tip))
        }
        // A continuation wins over a crossing. Otherwise skip unrelated
        // lines, preferring earlier measurements over later ones.
        let before = readings[..<active]
        let after = readings[(active + 1)...]
        if let other = before.last(where: joined) ?? after.first(where: joined) {
            guard let mark = angle(with: other) else { return nil }
            self = mark
            return
        }
        for item in before.reversed() {
            if let mark = angle(with: item) { self = mark; return }
        }
        for item in after {
            if let mark = angle(with: item) { self = mark; return }
        }
        return nil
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
        isInclination = false
        let sign = directionA * directionB
        sweep = atan2(sign * cross, sign * dot)
    }
}
