import AppKit

private extension Segment {
    /// Separating axes for a line segment and an axis-aligned rectangle.
    /// Both endpoints may be outside the box while the line crosses it.
    func crosses(_ box: CGRect) -> Bool {
        let mid = midpoint, x = abs(dx), y = abs(dy)
        guard abs(mid.x - box.midX) * 2 <= x + box.width,
              abs(mid.y - box.midY) * 2 <= y + box.height else { return false }
        let cross = dx * (mid.y - box.midY) - dy * (mid.x - box.midX)
        return 2 * abs(cross) <= x * box.height + y * box.width
    }
}

@MainActor
enum Ink {
    static let blue = NSColor(srgbRed: 0.01, green: 0.395, blue: 0.89, alpha: 1)
    static let orange = NSColor(srgbRed: 0.75, green: 0.29, blue: 0.015, alpha: 1)
    static let graphite = NSColor(srgbRed: 0.12, green: 0.15, blue: 0.20, alpha: 0.92)
    static let halo = NSColor.white.withAlphaComponent(0.93)
    static let guide = NSColor(srgbRed: 0, green: 0.52, blue: 0.92, alpha: 1)

    static func path(_ start: CGPoint, _ end: CGPoint, _ color: NSColor, width: CGFloat,
                     dash: [CGFloat] = []) {
        let line = NSBezierPath()
        line.move(to: start)
        line.line(to: end)
        line.lineWidth = width
        if !dash.isEmpty { line.setLineDash(dash, count: dash.count, phase: 0) }
        color.setStroke()
        line.stroke()
    }

    static func disk(_ center: CGPoint, radius: CGFloat, fill: NSColor, stroke: NSColor, width: CGFloat) {
        let mark = NSBezierPath(ovalIn: CGRect(x: center.x - radius, y: center.y - radius,
                                               width: 2 * radius, height: 2 * radius))
        fill.setFill()
        mark.fill()
        stroke.setStroke()
        mark.lineWidth = width
        mark.stroke()
    }

    static func text(_ string: String, font: NSFont, color: NSColor) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
    }

    // Many labels share a shape. Reuse just the solid background and its
    // blurred shadow. Captured pixels, text and coordinates never enter it.
    private static let backgrounds: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 4 * 1024 * 1024
        cache.countLimit = 96
        return cache
    }()

    private static func paintBackground(_ rect: CGRect, fill: NSColor) {
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowOffset = CGSize(width: 0, height: -1)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.19)
        shadow.shadowBlurRadius = 3
        shadow.set()
        let pill = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        fill.setFill()
        pill.fill()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func background(_ rect: CGRect, fill: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let transform = context.ctm
        let scale = transform.a
        guard (scale == 1 || scale == 2), transform.d == -scale, transform.b == 0, transform.c == 0,
              transform.tx == transform.tx.rounded(), transform.ty == transform.ty.rounded(),
              rect == rect.integral, rect.width <= 512, rect.height <= 48,
              let tone = [blue, orange, graphite].firstIndex(of: fill) else {
            paintBackground(rect, fill: fill)
            return
        }
        let box = rect.insetBy(dx: -8, dy: -8)
        let width = Int(box.width * scale), height = Int(box.height * scale)
        let key = "\(tone).\(width).\(height).\(Int(scale))" as NSString
        let image: CGImage
        if let saved = backgrounds.object(forKey: key) {
            image = saved
        } else {
            guard let raster = try? Raster(width: width, height: height, render: { buffer in
                buffer.translateBy(x: 0, y: CGFloat(height))
                buffer.scaleBy(x: scale, y: -scale)
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: buffer, flipped: true)
                paintBackground(CGRect(origin: CGPoint(x: 8, y: 8), size: rect.size), fill: fill)
            }) else {
                paintBackground(rect, fill: fill)
                return
            }
            image = raster.image
            backgrounds.setObject(image, forKey: key, cost: height * width * 4)
        }
        context.saveGState()
        context.translateBy(x: box.minX, y: box.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(origin: .zero, size: box.size))
        context.restoreGState()
    }

    static func chip(_ label: NSAttributedString, rect: CGRect, fill: NSColor) {
        background(rect, fill: fill)
        let size = label.size()
        label.draw(at: CGPoint(x: (rect.midX - size.width / 2).rounded(), y: (rect.midY - size.height / 2).rounded()))
    }
}

/// A callout only collides with items that share a vertical range with it.
/// Keep the exact segment and rectangle tests, but skip unrelated rows.
struct CalloutRows {
    private let origin: CGFloat
    private let scale: CGFloat
    private var rows: [[Int]]

