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
            let left = fromStart ? wall : wall - edge
            let right = fromStart ? wall + edge : wall
            guard CGFloat(left) <= axis, axis < CGFloat(right) else { return nil }
            let lo = horizontal ? CGPoint(x: left, y: best) : CGPoint(x: best, y: left)
            let hi = horizontal ? CGPoint(x: right, y: best) : CGPoint(x: best, y: right)
            return Gap(line: Segment(start: lo, end: hi))
        }
        return search(fromStart: true) ?? search(fromStart: false) ?? self
    }
}
