import Foundation

/// The two parallel centerlines, expressed in the axis we are measuring along.
/// Two dividers at y = 30.5 and 73 have a midpoint at 51.75, even at 1×.
struct MidpointGuide: Equatable {
    let axis: SnapResult.Alignment
    let first: CGFloat
    let last: CGFloat
    var middle: CGFloat { (first + last) / 2 }

    func ends(through p: CGPoint) -> Segment {
        switch axis {
        case .vertical:
            return Segment(start: CGPoint(x: p.x, y: first), end: CGPoint(x: p.x, y: last))
        case .horizontal:
            return Segment(start: CGPoint(x: first, y: p.y), end: CGPoint(x: last, y: p.y))
        }
    }
}

enum MidpointFinder {
    /// Prefer an actual edge if the pointer is closer to it. The middle has a smaller
    /// acquisition radius than an edge. The user can always bypass both with Option.
    static func apply(_ hit: inout SnapResult, at raw: CGPoint, raster: some PixelSource, zoom: CGFloat,
                      radius: CGFloat, lines: [Segment]) {
        let tolerance = min(6, min(3, radius) / max(zoom, 0.001))
        var best: MidpointGuide?
        var distance = CGFloat.infinity
        for axis: SnapResult.Alignment in [.vertical, .horizontal] {
            if let locked = hit.alignment, locked != axis { continue }
            let y = axis == .vertical
            let coordinate = y ? raw.y : raw.x
            // A distant letter beside the cursor must not move the whole guide sideways.
            let rawCross = y ? raw.x : raw.y
            let projected = y ? hit.point.x : hit.point.y
            let cross = hit.alignment != nil || abs(projected - rawCross) <= 0.5 ? projected : rawCross.rounded()
            let snapped = y ? hit.horizontalEdge : hit.verticalEdge
            let edgeDistance = abs((y ? hit.point.y : hit.point.x) - coordinate)
            if snapped && edgeDistance < 0.5 { continue }
            let marked = markedPair(lines, vertical: y, at: coordinate, cross: cross)
            let pair = marked.flatMap { abs($0.middle - coordinate) <= tolerance ? $0 : nil } ?? raster.withPixels { p in
                rasterPair(p, vertical: y, at: coordinate, cross: cross)
            }
            guard let pair, pair.last - pair.first >= 4, (pair.last - pair.first) * zoom >= 6 else { continue }
            let cost = abs(pair.middle - coordinate)
            guard cost <= tolerance, cost < distance, !snapped || cost < edgeDistance else { continue }
            best = pair
            distance = cost
        }
        guard let best else { return }
        hit.midpoint = best
        if best.axis == .vertical {
            hit.point.y = best.middle
            hit.horizontalEdge = false
            if hit.alignment == nil && abs(hit.point.x - raw.x) > 0.5 {
                hit.point.x = raw.x.rounded()
                hit.verticalEdge = false
            }
        } else {
            hit.point.x = best.middle
            hit.verticalEdge = false
            if hit.alignment == nil && abs(hit.point.y - raw.y) > 0.5 {
                hit.point.y = raw.y.rounded()
                hit.horizontalEdge = false
            }
        }
    }

    private static func markedPair(_ lines: [Segment], vertical: Bool, at position: CGFloat,
                                   cross: CGFloat) -> MidpointGuide? {
        var lo = -CGFloat.infinity
        var hi = CGFloat.infinity
        for line in lines where vertical ? line.dy == 0 : line.dx == 0 {
            let a = vertical ? line.start.x : line.start.y
            let b = vertical ? line.end.x : line.end.y
            guard min(a,b) <= cross && max(a,b) >= cross else { continue }
            let coordinate = vertical ? line.start.y : line.start.x
            if coordinate < position { lo = max(lo, coordinate) }
            if coordinate > position { hi = min(hi, coordinate) }
        }
        guard lo.isFinite, hi.isFinite else { return nil }
        return MidpointGuide(axis: vertical ? .vertical : .horizontal, first: lo, last: hi)
    }

    /// Find the two sides of each stroke, then average the two stroke centers.
    /// Require continuity along the stroke so a nearby letter is not mistaken for a rule.
    private static func rasterPair(_ p: PixelPlane, vertical: Bool, at position: CGFloat,
                                   cross: CGFloat) -> MidpointGuide? {
        let limit = vertical ? p.height : p.width
        let rows = vertical ? p.width : p.height
        let step = vertical ? p.bytesPerRow : 4
        let stride = vertical ? 4 : p.bytesPerRow
        guard limit >= 6, rows >= 17 else { return nil }
        let row = max(0, min(rows - 1, Int(floor(cross))))
        let center = max(0, min(limit - 1, Int(floor(position))))
        let base = row * stride
        func nearest(_ direction: Int) -> CGFloat? {
            var near = direction < 0 ? center : center + 1
            let stop = max(1, min(limit - 1, near + direction * 2048))
            while (direction < 0 ? near >= stop : near <= stop) {
                defer { near += direction }
                guard let strength = p.edgeStrength(at: base + near * step, position: near, limit: limit, step: step)
                else { continue }
                let inside = base + (direction < 0 ? near - 1 : near) * step
                let outside = inside - direction * step
                for width in 1...8 {
                    let far = near + width * direction
                    guard far > 0, far < limit else { break }
                    let back = inside + width * direction * step
                    guard p.contrast(outside, back) <= max(8, strength / 3),
                          p.contrast(back, back - direction * step) >= 12 else { continue }
                    var support = 0
                    for delta in [-16, -12, -8, -4, 4, 8, 12, 16] where (0..<rows).contains(row + delta) {
                        let d = delta * stride
                        if p.contrast(inside+d, outside+d) >= 12,
                           p.contrast(back+d, back - direction * step + d) >= 12,
                           p.contrast(inside, inside+d) < 16 { support += 1 }
                    }
                    if support >= 4 { return CGFloat(near + far) / 2 }
                    break
                }
            }
            return nil
        }
        guard let lo = nearest(-1), let hi = nearest(1) else { return nil }
        return MidpointGuide(axis: vertical ? .vertical : .horizontal, first: lo, last: hi)
    }
}