    init(bounds: CGRect) {
        let count = Int(min(64, max(1, bounds.height / 48)))
        origin = bounds.minY
        scale = CGFloat(count) / max(1, bounds.height)
        rows = Array(repeating: [], count: count)
    }

    private func row(_ y: CGFloat) -> Int {
        Int(min(CGFloat(rows.count - 1), max(0, (y - origin) * scale)))
    }

    mutating func add(_ index: Int, from a: CGFloat, to b: CGFloat) {
        for i in row(min(a, b))...row(max(a, b)) { rows[i].append(index) }
    }

    func contains(from a: CGFloat, to b: CGFloat, matching test: (Int) -> Bool) -> Bool {
        for i in row(min(a, b))...row(max(a, b)) {
            if rows[i].contains(where: test) { return true }
        }
        return false
    }
}

/// Places callouts in view space, leaving the measured edge visible. Size of the
/// callout is independent of line length and remains legible at fit-to-window zoom.
@MainActor
struct Annotations {
    /// Bound the size of exported text and ticks independently of the
    /// calibration stored in the PNG and editable measurement set.
    static func exportScale(for pixelsPerPoint: CGFloat) -> CGFloat {
        min(3, max(1, pixelsPerPoint))
    }

    var viewport: Viewport
    var bounds: CGRect
    var raster: Raster? = nil
    private(set) var occupied: [CGRect] = []
    var labelFontSize: CGFloat = 11.5
    var alignCallouts = false
    private(set) var protectedStrokes = [Segment]()
    var lastCallout: (line: Segment, rect: CGRect)?
    private(set) var strokeRows: CalloutRows?
    private(set) var boxRows: CalloutRows?

    mutating func protect(_ readings: [Reading]) {
        protectedStrokes.removeAll(keepingCapacity: true)
        strokeRows = readings.count >= 24 ? CalloutRows(bounds: bounds) : nil
        boxRows = strokeRows
        if boxRows != nil {
            for (i, rect) in occupied.enumerated() { boxRows?.add(i, from: rect.minY, to: rect.maxY) }
        }
        for reading in readings {
            protectStroke(Segment(start: viewport.view(reading.line.start), end: viewport.view(reading.line.end)))
        }
    }

    mutating func protectStroke(_ line: Segment) {
        strokeRows?.add(protectedStrokes.count, from: line.start.y, to: line.end.y)
        protectedStrokes.append(line)
    }

    mutating func reserve(_ rect: CGRect) {
        boxRows?.add(occupied.count, from: rect.minY, to: rect.maxY)
        occupied.append(rect)
    }

