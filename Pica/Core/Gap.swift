import Foundation

/// A gap is a run of pixels bounded by two local contrast peaks, or by one peak
/// and the image boundary. Only pixels from the same row or column form a pair.
struct Gap: Equatable, Sendable {
    let line: Segment
    var horizontal: Bool { line.dy == 0 }

    func nearestEnd(to location: CGPoint) -> SnapResult {
        let nearStart = line.start.distance(to: location) < line.end.distance(to: location)
        return SnapResult(point: nearStart ? line.start : line.end,
                          verticalEdge: horizontal, horizontalEdge: !horizontal,
                          alignment: horizontal ? .horizontal : .vertical)
    }
}

enum GapFinder {
    /// Look just above and below the pointer too. Otherwise the end of a one-pixel
    /// divider would require the user to land on its precise row at a reduced zoom.
    static func resolve(_ point: CGPoint, raster: some PixelSource, zoom: CGFloat, alternate: Bool = false) -> Gap? {
        guard point.x.isFinite, point.y.isFinite, point == point.clamped(to: raster.size) else { return nil }
        // A view → image round trip can put an exact boundary a few
        // floating-point steps below its integer coordinate.
        func stable(_ value: CGFloat) -> CGFloat {
            abs(value - value.rounded()) < 1e-9 ? value.rounded() : value
        }
        let x = stable(point.x), y = stable(point.y)
        let reach = min(6, 2.5 / max(zoom, 0.001))
        return raster.withPixels { plane in
            let h = candidate(plane, axis: x, cross: y, vertical: false, reach: reach)
            let v = candidate(plane, axis: y, cross: x, vertical: true, reach: reach)
            let match: Gap?
            if let h, let v {
                let preferHorizontal = h.cost <= v.cost
                match = preferHorizontal != alternate ? h.gap : v.gap
            } else { match = alternate ? nil : (h ?? v)?.gap }
            return match?.visibleMargin(at: CGPoint(x: x, y: y), on: plane)
        }
    }

    /// For a slightly off-axis drag, verify that the anchored edge and the
    /// proposed end bound the same run. Look on the proposed axis only.
    static func bridges(_ anchor: CGPoint, _ tip: CGPoint, vertical: Bool,
                        raster: some PixelSource, zoom: CGFloat, tolerance: CGFloat) -> Bool {
        let start = vertical ? anchor.y : anchor.x
        let end = vertical ? tip.y : tip.x
        let cross = vertical ? anchor.x : anchor.y
        guard start == start.rounded(), anchor == anchor.clamped(to: raster.size) else { return false }
        let reach = min(6, 2.5 / max(zoom, 0.001))
        return raster.withPixels { plane in
            guard let line = candidate(plane, axis: (start + end) / 2, cross: cross,
                                       vertical: vertical, reach: reach)?.gap.line else { return false }
            let low = vertical ? line.start.y : line.start.x
            let high = vertical ? line.end.y : line.end.x
            let fixed = start < end ? low : high
            let other = start < end ? high : low
            return start == fixed && abs(end - other) * zoom <= tolerance
        }
    }

    private struct Candidate {
        let gap: Gap
        let cost: CGFloat
    }

    private static func candidate(_ plane: PixelPlane, axis: CGFloat, cross: CGFloat, vertical: Bool,
                                  reach: CGFloat) -> Candidate? {
        let limit = vertical ? plane.height : plane.width
        let rows = vertical ? plane.width : plane.height
        let step = vertical ? plane.bytesPerRow : 4
        let rowBytes = vertical ? 4 : plane.bytesPerRow
        let cell = min(limit - 1, Int(floor(axis)))
        let low = max(0, Int(ceil(cross - reach)) - 1)
        let high = min(rows - 1, Int(floor(cross + reach)))
        guard low <= high else { return nil }
        let preferred = min(rows - 1, Int(floor(cross)))
        var best: Candidate?
        for row in low...high {
            let offset = abs(CGFloat(row) + 0.5 - cross)
            let penalty = offset * 5
            if let best, best.cost < 1 + penalty { continue }
            let base = row * rowBytes
            var left = cell
            while left > 0 && plane.edgeStrength(at: base + left * step, position: left, limit: limit, step: step) == nil {
                left -= 1
            }
            var right = cell + 1
            while right < limit && plane.edgeStrength(at: base + right * step, position: right, limit: limit, step: step) == nil {
                right += 1
            }
            // A featureless row offers no evidence of an interior spacing.
            if left == 0 && right == limit { continue }
            let cost = CGFloat(right - left) + penalty
            // The pixel readout samples below/right of a boundary. Match
            // that cell on equal scores so re-measuring a gap cannot drift
            // up/left one pixel along an otherwise identical edge.
            if let best, cost > best.cost || (cost == best.cost && row != preferred) { continue }
            let start = vertical ? CGPoint(x: row, y: left) : CGPoint(x: left, y: row)
            let end = vertical ? CGPoint(x: row, y: right) : CGPoint(x: right, y: row)
            best = Candidate(gap: Gap(line: Segment(start: start, end: end)), cost: cost)
        }
        return best
    }
}
