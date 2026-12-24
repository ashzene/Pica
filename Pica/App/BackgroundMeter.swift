import SwiftUI

/// A SwiftUI Window is an NSWindow. Its style cannot be converted into a
/// nonactivating panel after launch. While another app owns the keyboard,
/// display the same controls in an NSPanel created with that style, at the
/// exact same screen position. No event forwarding or accessibility access.
@MainActor final class BackgroundMeter: NSObject, NSWindowDelegate {
    private unowned let model: RulerModel
    private weak var original: NSWindow?
    private var savedAlpha: CGFloat = 1
    private var savedIgnoresMouse = false
    private(set) var panel: MeterPanel?

    init(model: RulerModel) { self.model = model }

    func sync(active: Bool) {
        guard let window = model.mainWindow, window.isVisible, !window.isMiniaturized,
              !window.styleMask.contains(.fullScreen), window.attachedSheet == nil,
              model.meter.compact, !model.inOverlay, model.sheet == nil, model.notice == nil,
              model.live?.isDesktop == true || (model.live == nil && model.meter.screen == .stopped),
              !active || model.live?.passesClicks == true else { dismiss(); return }

        if let panel, original === window {
            panel.level = level
            if panel.frame.origin != window.frame.origin { panel.setFrameOrigin(window.frame.origin) }
            return
        }
        dismiss()
        let next = MeterPanel(model: model, frame: window.frame)
        original = window
        panel = next
        savedAlpha = window.alphaValue
        savedIgnoresMouse = window.ignoresMouseEvents
        next.delegate = self
        next.level = level
        let center = NotificationCenter.default
        for name in [NSWindow.willCloseNotification, NSWindow.willMiniaturizeNotification,
                     NSWindow.willEnterFullScreenNotification] {
            center.addObserver(self, selector: #selector(dismiss), name: name, object: window)
        }
        center.addObserver(self, selector: #selector(follow), name: NSWindow.didMoveNotification, object: window)
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        next.orderFrontRegardless()
    }

    private var level: NSWindow.Level {
        model.live != nil || model.meter.onTop ? LivePanel.meterLevel : .normal
    }

    @objc private func follow() {
        guard let original, let panel, panel.frame.origin != original.frame.origin else { return }
        panel.setFrameOrigin(original.frame.origin)
    }

    func windowDidMove(_ notification: Notification) {
        guard let panel, let original, original.frame.origin != panel.frame.origin else { return }
        original.setFrameOrigin(panel.frame.origin)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        let source = original
        dismiss()
        source?.performClose(nil)
        return false
    }

    func windowWillMiniaturize(_ notification: Notification) {
        let source = original
        dismiss()
        source?.miniaturize(nil)
    }

    @objc func dismiss() {
        guard let panel else { return }
        NotificationCenter.default.removeObserver(self)
        self.panel = nil
        panel.delegate = nil
        if let original {
            original.ignoresMouseEvents = savedIgnoresMouse
            original.alphaValue = savedAlpha
        }
        original = nil
        panel.orderOut(nil)
        panel.contentViewController = nil
        panel.close()
    }
}

@MainActor final class MeterPanel: NSPanel {
    private weak var coordinator: LiveCoordinator?
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown { coordinator?.meterMouseDown() }
        super.sendEvent(event)
    }

    init(model: RulerModel, frame: CGRect) {
        let rect = CGRect(origin: frame.origin, size: MeterState.desktopSize)
        super.init(contentRect: rect,
                   styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        coordinator = model.liveControl
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isFloatingPanel = true
        isRestorable = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
        title = "Pica"
        toolbarStyle = .unifiedCompact
        contentViewController = NSHostingController(rootView: BackgroundControls(model: model))
        setFrame(frame, display: true)
    }

    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private struct BackgroundControls: View {
    let model: RulerModel
    var body: some View {
        if model.meter.compact && (model.live?.isDesktop == true ||
            (model.live == nil && model.meter.screen == .stopped)) {
            Workbench(model: model).compactControls
                .environment(\.locale, model.text.locale)
        }
    }
}
