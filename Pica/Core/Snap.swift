import Foundation

struct SnapResult: Equatable {
    var point: CGPoint
    var verticalEdge = false
    var horizontalEdge = false
    var alignment: Alignment?
    var midpoint: MidpointGuide?
    enum Alignment { case horizontal, vertical }

    var hasEdge: Bool { verticalEdge || horizontalEdge }
    var hasSnap: Bool { hasEdge || midpoint != nil }
    var guidesX: Bool { verticalEdge || midpoint?.axis == .horizontal }
    var guidesY: Bool { horizontalEdge || midpoint?.axis == .vertical }
    var hint: String {
        if midpoint != nil { return "Midpoint" }
        if alignment == .horizontal { return verticalEdge ? "Edge · Horizontal" : "Horizontal" }
        if alignment == .vertical { return horizontalEdge ? "Edge · Vertical" : "Vertical" }
        if verticalEdge && horizontalEdge { return "Corner" }
        return hasEdge ? "Edge" : "Free"
    }
}

/// A candidate is the boundary BETWEEN adjacent cells. Search a small local cross
/// instead of tracing the entire image. A thin rule's endpoint is allowed to win
/// even when only one row has a color change.
enum EdgeFinder {
    /// Distances here are in view points. Two clicks allow a small amount
    /// of aiming error. A drag stays free when edge snapping is off.
    enum Placement {
        case drag, twoClicks

        func aligns(dx: CGFloat, dy: CGFloat, reach: CGFloat, snap: Bool, bridgesGap: () -> Bool) -> Bool {
            let span = max(dx, dy), drift = min(dx, dy)
            guard span >= 4, drift <= reach else { return false }
            switch self {
            case .twoClicks:
                // Both clicks can be just inside a short inset. Allow
                // 4 pt of drift over 19 pt, before finding the far edge.
                return span >= 4 * drift
            case .drag:
                return snap && span >= 5 * drift && (drift <= 2.5 || bridgesGap())
            }
        }
    }

    static func resolve(_ location: CGPoint, raster: some PixelSource, zoom: CGFloat,
                        anchor: CGPoint? = nil, snap: Bool = true, lockAxis: Bool = false,
                        straighten: Bool = true, placement: Placement = .drag,
                        radius: CGFloat = 6, lines: [Segment] = []) -> SnapResult {
        let raw = location.clamped(to: raster.size)
        var result = SnapResult(point: raw.roundedToPixel())
        // Project onto the chosen axis first. Sampling the pointer's original row
        // can pick the end of a different separator and report it on this one.
        var probe = raw
        if let anchor {
            let ax = abs(raw.x - anchor.x)
            let ay = abs(raw.y - anchor.y)
            // Decide from the pointer, before a nearby corner can change the intended axis.
            let reach = min(6, radius)
            let align = lockAxis || straighten && placement.aligns(dx: ax * zoom, dy: ay * zoom, reach: reach, snap: snap) {
                GapFinder.bridges(anchor, raw, vertical: ay > ax, raster: raster, zoom: zoom, tolerance: reach)
            }
            if align {
                if ax >= ay {
                    probe.y = anchor.y
                    result.point.y = anchor.y
                    result.alignment = .horizontal
                } else {
                    probe.x = anchor.x
                    result.point.x = anchor.x
                    result.alignment = .vertical
                }
            }
        }
        guard snap else { return result }
        let search = min(18, radius / max(zoom, 0.001))
        let proximity = min(5, 2.5 / max(zoom, 0.001))
        raster.withPixels { plane in
            if result.alignment != .vertical,
               let x = edge(plane, axis: probe.x, cross: probe.y, transpose: false,
                            radius: search, proximity: proximity) {
                result.point.x = x
                result.verticalEdge = true
            }
            if result.alignment != .horizontal,
               let y = edge(plane, axis: probe.y, cross: probe.x, transpose: true,
                            radius: search, proximity: proximity) {
                result.point.y = y
                result.horizontalEdge = true
            }
        }
        if result.verticalEdge && result.horizontalEdge {
            // At fit-to-window zoom a long search normal to a border is useful.
            // The same distance *along* the border can move the anchor to a
            // different column of text. Only acquire both axes near a corner.
            let dx = abs(result.point.x - raw.x)
            let dy = abs(result.point.y - raw.y)
            let cornerReach = min(search, max(2.5, min(6, 3 / max(zoom, 0.001))))
            if dy <= cornerReach && dx > cornerReach {
                result.point.x = raw.x.rounded()
                result.verticalEdge = false
            } else if dx <= cornerReach && dy > cornerReach {
                result.point.y = raw.y.rounded()
                result.horizontalEdge = false
            }
        }
        MidpointFinder.apply(&result, at: probe, raster: raster, zoom: zoom, radius: radius, lines: lines)
        return result
    }

