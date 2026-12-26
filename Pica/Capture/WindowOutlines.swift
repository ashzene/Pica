import AppKit

/// Anonymous, display-local geometry. Nothing in the sampler, the hit tests
/// or the image writer reads these paths. A held frame keeps its own contour.
@MainActor
final class WindowOutlines {
    private struct Surface: Equatable {
        let frame: CGRect
        let radius: CGFloat
        let drawsBorder: Bool

        func contains(_ rect: CGRect) -> Bool {
            frame.contains(rect) && (rect.minX >= frame.minX + radius && rect.maxX <= frame.maxX - radius ||
                rect.minY >= frame.minY + radius && rect.maxY <= frame.maxY - radius)
        }
    }
    private let stack: [Surface]
    private let width: CGFloat
    private lazy var path = visiblePath()

    static func desktop(_ screens: [LiveScreen]) -> [CGDirectDisplayID: WindowOutlines] {
        guard !screens.isEmpty, screens.allSatisfy({ !$0.isWindow }),
              let top = NSScreen.screens.first?.frame.maxY,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                      kCGNullWindowID) as? [[String: Any]] else { return [:] }
        let pid = ProcessInfo.processInfo.processIdentifier
        return Dictionary(uniqueKeysWithValues: screens.map {
            ($0.id, WindowOutlines(screen: $0, top: top, windows: info, excluding: pid))
        })
    }

    /// A study or an individually shared window never needs the desktop list.
    init(screen: LiveScreen, localFrame: CGRect, radius: CGFloat) {
        width = max(1, screen.scale.rounded()) / screen.scale
        stack = [Surface(frame: localFrame, radius: radius, drawsBorder: true)]
    }

    init(screen: LiveScreen, top: CGFloat, windows: [[String: Any]], excluding pid: pid_t) {
        width = max(1, screen.scale.rounded()) / screen.scale
        let display = CGRect(origin: .zero, size: screen.frame.size)
        // Quartz supplies front-to-back rectangles in points, not source pixels.
        // Preserve the entire frame across a display seam and clip only at paint.
        stack = windows.compactMap { row in
            guard let layer = row[kCGWindowLayer as String] as? Int,
                  (0...NSWindow.Level.popUpMenu.rawValue).contains(layer),
                  let owner = row[kCGWindowOwnerPID as String] as? NSNumber, owner.int32Value != pid,
                  (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue != 0,
                  let box = row[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: box as CFDictionary),
                  bounds.width >= 24, bounds.height >= 18 else { return nil }
            let rect = bounds.offsetBy(dx: -screen.frame.minX, dy: screen.frame.maxY - top)
            guard rect.intersects(display) else { return nil }
            let systemLevel = layer >= CGWindowLevelForKey(.dockWindow)
            // A transparent system overlay can be the size of a whole display.
            if systemLevel && rect.contains(display) { return nil }
            let bar = systemLevel && rect.minY <= 1 && rect.height <= 44
            if bar && rect.width < display.width * 0.75 { return nil }
            let dock = layer == CGWindowLevelForKey(.dockWindow)
            let radius: CGFloat = bar || rect.contains(display) ? 0 : (systemLevel ? 12 : 17)
            return Surface(frame: rect, radius: min(radius, min(rect.width, rect.height) / 4),
                           drawsBorder: !bar && !dock)
        }
    }

    func matches(_ other: WindowOutlines) -> Bool { width == other.width && stack == other.stack }

    private func visiblePath() -> CGPath {
        let result = CGMutablePath()
        var front: [(Surface, CGPath)] = []
        for surface in stack {
            let frame = surface.frame
            if front.contains(where: { $0.0.contains(frame) || $0.0 == surface }) { continue }
            let radius = surface.radius
            let mask = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
            if surface.drawsBorder {
                let inside = frame.insetBy(dx: width / 2, dy: width / 2)
                let corner = max(0, radius - width / 2)
                var edge = CGPath(roundedRect: inside, cornerWidth: corner, cornerHeight: corner, transform: nil)
                for (top, cover) in front where frame.intersects(top.frame) {
                    if surface.contains(top.frame.insetBy(dx: -width, dy: -width)) { continue }
                    edge = edge.lineSubtracting(cover)
                    if edge.isEmpty { break }
                }
                result.addPath(edge)
            }
            front.append((surface, mask))
        }
        return result
    }

    func draw(in context: CGContext) {
        guard !path.isEmpty else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineCap(.butt)
        context.setLineJoin(.round)
        // One inside stroke. A halo on either side could look like a second
        // border even where the source has only one.
        context.addPath(path)
        // Resolve the system color at draw time, even when the path is reused.
        context.setStrokeColor(NSColor.systemBlue.cgColor)
        context.setLineWidth(width)
        context.strokePath()
    }
}

extension LiveMeasurement {
    var outlinesActive: Bool {
        model.live === self && model.showOutlines && !isStarting && !passesClicks && popupCountdown == nil
    }

    var edgeLens: LiveLens? {
        guard outlinesActive, !outside, pointer != nil || adjustedLine != nil else { return nil }
        return lens
    }

    func drawOutlines(on screen: LiveScreen, windows: WindowOutlines?, in context: CGContext) {
        guard outlinesActive else { return }
        windows?.draw(in: context)
        if let lens = edgeLens, lens.screen == screen,
           context.boundingBoxOfClipPath.intersects(NearbyEdges.bounds(for: lens)) {
            NearbyEdges.draw(lens, in: context)
        }
    }
}
