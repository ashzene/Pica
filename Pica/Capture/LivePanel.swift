import AppKit

/// Clear panels receive ordinary, app-local left-button events. They never
/// paint a desktop bitmap. The live apps underneath remain visible.
@MainActor
final class LivePanel: NSPanel {
    static let levelForInk = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    static let meterLevel = NSWindow.Level(rawValue: levelForInk.rawValue + 1)
    let source: LiveScreen
    private weak var owner: LiveCoordinator?

    init(feed: LiveFeed, session: LiveMeasurement, owner: LiveCoordinator) {
        let rect = feed.screen.frame
        self.source = feed.screen
        self.owner = owner
        super.init(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        level = Self.levelForInk
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        contentView = LiveSurface(feed: feed, session: session, owner: owner)
        setFrame(rect, display: true)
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
    let feed: LiveFeed
    let session: LiveMeasurement
    weak var owner: LiveCoordinator?
    private var labels = [(rect: CGRect, id: Int)]()
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    init(feed: LiveFeed, session: LiveMeasurement, owner: LiveCoordinator) {
        self.feed = feed
        self.session = session
        self.owner = owner
        super.init(frame: CGRect(origin: .zero, size: feed.screen.frame.size))
        autoresizingMask = [.width, .height]
    }

    required init?(coder: NSCoder) { nil }

    func label(at point: CGPoint) -> Int? { labels.last { $0.rect.contains(point) }?.id }

    override func mouseDown(with event: NSEvent) {
        guard let window, !session.dragging else { return }
        do {
            guard let frame = try feed.latest() else { return }
            let point = window.convertPoint(toScreen: event.locationInWindow)
            let hit = label(at: convert(event.locationInWindow, from: nil))
            try session.press(at: point, on: feed.screen, raster: frame.snapshot(), flags: event.modifierFlags, label: hit)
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
        let meter = window.flatMap { panel in
            session.model.mainWindow.map { convert(panel.convertFromScreen($0.frame), from: nil) }
        }
        labels = LiveRuler(session: session, screen: feed.screen).draw(in: bounds, avoiding: meter)
    }
}