    private static func edge(_ plane: PixelPlane, axis: CGFloat, cross: CGFloat,
                             transpose: Bool, radius: CGFloat, proximity: CGFloat) -> CGFloat? {
        let limit = transpose ? plane.height : plane.width
        let crossLimit = transpose ? plane.width : plane.height
        let step = transpose ? plane.bytesPerRow : 4
        let stride = transpose ? 4 : plane.bytesPerRow
        let first = max(1, Int(ceil(axis - radius)))
        let last = min(limit - 1, Int(floor(axis + radius)))
        let low = max(0, Int(floor(cross - proximity)) - 1)
        let high = min(crossLimit - 1, Int(floor(cross + proximity)))
        var best: CGFloat?
        var bestCost = CGFloat.infinity
        // The image boundary is always available, even on a solid-color screenshot.
        let border = axis <= CGFloat(limit) / 2 ? CGFloat(0) : CGFloat(limit)
        if abs(border - axis) <= radius {
            best = border
            bestCost = abs(border - axis)
        }
        guard first <= last, low <= high else { return best }
        for position in first...last {
            let distance = abs(CGFloat(position) - axis)
            var support = 0
            var bestLocal = CGFloat.infinity
            for row in low...high {
                let offset = max(0, abs(CGFloat(row) + 0.5 - cross) - 0.5)
                guard offset <= proximity else { continue }
                let index = row * stride + position * step
                guard let strength = plane.edgeStrength(at: index, position: position, limit: limit, step: step) else {
                    continue
                }
                support += 1
                let weakness = max(0, CGFloat(48 - strength)) / 48
                bestLocal = min(bestLocal, offset * 0.95 + weakness * 0.65)
            }
            guard support > 0 else { continue }
            let continuity = min(CGFloat(support - 1) * 0.10, 0.55)
            let cost = distance + bestLocal - continuity
            if cost < bestCost {
                bestCost = cost
                best = CGFloat(position)
            }
        }
        return best
    }
}

extension PixelPlane {
    /// Reject the shoulder of a blurred edge and smooth gradients. Preserve
    /// both sides of a one-pixel hairline, which have equal contrast.
    @inline(__always)
    func edgeStrength(at index: Int, position: Int, limit: Int, step: Int) -> Int? {
        let strength = contrast(index, index - step)
        guard strength >= 4 else { return nil }
        if strength < 12 {
            return isFaintStep(at: index, position: position, limit: limit, step: step) ? strength : nil
        }
        let before = position > 1 ? contrast(index - step, index - step * 2) : 0
        let after = position + 1 < limit ? contrast(index, index + step) : 0
        guard strength >= before, strength >= after,
              strength > min(before, after) + 3 || strength >= 48 else { return nil }
        return strength
    }

    /// Almost matching, flat colors can hide a window edge on a desktop.
    /// Only accept that weaker signal when both regions persist, and the
    /// same boundary continues in both directions. This rules out narrow
    /// bands, antialiased shoulders, single-row noise and smooth ramps.
    private func isFaintStep(at index: Int, position: Int, limit: Int, step: Int) -> Bool {
        let depth = 8
        guard width >= 2 * depth + 1, height >= 2 * depth + 1,
              position > depth, position + depth < limit else { return false }
        // A stream row can end in padding. Compute both the perpendicular
        // stride and the sample's row or column from the actual pitch.
        let across = step == 4 ? bytesPerRow : 4
        let row = step == 4 ? index / bytesPerRow : (index % bytesPerRow) / 4
        let count = step == 4 ? height : width
        guard row >= depth, row + depth < count else { return false }
        let previous = index - step
        for d in 1...depth {
            guard contrast(previous, previous - d * step) <= 1,
                  contrast(index, index + d * step) <= 1 else { return false }
        }
        for d in [-8, -4, -1, 1, 4, 8] {
            let offset = d * across
            guard contrast(previous, previous + offset) <= 1,
                  contrast(index, index + offset) <= 1 else { return false }
        }
        return true
    }
}