    /// Place this last. It must never move a length, cover a handle, or
    /// become another clickable measurement. Keep the loupe clear of it.
    mutating func angle(_ mark: AngleMark?, model: RulerModel) {
        guard model.showLabels, let mark else { return }
        let center = viewport.view(mark.vertex)
        // Endpoints lie on pixel boundaries, including the right and bottom
        // edges. Division for the bounds and multiplication for the vertex
        // may round one representable value apart.
        guard center.x >= bounds.minX, center.x <= bounds.maxX.nextUp,
              center.y >= bounds.minY, center.y <= bounds.maxY.nextUp else { return }
        // Move a very narrow arc a little farther from the vertex so its
        // endpoints can separate. Never extend either measured stroke.
        let preferred = mark.sweep == 0 ? 0 : min(52, max(26, 3 / abs(mark.sweep)))
        let maximum = min(preferred, mark.extent * viewport.scale * 0.55)
        let mid = mark.start + mark.sweep / 2
        let dx = cos(mid), dy = sin(mid)
        func point(_ distance: CGFloat) -> CGPoint {
            CGPoint(x: center.x + distance * dx, y: center.y + distance * dy)
        }

        let label = Ink.text(model.angleText(mark),
                             font: .monospacedDigitSystemFont(ofSize: labelFontSize, weight: .semibold), color: .white)
        let size = CGSize(width: ceil(label.size().width) + 14, height: max(22, ceil(labelFontSize + 10)))
        // A short leg can put its length in the outer part of the sector.
        // Shrink the arc toward the joint before falling back to text alone.
        var radius = maximum
        var arc: CGPath?
        var horizontal: Segment?
        // A horizontal guide needs one full dash and a gap beyond the handle.
        let minimumRadius: CGFloat = mark.isInclination ? 14 : 7
        while radius >= minimumRadius, radius * abs(mark.sweep) >= 2 {
            let path = CGMutablePath()
            path.addArc(center: center, radius: radius, startAngle: mark.start,
                        endAngle: mark.start + mark.sweep, clockwise: mark.sweep < 0)
            var area = path.boundingBoxOfPath.insetBy(dx: -2, dy: -2)
            var ray: Segment?
            if mark.isInclination {
                // Leave the endpoint grip untouched. The dashed ray is ink
                // only, never an extra reading or a target for snapping.
                let side = cos(mark.start)
                let a = CGPoint(x: center.x + 7 * side, y: center.y)
                let b = CGPoint(x: center.x + (radius + 6) * side, y: center.y)
                ray = Segment(start: a, end: b)
                area = area.union(CGRect(x: min(a.x, b.x), y: a.y - 2, width: abs(a.x - b.x), height: 4))
            }
            if bounds.contains(area), !occupiedByLabel(area) {
                arc = path
                horizontal = ray
                reserve(area)
                break
            }
            radius *= 0.75
        }

        // A wide, short number can fit closer to the arc just off the
        // bisector. If the wedge is too narrow, stay beside the joint.
        var slot: CGRect?
        let distance = radius + 8 + (size.width * abs(dx) + size.height * abs(dy)) / 2
        let shifts: [CGFloat] = abs(mark.sweep) < .pi / 8 ? [0] : [0, 4, -4, 8, -8]
        search: for offset: CGFloat in [0, 7, 14, 21, 28, 35, 42] {
            let p = point(distance + offset)
            for shift in shifts {
                let origin = CGPoint(x: (p.x - shift * dy - size.width / 2).rounded(),
                                     y: (p.y + shift * dx - size.height / 2).rounded())
                let rect = CGRect(origin: origin, size: size)
                if available(rect) { slot = rect; break search }
            }
        }
        // A length can block the entire wedge. Try the end of its dashed
        // reference before searching across the vertex on the opposite side.
        if slot == nil, let horizontal {
            let x = horizontal.end.x + cos(mark.start) * (9 + size.width / 2)
            let rect = CGRect(x: (x - size.width / 2).rounded(), y: (center.y - size.height / 2).rounded(),
                              width: size.width, height: size.height)
            if available(rect) { slot = rect }
        }
        let fallback = abs(mark.sweep) >= .pi / 2 ? point(distance) : center
        guard let rect = slot ?? nearbySlot(for: size, at: fallback) else { return }
        if let horizontal {
            Ink.path(horizontal.start, horizontal.end, Ink.halo, width: 3, dash: [4, 3])
            Ink.path(horizontal.start, horizontal.end, Ink.blue, width: 1.25, dash: [4, 3])
        }
        if let arc, let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            context.setLineCap(.round)
            for (color, width) in [(Ink.halo, CGFloat(3.5)), (Ink.blue, 1.75)] {
                context.addPath(arc)
                context.setStrokeColor(color.cgColor)
                context.setLineWidth(width)
                context.strokePath()
            }
            context.restoreGState()
        }
        reserve(rect.insetBy(dx: -3, dy: -2))
        Ink.chip(label, rect: rect, fill: Ink.blue)
    }

    private func collides(with box: CGRect, excluding line: Segment? = nil) -> Bool {
        func hit(_ stroke: Segment) -> Bool { stroke != line && stroke.crosses(box) }
        guard let strokeRows else { return protectedStrokes.contains(where: hit) }
        return strokeRows.contains(from: box.minY, to: box.maxY) { hit(protectedStrokes[$0]) }
    }

    private func occupiedByLabel(_ rect: CGRect) -> Bool {
        guard let boxRows else { return occupied.contains { $0.intersects(rect) } }
        return boxRows.contains(from: rect.minY, to: rect.maxY) { occupied[$0].intersects(rect) }
    }

    mutating func line(_ segment: Segment, tag: String, caption: String?, color: NSColor,
                       active: Segment.End? = nil, hint: Bool = false, handles: Bool = true) {
        let a = viewport.view(segment.start)
        let b = viewport.view(segment.end)
        let dx = b.x - a.x
        let dy = b.y - a.y
        let d = hypot(dx, dy)
        guard d > 0 else { return }
        let normal = CGPoint(x: -dy / d, y: dx / d)
        if !CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(dx), height: abs(dy))
            .insetBy(dx: -8, dy: -8).intersects(bounds) { return }

        let dash: [CGFloat] = hint ? [3, 3] : []
        Ink.path(a, b, Ink.halo, width: 3, dash: dash)
        Ink.path(a, b, color, width: active == nil ? 1.5 : 2, dash: dash)
        for (point, end) in [(a, Segment.End.start), (b, Segment.End.end)] {
            let p0 = CGPoint(x: point.x - normal.x * 6, y: point.y - normal.y * 6)
            let p1 = CGPoint(x: point.x + normal.x * 6, y: point.y + normal.y * 6)
            Ink.path(p0, p1, Ink.halo, width: 3.5)
            Ink.path(p0, p1, color, width: 1.5)
            if handles && d > 10 && (active != nil || hint) {
                Ink.disk(point, radius: 3.25, fill: active == end ? color : .white,
                         stroke: active == end ? .white : color, width: 1.5)
            }
        }
        guard let caption else { return }
        let line = Segment(start: a, end: b)
        guard let (label, rect) = callout(tag: tag, caption: caption, line: line, normal: normal) else { return }
        if alignCallouts { lastCallout = (line, rect) }
        let link = leader(from: line, to: rect)
        if link.length > 5, link.length < 60, !blocked(link, from: line) {
            Ink.path(link.start, link.end, color.withAlphaComponent(0.85), width: 1, dash: hint ? [2, 2] : [])
            if !protectedStrokes.isEmpty { protectStroke(link) }
        }
        reserve(rect.insetBy(dx: -3, dy: -2))
        Ink.chip(label, rect: rect, fill: color)
    }

    private func leader(from line: Segment, to rect: CGRect) -> Segment {
        let mid = line.midpoint
        let point = CGPoint(x: max(rect.minX, min(rect.maxX, mid.x)), y: max(rect.minY, min(rect.maxY, mid.y)))
        // A label continuing the measured axis connects at the nearer end.
        if (line.dy == 0 && point.y == mid.y) || (line.dx == 0 && point.x == mid.x) {
            let a = line.start, b = line.end
            return Segment(start: a.distance(to: point) < b.distance(to: point) ? a : b, end: point)
        }
        return Segment(start: mid, end: point)
    }

    private func blocked(_ link: Segment, from line: Segment) -> Bool {
        if let boxRows {
            if boxRows.contains(from: link.start.y, to: link.end.y, matching: { link.crosses(occupied[$0]) }) { return true }
        } else if occupied.contains(where: link.crosses) { return true }
        // A leader passing through a second measurement looks attached to it.
        let area = CGRect(x: min(link.start.x, link.end.x), y: min(link.start.y, link.end.y),
                          width: abs(link.dx), height: abs(link.dy)).insetBy(dx: -1, dy: -1)
        return collides(with: area, excluding: line)
    }

    private func callout(tag: String, caption: String, line: Segment, normal: CGPoint) -> (NSAttributedString, CGRect)? {
        let full = tag.isEmpty ? caption : tag + "  " + caption
        let choices = alignCallouts && !tag.isEmpty ? [full, tag] : [full]
        for text in choices {
            let label = Ink.text(text, font: .monospacedDigitSystemFont(ofSize: labelFontSize, weight: .semibold),
                                 color: .white)
            let size = CGSize(width: ceil(label.size().width) + 15, height: max(22, ceil(labelFontSize + 10)))
            if alignCallouts && (size.width + 10 > bounds.width || size.height + 10 > bounds.height) { continue }
            let rect = aligned(size, for: line) ?? place(size, around: line.midpoint, normal: normal, line: line)
            if !alignCallouts || available(rect) { return (label, rect) }
            if let next = nearbySlot(for: size, at: line.midpoint) { return (label, next) }
        }
        // A tiny window might not even fit the tag. Its stroke still works,
        // and the complete result remains available in the meter and inspector.
        return nil
    }

    /// Include the padding of every click target. Reject a stroke
    /// crossing a label even when both endpoints are outside the rectangle.
    private func available(_ rect: CGRect) -> Bool {
        let hit = rect.insetBy(dx: -3, dy: -2)
        guard bounds.contains(hit), !occupiedByLabel(hit) else { return false }
        let box = rect.insetBy(dx: -6, dy: -6)
        return !collides(with: box)
    }

    /// Search a bounded set of adjacent rows and columns for dense groups.
    /// If the full reading cannot fit, callout tries the line's short tag.
    private func nearbySlot(for size: CGSize, at point: CGPoint) -> CGRect? {
        let area = bounds.insetBy(dx: 5, dy: 5)
        let x = size.width / 2, y = size.height / 2
        let offsets: [CGFloat] = [0, x + 22, -x - 22, size.width + 26, -size.width - 26]
        var best: CGRect?
        var distance = CGFloat.infinity
        for row in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6] {
            for offset in offsets {
                let origin = CGPoint(x: min(area.maxX - size.width, max(area.minX, (point.x + offset - x).rounded())),
                                     y: min(area.maxY - size.height, max(area.minY,
                                         (point.y + CGFloat(row) * (size.height + 5) - y).rounded())))
                let rect = CGRect(origin: origin, size: size)
                let dx = max(0, abs(point.x - rect.midX) - x)
                let dy = max(0, abs(point.y - rect.midY) - y)
                let cost = hypot(dx, dy)
                if cost < distance && available(rect) {
                    best = rect
                    distance = cost
                }
            }
        }
        return best
    }

    /// Keep a column of short inset measurements easy to scan. Only carry
    /// forward a side placement when the new label and both endpoints fit.
    private func aligned(_ size: CGSize, for line: Segment) -> CGRect? {
        guard let prior = lastCallout else { return nil }
        let p = line.midpoint, q = prior.line.midpoint, box = prior.rect
        let rect: CGRect
        if line.dy == 0, prior.line.dy == 0, abs(p.x - q.x) < 10, abs(box.midY - q.y) <= 1 {
            let x = box.maxX < q.x ? box.maxX - size.width : box.minX
            rect = CGRect(x: x, y: (p.y - size.height / 2).rounded(), width: size.width, height: size.height)
        } else if line.dx == 0, prior.line.dx == 0, abs(p.y - q.y) < 10, abs(box.midX - q.x) <= 1 {
            let y = box.maxY < q.y ? box.maxY - size.height : box.minY
            rect = CGRect(x: (p.x - size.width / 2).rounded(), y: y, width: size.width, height: size.height)
        } else { return nil }
        let avoid = rect.insetBy(dx: -5, dy: -5)
        guard bounds.contains(avoid), !avoid.contains(line.start), !avoid.contains(line.end), !avoid.contains(p),
              !occupiedByLabel(rect) else { return nil }
        return available(rect) ? rect : nil
    }

    func place(_ size: CGSize, around middle: CGPoint, normal: CGPoint, line: Segment) -> CGRect {
        let safe = bounds.insetBy(dx: 5, dy: 5)
        let horizontal = abs(normal.y) >= abs(normal.x)
        let offsets: [CGPoint] = horizontal
            ? [CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1), CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 0)]
            : [CGPoint(x: 1, y: 0), CGPoint(x: -1, y: 0), CGPoint(x: 0, y: -1), CGPoint(x: 0, y: 1)]
        var best = CGRect(origin: middle, size: size)
        var lowest = CGFloat.infinity
        for gap: CGFloat in [7, 17, 32, 54] {
            for (i, offset) in offsets.enumerated() {
                var cost = gap * 0.55 + CGFloat(i) * 1.2 + (i >= 2 ? 12 : 0)
                // All remaining costs are nonnegative. Once a nearby
                // placement wins, skip the more distant collision tests.
                guard cost < lowest else { continue }
                let x = middle.x + offset.x * (size.width / 2 + gap) - size.width / 2
                let y = middle.y + offset.y * (size.height / 2 + gap) - size.height / 2
                let origin = CGPoint(x: min(safe.maxX - size.width, max(safe.minX, x.rounded())),
                                     y: min(safe.maxY - size.height, max(safe.minY, y.rounded())))
                let candidate = CGRect(origin: origin, size: size)
                if alignCallouts ? !available(candidate) : occupiedByLabel(candidate) {
                    cost += 1800
                }
                guard cost < lowest else { continue }
                if line.distance(to: CGPoint(x: candidate.midX, y: candidate.midY)) < 5
                    || candidate.insetBy(dx: -3, dy: -3).contains(middle)
                    || candidate.insetBy(dx: -4, dy: -4).contains(line.start)
                    || candidate.insetBy(dx: -4, dy: -4).contains(line.end) { cost += 1000 }
                guard cost < lowest else { continue }
                // Prefer an unobstructed connection before considering
                // texture. On a crowded canvas the number can stand alone.
                if blocked(leader(from: line, to: candidate), from: line) { cost += 120 }
                guard cost < lowest else { continue }
                // Prefer quiet areas over letters, button outlines or other detailed pixels.
                cost += clutter(inside: candidate.insetBy(dx: -4, dy: -4))
                if cost < lowest { best = candidate; lowest = cost }
                if lowest < 4 { return best }
            }
        }
        return best
    }

    private func clutter(inside rect: CGRect) -> CGFloat {
        guard let raster else { return 0 }
        let origin = viewport.source(rect.origin)
        let dx = rect.width / 16 / viewport.scale
        let dy = rect.height / 7 / viewport.scale
        return raster.withPixels { plane in
            // A soft lighting gradient is a better label background than a
            // single glyph or control edge surrounded by uniform pixels.
            func cost(_ a: Int, _ b: Int) -> Int {
                let contrast = plane.contrast(a, b)
                return max(0, min(160, contrast) - 18)
            }
            var total = 0
            var previous = [Int](repeating: -1, count: 17)
            for row in 0...7 {
                let y = Int(floor(origin.y + CGFloat(row) * dy))
                guard (0..<plane.height).contains(y) else { continue }
                var left = -1
                for column in 0...16 {
                    let x = Int(floor(origin.x + CGFloat(column) * dx))
                    guard (0..<plane.width).contains(x) else { continue }
                    let index = (y * plane.width + x) * 4
                    if left >= 0 { total += cost(left, index) }
                    if previous[column] >= 0 { total += cost(previous[column], index) }
                    previous[column] = index
                    left = index
                }
            }
            return CGFloat(total) / 60
        }
    }
}

