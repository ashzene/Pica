import Foundation

/// Source pixels ↔ view points. A view resize or pinch only changes this transform.
struct Viewport: Equatable {
    var size: CGSize
    var bounds: CGRect
    var scale: CGFloat
    var origin: CGPoint

    static func fitted(_ size: CGSize, inside rect: CGRect, displayScale: CGFloat) -> Self {
        let fit = min(rect.width / size.width, rect.height / size.height)
        let scale = max(fit, 0.00001)
        let x = ((rect.midX - size.width * scale / 2) * displayScale).rounded() / displayScale
        let y = ((rect.midY - size.height * scale / 2) * displayScale).rounded() / displayScale
        return Self(size: size, bounds: rect, scale: scale, origin: CGPoint(x: x, y: y))
    }

    /// The lens uses screen pixels per image pixel, never the source's
    /// points-per-inch estimate. Center short spans, follow the chosen end
    /// of long ones and align the image origin to a backing pixel.
    static func magnified(_ size: CGSize, inside rect: CGRect, displayScale: CGFloat,
                          power: CGFloat, line: Segment, active: Segment.End, focus: CGPoint? = nil) -> Self {
        let scale = power / displayScale
        let fits = abs(line.dx) * scale <= rect.width - 24 && abs(line.dy) * scale <= rect.height - 24
        let at = focus ?? (fits ? line.midpoint : line[active])
        let x = ((rect.midX - at.x * scale) * displayScale).rounded() / displayScale
        let y = ((rect.midY - at.y * scale) * displayScale).rounded() / displayScale
        return Self(size: size, bounds: rect, scale: scale, origin: CGPoint(x: x, y: y))
    }

    var imageRect: CGRect { CGRect(origin: origin, size: CGSize(width: size.width * scale, height: size.height * scale)) }

    func view(_ pixel: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + pixel.x * scale, y: origin.y + pixel.y * scale)
    }

    func source(_ location: CGPoint) -> CGPoint {
        CGPoint(x: (location.x - origin.x) / scale, y: (location.y - origin.y) / scale)
    }

    mutating func zoom(to requested: CGFloat, at location: CGPoint) {
        let anchor = source(location)
        let fit = min(bounds.width / size.width, bounds.height / size.height)
        scale = min(max(64, fit), max(min(0.025, fit), requested))
        origin = CGPoint(x: location.x - anchor.x * scale, y: location.y - anchor.y * scale)
        contain()
    }

    mutating func pan(dx: CGFloat, dy: CGFloat) {
        origin.x += dx
        origin.y += dy
        contain()
    }

    mutating func contain() {
        // Keep a strip of the image reachable even after a long momentum scroll.
        let gap = min(48, bounds.width / 3, bounds.height / 3)
        let w = imageRect.width
        let h = imageRect.height
        origin.x = min(bounds.maxX - min(w, gap), max(bounds.minX + min(w, gap) - w, origin.x))
        origin.y = min(bounds.maxY - min(h, gap), max(bounds.minY + min(h, gap) - h, origin.y))
    }
}
