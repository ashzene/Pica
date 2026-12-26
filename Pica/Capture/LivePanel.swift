import AppKit

/// App-local events land on the overlay. The desktop stays visible through
/// it until a drag or an explicit hold fixes the pixels being measured.
@MainActor
final class LivePanel: NSPanel {
    // Status items sit above ordinary floating windows. Leave system menu
    // tracking and alerts above Pica, and measure tracking menus on a held frame.
    static let levelForInk = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    static let meterLevel = NSWindow.Level(rawValue: levelForInk.rawValue + 1)
    let source: LiveScreen
    private weak var owner: LiveCoordinator?

    let feed: LiveFeed?
    weak var outlineFrame: LiveFrame?

    func updateOutlines(_ next: WindowOutlines?) {
        guard let view = contentView as? LiveSurface else { return }
        if let next, view.outlines?.matches(next) == true { return }
        guard next != nil || view.outlines != nil else { return }
        view.outlines = next
        view.needsDisplay = true
    }

    func redrawDetail(_ lens: LiveLens) {
        if source == lens.screen { contentView?.setNeedsDisplay(NearbyEdges.bounds(for: lens)) }
    }

    convenience init(feed: LiveFeed, session: LiveMeasurement, owner: LiveCoordinator) {
        self.init(feed: feed, source: feed.screen, session: session, owner: owner)
    }

    convenience init(study: LiveScreen, session: LiveMeasurement, owner: LiveCoordinator) {
        self.init(feed: nil, source: study, session: session, owner: owner)
        hasShadow = true
        title = session.model.text("Live Practice")
        contentView?.setAccessibilityElement(true)
        contentView?.setAccessibilityRole(.group)
        contentView?.setAccessibilityLabel(session.studyHint)
    }

    private init(feed: LiveFeed?, source: LiveScreen, session: LiveMeasurement, owner: LiveCoordinator) {
        let rect = source.frame
        self.source = source
        self.feed = feed
        self.owner = owner
        let desktop = feed != nil && !source.isWindow
        let style: NSWindow.StyleMask = desktop ? [.borderless, .nonactivatingPanel] : .borderless
        super.init(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        becomesKeyOnlyIfNeeded = desktop
        level = Self.levelForInk
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = source.isWindow
        if source.isWindow { title = session.model.text("Live Window") }
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        contentView = LiveSurface(feed: feed, source: source, session: session, owner: owner)
        setFrame(rect, display: true)
    }

    var windowRaster: Raster? { (contentView as? LiveSurface)?.windowRaster }

    func updateWindowImage(_ frame: LiveFrame) throws {
        guard source.isWindow, frame.screen == source, let surface = contentView as? LiveSurface else { return }
        try surface.updateWindowImage(frame)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) { owner?.finish() }

    func hitLabel(at position: CGPoint) -> Int? {
        guard let surface = contentView as? LiveSurface else { return nil }
        return surface.label(at: surface.convert(convertPoint(fromScreen: position), from: nil))
    }
}

@MainActor
private final class LiveSurface: NSView {
    let feed: LiveFeed?
    let source: LiveScreen
    let session: LiveMeasurement
    weak var owner: LiveCoordinator?
    private var labels = [(rect: CGRect, id: Int)]()
    private weak var shown: LiveFrame?
    var outlines: WindowOutlines?
    private(set) var windowRaster: Raster?

    func updateWindowImage(_ frame: LiveFrame) throws {
        guard shown !== frame, !session.dragging, session.stillImage(on: source) == nil else { return }
        windowRaster = try frame.snapshot()
        shown = frame
        needsDisplay = true
    }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var needsPanelToBecomeKey: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    init(feed: LiveFeed?, source: LiveScreen, session: LiveMeasurement, owner: LiveCoordinator) {
        self.feed = feed
        self.source = source
        self.session = session
        self.owner = owner
        super.init(frame: CGRect(origin: .zero, size: source.frame.size))
        autoresizingMask = [.width, .height]
        if feed == nil {
            let factor = SpacingStudy.density / source.scale
            let box = SpacingStudy.panel.applying(CGAffineTransform(scaleX: factor, y: factor))
            outlines = WindowOutlines(screen: source, localFrame: box, radius: 16 * factor)
        } else if source.isWindow {
            outlines = WindowOutlines(screen: source, localFrame: bounds, radius: 0)
        }
    }

    required init?(coder: NSCoder) { nil }

    func label(at point: CGPoint) -> Int? { labels.last { $0.rect.contains(point) }?.id }

