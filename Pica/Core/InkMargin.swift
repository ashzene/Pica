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
            let background = row * stride + start * step
            func fixed(_ r: Int) -> Bool {
                wall == 0 || wall == length ||
                    plane.edgeStrength(at: r * stride + wall * step, position: wall, limit: length, step: step) != nil
            }

            // Require plain background on both sides of the band of ink.
            // Never search beyond a blank row into a different line of text.
            var rows = [Int]()
            var strongest = 0
            for direction in [-1, 1] {
                var r = row + (direction > 0 ? 1 : 0)
                while true {
                    guard r >= 0, r < cross, abs(r - row) <= 56, fixed(r) else { return nil }
                    let base = r * stride + start * step
                    guard plane.contrast(background, base) <= 3 else { return nil }
                    var peak = 0
                    for n in 1..<span {
                        peak = max(peak, plane.contrast(background, base + n * advance))
                    }
                    if peak < 12 { break }
                    strongest = max(strongest, peak)
                    rows.append(r)
                    r += direction
                }
            }
            guard (5...82).contains(rows.count), strongest >= 28, rows.contains(row) else { return nil }

            // Use the half-contrast boundary, rejecting antialiasing shoulders
            // and any row whose first sharp edge doesn't support that boundary.
            let pointerRow = horizontal ? point.y : point.x
            var edge = width + 2
            var best = row
            var canRefine = false
            for r in rows {
                let base = r * stride + start * step
                for n in 1...min(width + 1, room - 1, edge) {
                    let index = base + n * advance
                    let position = wall + (fromStart ? n : -n)
                    let contrast = plane.contrast(background, index)
                    guard contrast >= 4 else { continue }
                    if plane.edgeStrength(at: r * stride + position * step, position: position,
                                          limit: length, step: step) != nil {
                        // On a small antialiased stroke the strongest step
                        // can land one pixel before the half-contrast cell.
                        var distance = n
                        if 2 * contrast < strongest {
                            guard n + 1 < room, 2 * plane.contrast(background, index + advance) >= strongest
                            else { break }
                            distance += 1
                            if r == row && n == width { canRefine = true }
                        }
                        if distance < edge || (distance == edge &&
                            abs(CGFloat(r) - pointerRow) < abs(CGFloat(best) - pointerRow)) {
                            edge = distance
                            best = r
                        }
                        break
                    }
                    if 2 * contrast >= strongest { break }
                }
            }
            guard edge > 1, edge <= width || (edge == width + 1 && canRefine) else { return nil }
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
