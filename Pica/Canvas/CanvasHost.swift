import SwiftUI
import AppKit

struct CanvasHost: NSViewRepresentable {
    let model: RulerModel
    var fullScreen = false
    var controlFrame = CGRect.zero
    var compact = false

    func makeNSView(context: Context) -> CanvasContainer {
        CanvasContainer(model: model, fullScreen: fullScreen, compact: compact)
    }

    func updateNSView(_ view: CanvasContainer, context: Context) {
        let board = model.board
        // These values are observed by SwiftUI. Pointer motion and lens tracking stay local to AppKit.
        _ = (board.current, board.journal, board.activeEnd, board.highlightedID,
             model.resolvedLanguage, model.barAtTop, model.showingTips, model.unit, model.snap, model.loupe, model.rulers,
             model.showLabels, model.precision, model.trailingZeros, model.lensPower, model.straighten, model.snapRadius)
        if compact { _ = model.meter.power }
        view.canvas.controlFrame = controlFrame
        view.canvas.refresh()
    }
}

/// Three independent layers keep the frozen image and completed lines off the
/// pointer's redraw path. The frontmost view owns all interaction.
@MainActor
final class CanvasContainer: NSView {
    let backdrop = CanvasBackdrop()
    let canvas: RulerCanvas

    init(model: RulerModel, fullScreen: Bool, compact: Bool = false) {
        canvas = RulerCanvas(model: model, backdrop: backdrop, fullScreen: fullScreen, compact: compact)
        super.init(frame: .zero)
        wantsLayer = true
        for child in [backdrop as NSView, canvas.markings, canvas] {
            child.wantsLayer = true
            child.autoresizingMask = [.width, .height]
            addSubview(child)
        }
        if fullScreen { model.fullCanvas = canvas } else { model.workCanvas = canvas }
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        backdrop.frame = bounds
        canvas.markings.frame = bounds
        canvas.frame = bounds
        canvas.updateLayout()
    }
}

@MainActor
final class CanvasMarkings: NSView {
    weak var owner: RulerCanvas?
    private(set) var labels: [CGRect] = []
    private var lineLabels: [(rect: CGRect, id: Int)] = []
    private var drawnViewport: Viewport?
    private var drawnSource: UUID?

    func labelID(at point: CGPoint, in viewport: Viewport, source: UUID) -> Int? {
        guard drawnViewport == viewport, drawnSource == source else { return nil }
        return lineLabels.last { $0.rect.contains(point) }?.id
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let owner, let viewport = owner.viewport else { return }
        drawnSource = owner.picture.id
        drawnViewport = viewport
        lineLabels.removeAll(keepingCapacity: true)
        let layout = owner.drawMarks(in: viewport) { rect, id in
            self.lineLabels.append((rect, id))
        }
        if labels != layout {
            labels = layout
            // Core Animation can request the front layer before drawing this
            // layer. Resolve a stationary lens against the new labels as well.
            if owner.target != nil { owner.needsDisplay = true }
        }
    }
}

@MainActor
final class CanvasBackdrop: NSView {
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { true }
    var viewport: Viewport? { didSet { if oldValue != viewport { needsDisplay = true } } }
    var raster: Raster? {
        didSet {
            if raster !== oldValue {
                nsImage = raster.map { NSImage(cgImage: $0.image, size: $0.size) }
                needsDisplay = true
            }
        }
    }
    private var nsImage: NSImage?

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        NSColor.windowBackgroundColor.setFill()
        dirtyRect.fill()
        NSColor.black.withAlphaComponent(dark ? 0.18 : 0.045).setFill()
        dirtyRect.fill()
        guard let viewport, let nsImage else { return }
        let rect = viewport.imageRect
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        if !rect.contains(bounds) {
            let shadow = NSShadow()
            shadow.shadowBlurRadius = 6
            shadow.shadowOffset = NSSize(width: 0, height: -1)
            shadow.shadowColor = NSColor.black.withAlphaComponent(dark ? 0.32 : 0.13)
            shadow.set()
            NSColor(white: dark ? 0.22 : 1, alpha: 1).setFill()
            rect.fill()
            NSShadow().set()
        }
        let backing = window?.backingScaleFactor ?? 1
        NSGraphicsContext.current?.imageInterpolation = viewport.scale * backing >= 1 ? .none : .high
        nsImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// Live mode replaces the canvas, which normally connects a newly opened
/// window to the model. The Settings scene can be opened at any time.
struct MeterWindowLink: NSViewRepresentable {
    let model: RulerModel
    var settings = false

    final class Link: NSView {
        weak var model: RulerModel?
        var settings = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let model, let window, !(window is MeterPanel) else { return }
            if settings {
                model.liveControl.attachSettings(window)
            } else {
                model.mainWindow = window
                model.meter.setFloatingLevel(in: window, measuring: model.live != nil)
            }
        }
    }

    func makeNSView(context: Context) -> Link {
        let view = Link()
        view.model = model
        view.settings = settings
        return view
    }

    func updateNSView(_ view: Link, context: Context) {}
}