extension RulerCanvas {
    private var visibleArea: CGRect {
        hasRulers ? CGRect(x: 21, y: 21, width: max(0, bounds.width - 21), height: max(0, bounds.height - 21)) : bounds
    }

    func drawMarks(in v: Viewport, recordLabel: (CGRect, Int) -> Void = { _, _ in }) -> [CGRect] {
        let safe = visibleArea
        if v.scale >= 9 || (compact && v.scale * (window?.backingScaleFactor ?? 2) >= 4) {
            drawCellGrid(v, in: safe)
        }
        let visible = board.visible
        var pen = Annotations(viewport: v, bounds: safe, raster: visible.count <= 100 ? picture.raster : nil,
                              alignCallouts: !compact)
        if model.showLabels && !compact { pen.protect(visible.filter { $0.id != editing?.id }) }
        if !controlFrame.isEmpty { pen.reserve(controlFrame.insetBy(dx: -6, dy: -6)) }
        func drawLine(_ line: Reading, selected: Bool) {
            let isBase = board.journal.fixedID == line.id
            let emphasized = selected || board.highlightedID == line.id
            let color = isBase ? Ink.orange : (emphasized ? Ink.blue : Ink.graphite)
            let count = pen.occupied.count
            pen.line(line.line, tag: line.tag + (isBase ? " · " + model.text("Ref") : ""),
                     caption: model.showLabels && !compact ? model.caption(board.length(line, in: model.unit)) : nil,
                     color: color, active: selected && draft == nil ? board.activeEnd : nil, handles: selected)
            // Only drawn length labels are actionable. Angles and the
            // floating controls also reserve space but never select a line.
            if pen.occupied.count > count, let box = pen.occupied.last { recordLabel(box, line.id) }
        }
        let selection = board.selected
        if let selection, selection.id != editing?.id { drawLine(selection, selected: true) }
        for line in visible.reversed() where line.id != selection?.id && line.id != editing?.id {
            drawLine(line, selected: false)
        }
        if !compact, draft == nil, editing == nil, !gapHeld {
            pen.angle(AngleMark(in: visible, activeID: board.highlightedID ?? selection?.id,
                                fixedID: board.journal.fixedID), model: model)
        }
        if !compact && model.isPractice && model.showingTips && !gapHeld && draft == nil && board.journal.readings.count == 1 {
            let pair = model.studyPair
            if pair.0 != nil && pair.1 == nil {
                pen.line(SpacingStudy.measure(1, on: picture.raster), tag: "",
                         caption: model.showLabels ? model.text("Drag here") : nil,
                         color: Ink.orange, hint: true)
            }
        }
        if hasRulers { drawRulers(v) }
        return pen.occupied
    }

