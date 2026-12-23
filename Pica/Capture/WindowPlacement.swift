import AppKit
@preconcurrency import ScreenCaptureKit

/// The picker supplies a desktop-independent window stream. Keep its full
/// backing grid, even when its original frame was partly offscreen. A window
/// that changes location cannot displace the live surface under the user's hand.
enum WindowPlacement {
    static func grid(for rect: CGRect, scale: CGFloat, displays: [LiveScreen],
                     primaryTop: CGFloat) throws -> LiveScreen {
        guard !rect.isEmpty, !rect.isInfinite, rect.minX.isFinite, rect.maxY.isFinite,
              scale.isFinite, scale > 0, primaryTop.isFinite,
              (rect.width * scale).rounded() == rect.width * scale,
              (rect.height * scale).rounded() == rect.height * scale else { throw CaptureError.badScale }
        let location = CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
        func area(on display: LiveScreen) -> CGFloat {
            let part = location.intersection(display.frame)
            return part.isNull ? 0 : part.width * part.height
        }
        let possible = displays.filter {
            $0.scale == scale && rect.width <= $0.frame.width && rect.height <= $0.frame.height
        }
        guard let display = possible.max(by: { area(on: $0) < area(on: $1) }) else {
            throw CaptureError.windowTooLarge
        }
        let area = display.frame
        let x = min(area.maxX - rect.width, max(area.minX, location.minX))
        let y = min(area.maxY - rect.height, max(area.minY, location.minY))
        let fitted = CGRect(x: (x * scale).rounded() / scale, y: (y * scale).rounded() / scale,
                            width: rect.width, height: rect.height)
        return try LiveScreen(id: display.id, frame: fitted, scale: scale, isWindow: true)
    }

    /// Keep the meter where the user left it unless it covers the selection.
    /// Prefer the closest side, even when no side can fit its full width.
    static func avoiding(_ target: CGRect, meter: CGRect, within area: CGRect) -> CGRect {
        guard meter.intersects(target), area.contains(meter) else { return meter }
        let gap: CGFloat = 16
        let positions = [
            CGPoint(x: target.maxX + gap, y: meter.minY),
            CGPoint(x: target.minX - gap - meter.width, y: meter.minY),
            CGPoint(x: meter.minX, y: target.minY - gap - meter.height),
            CGPoint(x: meter.minX, y: target.maxY + gap)
        ]
        let choices = positions.map { p in
            let x = min(area.maxX - meter.width, max(area.minX, p.x))
            let y = min(area.maxY - meter.height, max(area.minY, p.y))
            return CGRect(origin: CGPoint(x: x, y: y), size: meter.size)
        }
        func overlap(_ frame: CGRect) -> CGFloat {
            let shared = frame.intersection(target)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        return ([meter] + choices).min { a, b in
            let x = overlap(a), y = overlap(b)
            return x == y ? a.origin.distance(to: meter.origin) < b.origin.distance(to: meter.origin) : x < y
        } ?? meter
    }

    @MainActor
    static func grid(for filter: SCContentFilter) throws -> LiveScreen {
        guard filter.style == .window, let top = NSScreen.screens.first?.frame.maxY else {
            throw CaptureError.windowUnavailable
        }
        let screens = NSScreen.screens.compactMap { screen -> LiveScreen? in
            guard let id = screen.screenID else { return nil }
            return try? LiveScreen(id: id, frame: screen.frame, scale: screen.backingScaleFactor)
        }
        return try grid(for: filter.contentRect, scale: CGFloat(filter.pointPixelScale), displays: screens,
                        primaryTop: top)
    }
}
