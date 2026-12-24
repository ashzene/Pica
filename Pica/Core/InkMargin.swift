import Foundation

extension Gap {
    /// A pointer level with the stem of a T misses its top bar. For a compact
    /// mark opposite a continuous straight wall, find the nearest projecting
    /// stroke. Move the *whole* line onto its row so both ends stay verifiable.
    /// This is exclusive to G. A direct drag can still aim at the stem.
    func visibleMargin(at point: CGPoint, on plane: PixelPlane) -> Gap {
        let length = horizontal ? plane.width : plane.height
        let cross = horizontal ? plane.height : plane.width
        let step = horizontal ? 4 : plane.bytesPerRow
        let stride = horizontal ? plane.bytesPerRow : 4
        let a = Int(horizontal ? line.start.x : line.start.y)
        let b = Int(horizontal ? line.end.x : line.end.y)
        let row = Int(horizontal ? line.start.y : line.start.x)
        let axis = horizontal ? point.x : point.y
        let width = b - a
        // Bound the work per pointer event independently of canvas scale.
        guard (4...512).contains(width), row > 0, row < cross - 1 else { return self }

        func search(fromStart: Bool) -> Gap? {
            let wall = fromStart ? a : b
            let start = fromStart ? wall : wall - 1
            let advance = fromStart ? step : -step
            let room = fromStart ? length - a : b
            guard room > width else { return nil }
            let span = min(room, width + 38)
            let continuation = min(room, width + 96)
            let background = row * stride + start * step
            func fixed(_ r: Int) -> Bool {
                wall == 0 || wall == length ||
                    plane.edgeStrength(at: r * stride + wall * step, position: wall, limit: length, step: step) != nil
            }

            // Some characters have disconnected parts. Bridge a short break
            // only if adjacent ink continues across every intermediate row.
            // Distant ink cannot set the threshold or become an endpoint.
            var rows = [Int]()
            var strongest = 0
            for direction in [-1, 1] {
                var r = row + (direction > 0 ? 1 : 0)
                var breakLength = 0
                while true {
                    guard r >= 0, r < cross, abs(r - row) <= 56, fixed(r) else { return nil }
                    let base = r * stride + start * step
                    guard plane.contrast(background, base) <= 3 else { return nil }
                    var peak = 0
                    for n in 1..<span {
                        peak = max(peak, plane.contrast(background, base + n * advance))
                    }
                    if peak < 12 {
                        guard breakLength < 3, (span..<continuation).contains(where: {
                            plane.contrast(background, base + $0 * advance) >= 12
                        }) else { break }
                        breakLength += 1
                    } else {
                        breakLength = 0
                        strongest = max(strongest, peak)
                        rows.append(r)
                    }
                    r += direction
                }
            }
            // Two rows can already describe a rounded tip. A single row
            // has no neighboring stroke to confirm or refine its boundary.
            guard (2...82).contains(rows.count), strongest >= 28, rows.contains(row) else { return nil }

            // Stop at the first half-contrast cell. A one-pixel stem may
            // have a sharper exit than entry. Requiring a local maximum
            // here would pick its far edge. Reject gradual transitions and
            // never look through a separate weak stroke for a stronger one.
            let pointerRow = horizontal ? point.y : point.x
            var edge = width + 2
            var best = row
            for r in rows {
                let base = r * stride + start * step
                for n in 1...min(width + 1, room - 1, edge) {
                    let index = base + n * advance
                    let position = wall + (fromStart ? n : -n)
                    let contrast = plane.contrast(background, index)
                    guard contrast >= 4 else { continue }
                    if 2 * contrast < strongest {
                        if plane.edgeStrength(at: r * stride + position * step, position: position,
                                              limit: length, step: step) != nil,
                           n + 1 < room, 2 * plane.contrast(background, index + advance) < strongest {
                            break
                        }
                        continue
                    }
                    let closer = abs(CGFloat(r) - pointerRow) < abs(CGFloat(best) - pointerRow)
                    if plane.contrast(index, index - advance) >= 12, n < edge || closer {
                        edge = n
                        best = r
                    }
                    break
                }
            }
            guard edge > 1, edge <= width + 1 else { return nil }
            if horizontal, let top = rows.min(), let bottom = rows.max(),
               let accent = Self.alignedAccent(
                   above: top...bottom, edge: edge, room: room, strongest: strongest, plane: plane,
                   background: background, advance: advance, fixed: fixed, base: { $0 * stride + start * step }
               ) {
                edge = accent.edge
                best = accent.row
            }
            let left = fromStart ? wall : wall - edge
            let right = fromStart ? wall + edge : wall
            guard CGFloat(left) <= axis, axis < CGFloat(right) else { return nil }
            let lo = horizontal ? CGPoint(x: left, y: best) : CGPoint(x: best, y: left)
            let hi = horizontal ? CGPoint(x: right, y: best) : CGPoint(x: best, y: right)
            return Gap(line: Segment(start: lo, end: hi))
        }
        return search(fromStart: true) ?? search(fromStart: false) ?? self
    }

