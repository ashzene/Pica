import CoreGraphics

/// A visual aid on the live panel. Only the small patch already sampled for
/// the loupe is inspected, even when the lens points into a full frozen frame.
@MainActor
enum NearbyEdges {
    private static func radius(on screen: LiveScreen) -> CGFloat { min(42 * screen.scale, 80) }

    static func bounds(for lens: LiveLens) -> CGRect {
        let s = lens.screen.scale
        let r = radius(on: lens.screen) / s + 2
        return CGRect(x: lens.source.point.x / s - r, y: lens.source.point.y / s - r, width: r * 2, height: r * 2)
    }

    private static let gradients: [CGGradient] = [
        (0.0, 0.26, 0.35), (0.40, 1.0, 0.87), (0.61, 0.36, 1.0), (0.72, 0.53, 1.0)
    ].map { r, g, b in
        CGGradient(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                   colorComponents: [r,g,b,0.98, r,g,b,0.94, r,g,b,0],
                   locations: [0,0.55,1], count: 3)!
    }

    private static func enumerate(_ lens: LiveLens, within aperture: CGSize? = nil, _ visit: (CGRect, Int) -> Void) {
        let r = radius(on: lens.screen)
        let center = lens.local.point
        let patch = CGRect(origin: center, size: .zero).insetBy(dx: -r, dy: -r).integral
            .intersection(CGRect(origin: .zero, size: lens.raster.size))
        guard !patch.isEmpty else { return }
        let x = Int(patch.minX)..<Int(patch.maxX)
        let y = Int(patch.minY)..<Int(patch.maxY)
        let minimum = Int(ceil(10 * lens.screen.scale))
        func visible(_ range: Range<Int>, at value: CGFloat, extent: CGFloat?) -> Range<Int> {
            guard let extent else { return range }
            let half = extent / 2 + 2
            return range.clamped(to: Int(floor(value - half))..<Int(ceil(value + half)))
        }
        lens.raster.withPixels { pixels in
            scan(pixels, vertical: true, across: visible(x, at: center.x, extent: aperture?.width),
                 along: y, minimum: minimum, visit)
            scan(pixels, vertical: false, across: visible(y, at: center.y, extent: aperture?.height),
                 along: x, minimum: minimum, visit)
        }
    }

    static func draw(_ lens: LiveLens, in context: CGContext) {
        let r = radius(on: lens.screen)
        let center = lens.local.point
        let paths = gradients.map { _ in CGMutablePath() }
        enumerate(lens) { rect, ink in paths[ink].addRect(rect) }
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: 1 / lens.screen.scale, y: 1 / lens.screen.scale)
        context.translateBy(x: lens.source.point.x - center.x, y: lens.source.point.y - center.y)
        for (path, gradient) in zip(paths, gradients) where !path.isEmpty {
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                      endCenter: center, endRadius: r, options: [])
            context.restoreGState()
        }
    }

    /// Project a rule onto the dark rim only where it meets the magnified
    /// area. A one-pixel separation remains visible at the chosen loupe power.
    static func drawRim(_ lens: LiveLens, aperture: CGRect, cell: CGFloat, in context: CGContext) {
        let size = CGSize(width: aperture.width / cell, height: aperture.height / cell)
        let center = lens.local.point
        context.saveGState()
        defer { context.restoreGState() }
        enumerate(lens, within: size) { rect, ink in
            let vertical = rect.width < rect.height
            let x = aperture.midX + (rect.midX - center.x) * cell
            let y = aperture.midY + (rect.midY - center.y) * cell
            let length = min(12, max(1, min(rect.width, rect.height) * cell - 1))
            let margin = 3 + length / 2
            context.setFillColor(ink < 2 ? CGColor(srgbRed: 0.40, green: 1, blue: 0.87, alpha: 1) :
                                     CGColor(srgbRed: 0.78, green: 0.62, blue: 1, alpha: 1))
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
    }

    // Follow a coherent change along a boundary. Short changes inside glyphs
    // and isolated noise should not look like rules in a layout.
    private static func scan(_ pixels: PixelPlane, vertical: Bool, across: Range<Int>, along: Range<Int>,
                             minimum: Int, _ visit: (CGRect, Int) -> Void) {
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
                    if let style = stroke(pixels, i: i, step: step, n: n, limit: limit) {
                        let rect = vertical ? CGRect(x: n, y: start, width: style.width, height: end - start)
                                            : CGRect(x: start, y: n, width: end - start, height: style.width)
                        visit(rect, style.ink)
                    }
                }
                start = end
            }
        }
    }

    /// Each one-pixel rule creates *two* transitions. Paint its actual cell
    /// once, without tinting the gap between two rules. An adjacent inner rim
    /// gets a second hue so that both thin strokes remain distinguishable.
    private static func stroke(_ p: PixelPlane, i: Int, step: Int, n: Int, limit: Int) -> (ink: Int, width: Int)? {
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
        var second = false
        if prior != nil {
            guard next != nil, p.contrast(before, i) != 0, p.contrast(after, i) != 0 else { return nil }
            second = p.contrast(before, i - step) != 0 && p.contrast(after, i - step) != 0
        }
        let luma = Int(p.bytes[i]) * 3 + Int(p.bytes[i + 1]) * 6 + Int(p.bytes[i + 2])
        return ((second ? 2 : 0) + (luma < 1400 ? 1 : 0), next ?? 1)
    }
}
