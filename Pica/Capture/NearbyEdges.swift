import AppKit

/// A visual aid on the live panel. Only the small patch already sampled for
/// the loupe is inspected, even when the lens points into a full frozen frame.
@MainActor
enum NearbyEdges {
    // Center a 48 pt hint on the sample and clip it at the real ends of the rule.
    private static let halfLength: CGFloat = 24

    static func bounds(for lens: LiveLens) -> CGRect {
        let s = lens.screen.scale
        // Invalidate the painted segment and a small rounding margin.
        let r = halfLength + 2
        return CGRect(x: lens.source.point.x / s - r, y: lens.source.point.y / s - r, width: r * 2, height: r * 2)
    }

    private static func enumerate(_ lens: LiveLens, within reach: CGFloat, _ visit: (CGRect) -> Void) {
        // Read beyond the drawn ends to tell long rules from glyphs.
        let r = min(42 * lens.screen.scale, 80)
        let center = lens.local.point
        let patch = CGRect(origin: center, size: .zero).insetBy(dx: -r, dy: -r).integral
            .intersection(CGRect(origin: .zero, size: lens.raster.size))
        guard !patch.isEmpty else { return }
        let x = Int(patch.minX)..<Int(patch.maxX)
        let y = Int(patch.minY)..<Int(patch.maxY)
        let minimum = Int(ceil(10 * lens.screen.scale))
        func visible(_ range: Range<Int>, at value: CGFloat) -> Range<Int> {
            let half = reach + 2
            return range.clamped(to: Int(floor(value - half))..<Int(ceil(value + half)))
        }
        lens.raster.withPixels { pixels in
            scan(pixels, vertical: true, across: visible(x, at: center.x),
                 along: y, minimum: minimum, visit)
            scan(pixels, vertical: false, across: visible(y, at: center.y),
                 along: x, minimum: minimum, visit)
        }
    }

    /// Only one rule may own the pointer. Rectangles are in the original
    /// pixel grid, with an exact boundary belonging to the cell on its right
    /// or below it, just like Raster.hex(at:).
    private static func nearest(_ lens: LiveLens) -> CGRect? {
        let center = lens.local.point
        let reach = 5 * lens.screen.scale
        var result: CGRect?
        var best = reach * reach
        enumerate(lens, within: reach) { rect in
            let dx = max(0, rect.minX - center.x, center.x - rect.maxX)
            let dy = max(0, rect.minY - center.y, center.y - rect.maxY)
            let distance = dx * dx + dy * dy
            if distance < best || (distance == best && (result == nil ||
                (rect.contains(center) && result?.contains(center) != true))) {
                result = rect
                best = distance
            }
        }
        return result
    }

