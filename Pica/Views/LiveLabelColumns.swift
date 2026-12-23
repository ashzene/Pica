import AppKit

/// When parallel measurements are close together, separate their numbers
/// into two ordered columns. Draw connectors outwards from the endpoints.
@MainActor
struct LiveLabelColumns {
    let rect: CGRect
    let text: NSAttributedString
    let from: CGPoint
    let to: CGPoint

    static func layout(_ lines: [Segment], captions: [String], fontSize: CGFloat, in bounds: CGRect,
                       avoiding obstacles: [CGRect]) -> [Int: Self] {
        guard lines.count >= 4, lines.count == captions.count else { return [:] }
        let horizontal = lines.allSatisfy { abs($0.dy) <= 1 && abs($0.dx) > 1 }
        guard horizontal || lines.allSatisfy({ abs($0.dx) <= 1 && abs($0.dy) > 1 }) else { return [:] }
        let points = lines.flatMap { [$0.start, $0.end] }
        guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
              let top = points.map(\.y).min(), let bottom = points.map(\.y).max() else { return [:] }
        let height = max(22, ceil(fontSize + 10)), step = height + 6
        let area = bounds.insetBy(dx: 6, dy: 6)
        let span = horizontal ? bottom - top : maxX - minX
        let depth = horizontal ? maxX - minX : bottom - top
        guard depth <= 150, span <= step * CGFloat(lines.count - 1),
              CGFloat((lines.count + 1) / 2) * step <= area.height else { return [:] }

        let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .semibold)
        let labels = captions.map { Ink.text($0, font: font, color: .white) }
        let width = ceil(labels.map { $0.size().width }.max() ?? 0) + 15
        let margin = min(horizontal ? 48 : 30, min(minX - area.minX, area.maxX - maxX) - width)
        guard margin >= 14 else { return [:] }
        let order = lines.indices.sorted { i, j in
            let a = lines[i].midpoint, b = lines[j].midpoint
            return horizontal ? a.y < b.y : a.x < b.x
        }
        let split = (order.count + 1) / 2
        var result = [Int: Self]()
        for left in [true, false] {
            let rows: [Int]
            if horizontal {
                rows = order.indices.filter { $0.isMultiple(of: 2) == left }.map { order[$0] }
            } else {
                rows = left ? Array(order.prefix(split)) : Array(order.dropFirst(split).reversed())
            }
            let anchor = (left ? minX - margin : maxX + margin).rounded()
            let length = height + step * CGFloat(rows.count - 1)
            var firstY = min(area.maxY - length, max(area.minY, (top + bottom - length) / 2)).rounded()
            if horizontal {
                let leftEdge = left ? anchor - width : anchor
                let column = CGRect(x: leftEdge, y: firstY, width: width, height: length).insetBy(dx: -3, dy: -2)
                if let meter = obstacles.first(where: { $0.intersects(column) }) {
                    let shifts = [floor(meter.minY - length - 3), ceil(meter.maxY + 3)]
                    guard let shifted = shifts.filter({ $0 >= area.minY && $0 + length <= area.maxY })
                        .min(by: { abs($0 - firstY) < abs($1 - firstY) }) else { return [:] }
                    firstY = shifted
                }
            }
            var above = 0, below = 0
            for (index, id) in rows.enumerated() {
                let line = lines[id]
                let label = labels[id]
                let w = ceil(label.size().width) + 15
                func available(y: CGFloat) -> CGRect? {
                    let rect = CGRect(x: left ? anchor - w : anchor, y: y.rounded(), width: w, height: height)
                    let hit = rect.insetBy(dx: -3, dy: -2)
                    guard bounds.contains(hit), !obstacles.contains(where: { $0.intersects(hit) }) else { return nil }
                    return rect
                }
                let rect: CGRect
                let start: CGPoint
                if horizontal {
                    guard let box = available(y: firstY + CGFloat(index) * step) else { return [:] }
                    rect = box
                    start = (line.start.x < line.end.x) == left ? line.start : line.end
                } else {
                    // Fan out from the outer strokes first. If the meter covers
                    // one side, use the next free row on the other side.
                    let upper = available(y: top - 14 - height - CGFloat(above) * step)
                    let lower = available(y: bottom + 14 + CGFloat(below) * step)
                    let up = upper != nil && (above <= below || lower == nil)
                    guard let box = up ? upper : lower else { return [:] }
                    rect = box
                    if up { above += 1 } else { below += 1 }
                    start = (line.start.y < line.end.y) == up ? line.start : line.end
                }
                result[id] = Self(rect: rect, text: label, from: start, to: CGPoint(x: anchor, y: rect.midY))
            }
        }
        return result
    }
}