    /// The dot of an i or a pair of accents can project past a narrow stem.
    /// Use the stem to bound the search. The endpoint must be on the mark,
    /// with a clear path back to the same wall, in either reading direction.
    private static func alignedAccent(above rows: ClosedRange<Int>, edge: Int, room: Int,
                                      strongest: Int, plane: PixelPlane, background: Int,
                                      advance: Int, fixed: (Int) -> Bool, base: (Int) -> Int)
    -> (edge: Int, row: Int)? {
        guard rows.count >= 5, rows.lowerBound > 2 else { return nil }
        func ink(_ r: Int, _ x: Int) -> Bool {
            2 * plane.contrast(background, base(r) + x * advance) >= strongest
        }
        let middle = rows.lowerBound + rows.count / 2
        var end = edge
        let limit = min(room, edge + min(12, rows.count / 2) + 1)
        while end < limit, ink(middle, end) { end += 1 }
        guard end > edge, end < limit else { return nil }
        // Reject sloping or tapering stems. Antialiasing may shorten the caps.
        for r in rows.dropFirst().dropLast() {
            guard ink(r, edge), ink(r, end - 1), !ink(r, end) else { return nil }
        }
        let width = end - edge
        let center = edge + end
        let stem = base(middle) + (center / 2) * advance
        let top = rows.lowerBound + (ink(rows.lowerBound, center / 2) ? 0 : 1)
        let reach = min(10, max(2, rows.count / 3))
        let maxHeight = max(reach, width + 2)
        let stop = min(room, end + reach + 1)
        var mark = [Range<Int>]()
        var firstRow = 0
        var split = false
        var colorDistance = Int.max
        var peak = 0
        for r in stride(from: top - 1, through: max(0, top - reach - maxHeight - 1), by: -1) {
            guard fixed(r), plane.contrast(background, base(r)) <= 3 else { return nil }
            guard let left = (1..<stop).first(where: { ink(r, $0) }), left < end else {
                if !mark.isEmpty { break }
                if top - r > reach { return nil }
                continue
            }
            guard top - r > 1, left >= edge - reach else { return nil }
            var right = left
            for x in left..<stop where ink(r, x) {
                if x > right { split = true }
                right = x + 1
                let sample = base(r) + x * advance
                colorDistance = min(colorDistance, plane.contrast(stem, sample))
                peak = max(peak, plane.contrast(background, sample))
            }
            guard right < stop else { return nil }
            if mark.isEmpty { firstRow = r }
            mark.append(left..<right)
        }
        let height = mark.count
        guard height >= 2, height <= maxHeight, colorDistance <= max(12, strongest / 4),
              let left = mark.map(\.lowerBound).min(), left < edge,
              let right = mark.map(\.upperBound).max(),
              let bottom = mark.first, let tip = mark.last else { return nil }
        // A compact dot or a symmetric pair belongs over the center. A
        // sloping accent must approach the stem at its lower end.
        let span = right - left
        let centered = abs(left + right - center) <= (split ? 2 : 1)
        let compact = abs(span - height) <= 1 && span <= width + 3
        let paired = split && span <= 4 * height && span >= height
        let slanted = !split && height >= 3 && abs(bottom.lowerBound + bottom.upperBound - center) <= 2
            && bottom.lowerBound - tip.lowerBound >= 2 && edge - left <= height
            && mark.allSatisfy { $0.count <= width + 2 }
        guard (centered && (compact || paired)) || slanted else { return nil }
        // A thin stem can be lighter than its accent. Use the contrast of
        // the mark itself, just as a second measurement on this row would.
        for x in left..<edge {
            for i in mark.indices where mark[i].contains(x) {
                let row = firstRow - i
                let sample = base(row) + x * advance
                if 2 * plane.contrast(background, sample) >= peak,
                   plane.contrast(sample, sample - advance) >= 12 {
                    return (x, row)
                }
            }
        }
        return nil
    }
}
