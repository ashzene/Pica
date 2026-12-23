import SwiftUI

/// A read-only description of a row in the save panel. Never select a picture
/// on the board to preview it. That would also change the file's active line.
struct SavePreview {
    let picture: Picture
    let focus: Reading?
    let includesImage: Bool
    let includedLines: [Reading]
    let lineTags: String

    func status(_ text: AppText) -> String {
        if !includesImage { return text("This image is not selected.") }
        if let focus {
            return text(includedLines.contains(focus) ? "Line %@ selected. The entire image is included." :
                            "Full image selected. Line %@ is excluded.", focus.tag)
        }
        return text(includedLines.count == 1 ? "Full image and %@ line selected." :
                        "Full image and %@ lines selected.", String(includedLines.count))
    }
}

extension SaveSelection {
    func preview(_ picture: Picture, focusing line: Reading? = nil) -> SavePreview? {
        guard let source = board.picture(picture.id) else { return nil }
        let items = board.journal.readings.filter { $0.source == source.id }
        if let line, !items.contains(line) { return nil }
        let tags = items.map(\.tag)
        let label = tags.count <= 4 ? tags.joined(separator: "  ") :
            tags.prefix(2).joined(separator: "  ") + " … " + (tags.last ?? "")
        let include = included.contains(source.id)
        return SavePreview(picture: source, focus: line, includesImage: include,
                           includedLines: include ? items.filter { lines.contains($0.id) } : [], lineTags: label)
    }
}

struct SavePreviewButton: View {
    let preview: SavePreview
    let text: AppText
    @State private var showing = false

    var body: some View {
        let title = preview.focus.map { text("Preview line %@", $0.tag) }
            ?? text("Preview %@", text.pictureName(preview.picture))
        Button { showing.toggle() } label: {
            Image(systemName: "eye").frame(width: 22, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(title).accessibilityLabel(title)
        .popover(isPresented: $showing) {
            SavePreviewView(preview: preview, text: text) { showing = false }
                .background(PreviewFocus { showing = false })
        }
    }
}

struct SavePreviewView: View {
    let preview: SavePreview
    let text: AppText
    let close: () -> Void
    @State private var showMark = true

    var body: some View {
        let picture = preview.picture
        let size = picture.raster.size
        let scale = min(420 / size.width, 270 / size.height)
        let title = text.pictureName(picture)
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(title).font(.headline).lineLimit(1).truncationMode(.middle).help(title)
                Spacer()
                Text(picture.sizeLabel).monospacedDigit().foregroundStyle(.secondary).fixedSize()
                Button(action: close) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless).accessibilityLabel(text("Close Preview"))
            }
            Image(decorative: picture.raster.image, scale: 1)
                .resizable()
                .frame(width: size.width * scale, height: size.height * scale)
                .overlay {
                    if showMark, let item = preview.focus {
                        // Leave room for a handle centered on an image boundary.
                        let margin: CGFloat = 4
                        Canvas { context, _ in
                            context.translateBy(x: margin, y: margin)
                            let a = item.line.start, b = item.line.end
                            let start = CGPoint(x: a.x * scale, y: a.y * scale)
                            let end = CGPoint(x: b.x * scale, y: b.y * scale)
                            var line = Path()
                            line.move(to: start)
                            line.addLine(to: end)
                            context.stroke(line, with: .color(.white), lineWidth: 4)
                            context.stroke(line, with: .color(Color(nsColor: Ink.blue)), lineWidth: 2)
                            for point in [start, end] {
                                let tip = Path(ellipseIn: CGRect(origin: point, size: .zero).insetBy(dx: -3, dy: -3))
                                context.fill(tip, with: .color(Color(nsColor: Ink.blue)))
                                context.stroke(tip, with: .color(.white), lineWidth: 1)
                            }
                        }
                        .padding(-margin)
                    }
                }
                .frame(maxWidth: .infinity)
            HStack {
                Text(preview.status(text)).font(.callout).foregroundStyle(.secondary)
                Spacer()
                if preview.focus != nil {
                    Toggle(text("Show Line"), isOn: $showMark).toggleStyle(.checkbox).controlSize(.small)
                }
            }
        }
        .frame(width: 420)
        .padding(15)
    }
}

/// An accessory inside a system save panel is hosted by two processes.
/// Give the preview its own first responder so Escape dismisses just the
/// preview and leaves the rest of the save selection in place.
private struct PreviewFocus: NSViewRepresentable {
    let close: () -> Void

    func makeNSView(context: Context) -> Focus {
        let view = Focus()
        view.close = close
        return view
    }

    func updateNSView(_ view: Focus, context: Context) { view.close = close }

    final class Focus: NSView {
        var close: (() -> Void)?
        override var acceptsFirstResponder: Bool { true }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window, self.window === window else { return }
                window.makeKey()
                window.makeFirstResponder(self)
            }
        }
        override func cancelOperation(_ sender: Any?) { close?() }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 { close?() }
            else { super.keyDown(with: event) }
        }
    }
}