    func drawScene(in v: Viewport) {
        let safe = visibleArea
        var pen = Annotations(viewport: v, bounds: safe, raster: picture.raster,
                              occupied: markings.labels, alignCallouts: !compact)
        if hasRulers, let target {
            let p = v.view(target.point)
            Ink.path(CGPoint(x: p.x, y: 0), CGPoint(x: p.x, y: 21), Ink.blue, width: 1)
            Ink.path(CGPoint(x: 0, y: p.y), CGPoint(x: 21, y: p.y), Ink.blue, width: 1)
        }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSBezierPath(rect: safe).addClip()
        if let draft = previewGap?.line ?? draft, draft.length > 0 {
            if !compact { pen.protect(board.visible.filter { $0.id != editing?.id }) }
            let id = editing?.id ?? board.journal.nextID
            let line = Reading(id: id, source: picture.id, line: draft)
            var caption = model.lengthText(line)
            if let delta = board.comparison(line, in: model.unit) {
                caption += "   Δ " + model.differenceText(delta.difference, for: line, includeUnit: false)
            }
            if let gap {
                let direction = model.text(gap.horizontal ? "Horizontal gap" : "Vertical gap")
                pen.line(draft, tag: "", caption: compact ? nil : direction + "   " + caption, color: Ink.orange, hint: true)
            } else {
                pen.line(draft, tag: Readout.tag(id), caption: compact ? nil : caption, color: Ink.blue, active: editing?.end ?? .end)
            }
            if !compact, model.showLabels {
                var lines = board.visible
                if let index = lines.firstIndex(where: { $0.id == id }) { lines[index] = line }
                else { lines.append(line) }
                pen.protectStroke(Segment(start: v.view(draft.start), end: v.view(draft.end)))
                pen.angle(AngleMark(in: lines, activeID: id, fixedID: board.journal.fixedID), model: model)
            }
        }
        if let target, !spaceDown {
            let at = v.view(target.point)
            if safe.insetBy(dx: -2, dy: -2).contains(at) {
                if let guide = target.midpoint {
                    drawMidpoint(guide, through: target.point, in: v)
                } else {
                    drawReticle(at: at, hit: target)
                }
                if compact { return }
                if model.loupe && !(fullScreen && model.meter.compact) { drawLoupe(v, hit: target, avoiding: pen.occupied, in: safe) }
                else if target.midpoint != nil || (gapHeld && gap == nil) {
                    let text = model.text(target.midpoint == nil ? "No edge pair" : "Midpoint")
                    let label = Ink.text(text, font: .systemFont(ofSize: 11, weight: .medium), color: .white)
                    let frame = LoupePlacement.frame(near: at, size: CGSize(width: ceil(label.size().width) + 16, height: 21),
                                                     avoiding: pen.occupied, inside: safe)
                    Ink.chip(label, rect: frame, fill: target.midpoint == nil ? Ink.graphite : Ink.orange)
                }
            }
        }
    }

