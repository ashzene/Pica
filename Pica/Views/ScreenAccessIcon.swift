import SwiftUI

/// Always identify the bundle that owns this window. Other builds in aSquare
/// can have the same name and bundle identifier.
struct ScreenAccessIcon: NSViewRepresentable {
    let text: AppText

    static var versionTitle: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return build.map { "Pica · Build " + $0 } ?? "Pica"
    }

    func makeNSView(context: Context) -> AppBundleIcon {
        AppBundleIcon()
    }

    func updateNSView(_ icon: AppBundleIcon, context: Context) {
        icon.setAccessibilityLabel(text("Drag Pica to the screen recording list"))
        icon.setAccessibilityHelp(text("Click to show this copy in Finder."))
        icon.toolTip = text("Drag Pica to the screen recording list") + "\n" + text("Click to show this copy in Finder.")
    }
}

struct RecordingInstructions: View {
    let text: AppText

    var body: some View {
        VStack(spacing: 9) {
            ScreenAccessIcon(text: text).frame(width: 64, height: 64)
            Text("Drag Pica to the list").font(.headline)
            Text("If Pica is there, turn it on. You can also use + to add it.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Show This Copy in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            }.buttonStyle(.link).controlSize(.small).padding(.top, 3)
        }
        .multilineTextAlignment(.center)
        .padding(14)
        .frame(width: 208)
        .fixedSize()
    }
}

@MainActor
final class AppBundleIcon: NSImageView, NSDraggingSource {
    private let file = Bundle.main.bundleURL
    private var down: CGPoint?

    init() {
        super.init(frame: .zero)
        image = NSApp.applicationIconImage
        imageScaling = .scaleProportionallyUpOrDown
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) { nil }
    // NSImageView otherwise reserves the icon's full 128 pt logical size.
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func mouseDown(with event: NSEvent) {
        down = event.locationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        defer { down = nil }
        guard down != nil, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        reveal()
    }

    override func accessibilityPerformPress() -> Bool {
        reveal()
        return true
    }

    private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }

    func dragItem(at point: CGPoint) -> NSDraggingItem {
        let item = NSDraggingItem(pasteboardWriter: file as NSURL)
        item.setDraggingFrame(CGRect(x: point.x - 24, y: point.y - 24, width: 48, height: 48), contents: image)
        return item
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down, down.distance(to: event.locationInWindow) >= 3 else { return }
        self.down = nil
        let item = dragItem(at: convert(event.locationInWindow, from: nil))
        let session = beginDraggingSession(with: [item], event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }
}
