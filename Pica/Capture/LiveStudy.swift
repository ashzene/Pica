import AppKit

/// Lay out the built-in 2× image and the meter as a pair. The on-screen
/// magnification never changes the image's calibration or the saved coordinates.
@MainActor
struct StudyPlacement {
    let study: CGRect
    let meter: CGRect
    let scale: CGFloat

    init(in visibleFrame: CGRect, meter size: CGSize, backingScale: CGFloat) throws {
        let area = visibleFrame.integral
        let gap: CGFloat = 24
        let candidates: [CGFloat] = backingScale == 1 ? [1, 2, 2.5, 4] : [2, 2.5, 4]
        for factor in candidates {
            let w = SpacingStudy.size.width * SpacingStudy.density / factor
            let h = SpacingStudy.size.height * SpacingStudy.density / factor
            if w + gap + size.width <= area.width && max(size.height, h) <= area.height {
                let left = floor(area.midX - (w + gap + size.width) / 2)
                study = CGRect(x: left, y: floor(area.midY - h / 2), width: w, height: h)
                meter = CGRect(origin: CGPoint(x: left + w + gap, y: floor(area.midY - size.height / 2)), size: size)
            } else if h + gap + size.height <= area.height && max(size.width, w) <= area.width {
                let bottom = floor(area.midY - (h + gap + size.height) / 2)
                study = CGRect(x: floor(area.midX - w / 2), y: bottom + size.height + gap, width: w, height: h)
                meter = CGRect(origin: CGPoint(x: floor(area.midX - size.width / 2), y: bottom), size: size)
            } else { continue }
            scale = factor
            return
        }
        throw CaptureError.displayUnavailable
    }
}

extension LiveMeasurement {
    var missingInset: Int? {
        guard let studyScreen else { return nil }
        let visible = ink(on: studyScreen)
        return SpacingStudy.rules.indices.first { index in
            !visible.contains { SpacingStudy.matches($0, inset: index) }
        }
    }

    var studyHint: String {
        if let index = missingInset {
            if index == 1 { return model.text("Shift-drag from the left edge to the lower divider.") }
            if hasInk { return model.text("Shift-drag from the left edge to the upper divider.") }
            return model.text("Drag from the left edge to the upper divider.")
        }
        return model.text("One pixel apart. Click a line to compare, or press Esc to finish.")
    }

    /// All hints and ink are drawn after the original image. Neither the
    /// magnifier nor the snap engine ever sees these decorations.
    func drawStudy(in bounds: CGRect) {
        guard studyScreen != nil, let context = NSGraphicsContext.current?.cgContext else { return }
        let image = model.practice.current.raster.image
        context.saveGState()
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(image, in: bounds)
        context.restoreGState()

        let note = studyHint as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = note.size(withAttributes: attributes)
        let available = bounds.height * 50 / SpacingStudy.size.height
        guard size.width + 36 < bounds.width, available >= 30 else { return }
        let origin = CGPoint(x: floor(bounds.midX - size.width / 2), y: floor(bounds.maxY - available / 2 - size.height / 2))
        let rect = CGRect(origin: origin, size: size).insetBy(dx: -12, dy: -6)
        NSColor(white: 0.08, alpha: 0.83).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9).fill()
        note.draw(at: origin, withAttributes: attributes)
    }
}
