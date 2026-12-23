import SwiftUI

/// A passive crop of the original pixels. Its center is always a source
/// coordinate, independent of both the window size and the canvas zoom.
struct PixelLoupe: NSViewRepresentable {
    let raster: Raster
    let hit: SnapResult
    let power: Int

    func makeNSView(context: Context) -> Pixels { Pixels() }

    func updateNSView(_ view: Pixels, context: Context) {
        view.input = self
        view.needsDisplay = true
    }

    final class Pixels: NSView {
        var input: PixelLoupe?
        override var isFlipped: Bool { true }
        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            needsDisplay = true
        }
        override func draw(_ dirtyRect: NSRect) {
            guard let input, let ctx = NSGraphicsContext.current?.cgContext else { return }
            let backing = window?.backingScaleFactor ?? 2
            RulerCanvas.drawPixels(of: input.raster, centeredAt: input.hit.point, inside: bounds,
                cell: CGFloat(input.power) / backing, backing: backing, context: ctx, hit: input.hit)
        }
    }
}