    /// Resolve the stroke once, before opening the menu. Moving the pointer
    /// through the menu must not redirect the action to a different line.
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let window, !session.previewing else { return nil }
        let point = window.convertPoint(toScreen: event.locationInWindow)
        let hit = label(at: convert(event.locationInWindow, from: nil))
            ?? session.line(at: point, on: source)?.id
        guard let id = hit, let line = visibleLine(id) else { return nil }
        let model = session.model
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.tag = id
            item.target = self
        }
        add(model.text("Copy %@", model.lengthText(line)), #selector(copyLength(_:)))
        let fixed = model.board.journal.fixedID == id
        add(fixed ? model.text("Compare with Previous") : model.text("Use %@ as Reference", line.tag),
            #selector(toggleReference(_:)))
        menu.addItem(.separator())
        add(model.text("Continue from End"), #selector(startAtEnd(_:)))
        add(model.text("Adjust Start"), #selector(adjustStart(_:)))
        add(model.text("Adjust End"), #selector(adjustEnd(_:)))
        menu.addItem(.separator())
        add(model.text("Delete Line"), #selector(deleteLine(_:)))
        return menu
    }

    private func visibleLine(_ id: Int) -> Reading? {
        session.ink(on: source).first { $0.id == id }
    }

    @objc private func copyLength(_ item: NSMenuItem) {
        if let line = visibleLine(item.tag) { session.model.copy(.value, of: line) }
    }

    @objc private func toggleReference(_ item: NSMenuItem) {
        guard visibleLine(item.tag) != nil else { return }
        session.model.board.toggleReference(item.tag)
        owner?.refresh()
    }

    @objc private func startAtEnd(_ item: NSMenuItem) {
        guard visibleLine(item.tag) != nil else { return }
        owner?.continueLine(from: item.tag)
    }

    @objc private func adjustStart(_ item: NSMenuItem) {
        session.focusEndpoint(of: item.tag, end: .start, at: NSEvent.mouseLocation)
        owner?.refresh()
    }

    @objc private func adjustEnd(_ item: NSMenuItem) {
        session.focusEndpoint(of: item.tag, end: .end, at: NSEvent.mouseLocation)
        owner?.refresh()
    }

    @objc private func deleteLine(_ item: NSMenuItem) {
        if session.removeVisibleLine(item.tag) { owner?.refresh() }
    }

    override func rightMouseDown(with event: NSEvent) {
        if session.cancelStartPoint() {
            owner?.refresh()
            return
        }
        super.rightMouseDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        guard let window, !session.dragging || session.choosingEnd else { return }
        do {
            let raster: Raster
            if let held = session.stillImage(on: source) {
                raster = held
            } else if source.isWindow {
                guard let windowRaster else { return }
                raster = windowRaster
            } else if let feed {
                guard let frame = try feed.latest() else { return }
                raster = try frame.snapshot()
            } else {
                guard session.studyScreen == source else { return }
                raster = session.model.practice.current.raster
            }
            let point = window.convertPoint(toScreen: event.locationInWindow)
            let hit = label(at: convert(event.locationInWindow, from: nil))
            owner?.pinOutlines(on: source)
            try session.press(at: point, on: source, raster: raster, flags: event.modifierFlags, label: hit)
            owner?.draw()
        } catch { owner?.failed(error) }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window, session.dragging else { return }
        session.drag(to: window.convertPoint(toScreen: event.locationInWindow), flags: event.modifierFlags)
        owner?.draw()
    }

    override func mouseUp(with event: NSEvent) {
        guard let window, session.dragging else { return }
        session.release(at: window.convertPoint(toScreen: event.locationInWindow), flags: event.modifierFlags)
        if session.model.notice != nil { owner?.finish() }
        else { owner?.refresh() }
    }

    override func keyDown(with event: NSEvent) {
        if owner?.handle(event) != true { super.keyDown(with: event) }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSGraphicsContext.current?.cgContext.clear(dirtyRect)
        if feed != nil, let image = session.stillImage(on: source) ?? owner?.popupPreview(on: source) ?? windowRaster,
           let context = NSGraphicsContext.current?.cgContext {
            context.saveGState()
            // While the pointer rests on Pica, only protect the popup itself.
            // Leave the desktop live until the user chooses Measure Popup.
            if let snapshot = session.meterPopup, snapshot.screen == source {
                context.clip(to: snapshot.popup.frame)
            }
            NSColor.windowBackgroundColor.setFill()
            bounds.fill()
            context.translateBy(x: 0, y: bounds.height)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .none
            context.draw(image.image, in: bounds)
            context.restoreGState()
        }
        if feed == nil {
            let border = NSBezierPath(roundedRect: bounds, xRadius: 18, yRadius: 18)
            border.addClip()
            session.drawStudy(in: bounds)
            setAccessibilityLabel(session.studyHint)
        }
        if let context = NSGraphicsContext.current?.cgContext {
            session.drawOutlines(on: source, windows: outlines, in: context)
        }
        let meter = window.flatMap { panel in
            session.model.mainWindow.map { convert(panel.convertFromScreen($0.frame), from: nil) }
        }
        labels = LiveRuler(session: session, screen: source).draw(in: bounds, avoiding: meter,
                                                                    backing: window?.backingScaleFactor ?? 2)
    }
}