    static func draw(_ lens: LiveLens, in context: CGContext) {
        guard let rect = nearest(lens) else { return }
        let scale = lens.screen.scale
        let center = lens.local.point
        let half = (halfLength * scale).rounded()
        let crop = CGRect(x: center.x.rounded() - half, y: center.y.rounded() - half,
                          width: half * 2, height: half * 2)
        let mark = rect.intersection(crop)
        guard !mark.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: 1 / scale, y: 1 / scale)
        context.translateBy(x: lens.source.point.x - center.x, y: lens.source.point.y - center.y)
        context.setFillColor(NSColor.systemBlue.cgColor)
        context.fill(mark)
    }

    /// Use the very same rule as the desktop. Only its projection on the
    /// rim is blue. No part of the magnified raster is covered.
    static func drawRim(_ lens: LiveLens, aperture: CGRect, cell: CGFloat, in context: CGContext) {
        guard cell > 0, let rect = nearest(lens) else { return }
        let vertical = rect.width < rect.height
        let x = aperture.midX + (rect.midX - lens.local.point.x) * cell
        let y = aperture.midY + (rect.midY - lens.local.point.y) * cell
        let length = min(12, max(1, min(rect.width, rect.height) * cell - 1))
        let margin = 3 + length / 2
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(NSColor.systemBlue.cgColor)
        func mark(_ box: CGRect) {
            context.addPath(CGPath(roundedRect: box, cornerWidth: 1, cornerHeight: 1, transform: nil))
            context.fillPath()
        }
        if vertical, abs(x - aperture.midX) <= aperture.width / 2 - margin {
            for edge in [aperture.minY, aperture.maxY] where abs(y - edge) <= rect.height * cell / 2 {
                mark(CGRect(x: x - length / 2, y: edge == aperture.minY ? edge - 4 : edge + 1,
                            width: length, height: 3))
            }
        } else if !vertical, abs(y - aperture.midY) <= aperture.height / 2 - margin {
            for edge in [aperture.minX, aperture.maxX] where abs(x - edge) <= rect.width * cell / 2 {
                mark(CGRect(x: edge == aperture.minX ? edge - 4 : edge + 1, y: y - length / 2,
                            width: 3, height: length))
            }
        }
    }

    // Follow a coherent change along a boundary. Short changes inside glyphs
    // and isolated noise should not look like rules in a layout.
    private static func scan(_ pixels: PixelPlane, vertical: Bool, across: Range<Int>, along: Range<Int>,
                             minimum: Int, _ visit: (CGRect) -> Void) {
        let step = vertical ? 4 : pixels.bytesPerRow
        let stride = vertical ? pixels.bytesPerRow : 4
        let limit = vertical ? pixels.width : pixels.height
        guard along.count >= minimum, across.upperBound > 1 else { return }
        for n in max(1, across.lowerBound)..<across.upperBound {
            var start = along.lowerBound
            while start <= along.upperBound - minimum {
                let base = n * step + start * stride
                let delta = pixels.contrast(base - step, base)
                guard (1...56).contains(delta) else { start += 1; continue }
                var end = start + 1
                while end < along.upperBound {
                    let i = n * step + end * stride
                    let change = pixels.contrast(i - step, i)
                    guard (1...56).contains(change), abs(change - delta) <= 3, pixels.contrast(i, base) <= 4,
                          pixels.contrast(i - step, base - step) <= 4 else { break }
                    end += 1
                }
                if end - start >= minimum {
                    let i = n * step + ((start + end) / 2) * stride
                    if let width = strokeWidth(pixels, i: i, step: step, n: n, limit: limit) {
                        let rect = vertical ? CGRect(x: n, y: start, width: width, height: end - start)
                                            : CGRect(x: start, y: n, width: end - start, height: width)
                        visit(rect)
                    }
                }
                start = end
            }
        }
    }

    /// Each one-pixel rule creates *two* transitions. Paint its actual cell
    /// once, without tinting the gap between two rules.
    private static func strokeWidth(_ p: PixelPlane, i: Int, step: Int, n: Int, limit: Int) -> Int? {
        // Resolve either a one-pixel hairline or a one-point rule at 2×.
        // The surrounding flat colors help distinguish a gap from a second rim.
        func narrowBand(from offset: Int, direction: Int, available: Int) -> Int? {
            for distance in 1..<min(3, available) {
                if p.contrast(offset, offset + distance * direction * step) != 0 { return distance }
            }
            return nil
        }
        let prior = narrowBand(from: i - step, direction: -1, available: n)
        let next = narrowBand(from: i, direction: 1, available: limit - n)
        // A quantized gradient looks like a set of one-level steps. Reject a
        // weak change when the same channel keeps rising or falling on both sides.
        let delta = p.contrast(i - step, i)
        let before = i - min(n, 9) * step
        let after = i + min(limit - n - 1, 8) * step
        for c in 0..<3 {
            let a = Int(p.bytes[i - step + c]), b = Int(p.bytes[i + c])
            if abs(b - a) == delta {
                let sign = b > a ? 1 : -1
                if (a - Int(p.bytes[before + c])) * sign >= delta,
                   (Int(p.bytes[after + c]) - b) * sign >= delta { return nil }
                break
            }
        }
        // Display dithering can repeat a tiny change across an otherwise flat
        // sidebar. Allow the four transitions of two fine rules, but don't
        // turn a train of one-level steps into separators.
        if delta <= 2 {
            var steps = 0
            for position in max(1, n - 20)...min(limit - 1, n + 20) {
                let index = i + (position - n) * step
                if (1...2).contains(p.contrast(index - step, index)) {
                    steps += 1
                    if steps > 4 { return nil }
                }
            }
        }
        if prior != nil {
            guard next != nil, p.contrast(before, i) != 0, p.contrast(after, i) != 0 else { return nil }
        }
        return next ?? 1
    }
}

extension LiveMeasurement {
    var edgeHintActive: Bool {
        model.live === self && model.showEdgeHint && !isStarting && !passesClicks && popupCountdown == nil
    }

    var edgeLens: LiveLens? {
        guard edgeHintActive, !outside, pointer != nil || adjustedLine != nil else { return nil }
        return lens
    }

    func drawEdgeHint(on screen: LiveScreen, in context: CGContext) {
        if let lens = edgeLens, lens.screen == screen,
           context.boundingBoxOfClipPath.intersects(NearbyEdges.bounds(for: lens)) {
            NearbyEdges.draw(lens, in: context)
        }
    }
}