    private func drawMidpoint(_ guide: MidpointGuide, through point: CGPoint, in v: Viewport) {
        let span = guide.ends(through: point)
        let a = v.view(span.start), b = v.view(span.end)
        let x: CGFloat = guide.axis == .vertical ? 7 : 0
        let y: CGFloat = guide.axis == .vertical ? 0 : 7
        for (color, width) in [(Ink.halo, CGFloat(2.5)), (Ink.orange, 1)] {
            Ink.path(a, b, color, width: width, dash: [3, 3])
            for end in [a, b] {
                Ink.path(CGPoint(x: end.x - x, y: end.y - y), CGPoint(x: end.x + x, y: end.y + y),
                         color, width: width)
            }
        }
        let p = v.view(point)
        let diamond = NSBezierPath()
        diamond.move(to: CGPoint(x: p.x - 5, y: p.y))
        diamond.line(to: CGPoint(x: p.x, y: p.y - 5))
        diamond.line(to: CGPoint(x: p.x + 5, y: p.y))
        diamond.line(to: CGPoint(x: p.x, y: p.y + 5))
        diamond.close()
        Ink.orange.setFill()
        diamond.fill()
        Ink.halo.setStroke()
        diamond.lineWidth = 1.35
        diamond.stroke()
    }

    private func drawReticle(at p: CGPoint, hit: SnapResult) {
        if hit.hasEdge || hit.alignment != nil {
            let color = hit.hasEdge ? Ink.orange : Ink.blue
            for vertical in [true, false] {
                guard vertical ? (hit.verticalEdge || hit.alignment == .vertical)
                        : (hit.horizontalEdge || hit.alignment == .horizontal) else { continue }
                let a = CGPoint(x: p.x - (vertical ? 0 : 27), y: p.y - (vertical ? 27 : 0))
                let b = CGPoint(x: p.x + (vertical ? 0 : 27), y: p.y + (vertical ? 27 : 0))
                Ink.path(a, b, Ink.halo, width: 2.5)
                Ink.path(a, b, color, width: 1)
            }
        }
        Ink.disk(p, radius: 2.5, fill: hit.hasEdge ? Ink.orange : Ink.blue, stroke: .white, width: 1)
    }

    private func drawCellGrid(_ v: Viewport, in area: CGRect) {
        let part = area.intersection(v.imageRect)
        guard !part.isEmpty else { return }
        let grid = NSBezierPath()
        for x in Int(floor((part.minX - v.origin.x) / v.scale))...Int(ceil((part.maxX - v.origin.x) / v.scale)) {
            let at = v.origin.x + CGFloat(x) * v.scale
            grid.move(to: CGPoint(x: at, y: part.minY))
            grid.line(to: CGPoint(x: at, y: part.maxY))
        }
        for y in Int(floor((part.minY - v.origin.y) / v.scale))...Int(ceil((part.maxY - v.origin.y) / v.scale)) {
            let at = v.origin.y + CGFloat(y) * v.scale
            grid.move(to: CGPoint(x: part.minX, y: at))
            grid.line(to: CGPoint(x: part.maxX, y: at))
        }
        NSColor.gray.withAlphaComponent(compact && v.scale < 3 ? 0.24 : 0.43).setStroke()
        grid.lineWidth = 1 / (window?.backingScaleFactor ?? 2)
        grid.stroke()
    }

    private func drawRulers(_ v: Viewport) {
        let breadth: CGFloat = 21
        NSColor.windowBackgroundColor.setFill()
        CGRect(x: 0, y: 0, width: bounds.width, height: breadth).fill()
        CGRect(x: 0, y: 0, width: breadth, height: bounds.height).fill()
        let subtle = NSColor.secondaryLabelColor.withAlphaComponent(0.65)
        let factor = picture.calibration.pixelsPerUnit(model.unit)
        let unitSize = (factor ?? 1) * v.scale
        guard unitSize > 0, unitSize.isFinite else { return }
        let targetInterval = 60 / unitSize
        let decade = pow(10, floor(log10(targetInterval)))
        let interval = ([1.0, 2, 5, 10].map { CGFloat($0) * decade }.first { $0 >= targetInterval } ?? decade * 10)
        let step = interval * unitSize / 5
        guard step.isFinite, step > 0 else { return }
        let places = max(0, min(12, Int(-floor(log10(interval)))))
        for vertical in [false, true] {
            let origin = vertical ? v.origin.y : v.origin.x
            let length = vertical ? bounds.height : bounds.width
            let limit = vertical ? v.imageRect.height : v.imageRect.width
            let first = Int(ceil((max(breadth, origin) - origin) / step))
            let last = Int(floor((min(length, origin + limit) - origin) / step))
            guard first <= last else { continue }
            var lastLabel = breadth + 1
            for index in first...last {
                let pos = (origin + CGFloat(index) * step).rounded()
                let major = index.isMultiple(of: 5)
                let start = breadth - (major ? 9 : 4)
                Ink.path(vertical ? CGPoint(x: start, y: pos) : CGPoint(x: pos, y: start),
                         vertical ? CGPoint(x: breadth, y: pos) : CGPoint(x: pos, y: breadth),
                         subtle, width: 0.65)
                if major {
                    let value = Readout.number(CGFloat(index / 5) * interval, digits: places)
                    let label = Ink.text(value, font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular),
                                         color: .secondaryLabelColor)
                    let start = vertical ? pos - 2 - label.size().width : pos + 3
                    let end = start + label.size().width
                    guard start >= lastLabel, end <= length - 1 else { continue }
                    lastLabel = end + 5
                    if vertical {
                        NSGraphicsContext.saveGraphicsState()
                        let matrix = NSAffineTransform()
                        matrix.translateX(by: 0, yBy: pos - 2)
                        matrix.rotate(byDegrees: -90)
                        matrix.concat()
                        label.draw(at: .zero)
                        NSGraphicsContext.restoreGraphicsState()
                    } else { label.draw(at: CGPoint(x: pos + 3, y: 0)) }
                }
            }
        }
        Ink.path(CGPoint(x: breadth, y: 0), CGPoint(x: breadth, y: bounds.height), .separatorColor, width: 1)
        Ink.path(CGPoint(x: 0, y: breadth), CGPoint(x: bounds.width, y: breadth), .separatorColor, width: 1)
        let unitLabel = factor == nil || model.unit == .css ? (factor == nil ? "px" : "css") : model.unit.rawValue
        let unit = Ink.text(unitLabel, font: .systemFont(ofSize: 10, weight: .semibold), color: .secondaryLabelColor)
        unit.draw(at: CGPoint(x: (breadth - unit.size().width) / 2, y: 4))
    }
}
