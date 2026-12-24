import SwiftUI

/// The library opens only on request. The meter and its current group stay
/// where they are while the user browses, copies or exports a saved screen.
struct LibraryView: View {
    let model: RulerModel
    @Bindable private var library: CaptureLibrary
    @State private var confirming: LibraryItem?
    @State private var loaded = false
    @State private var unreadable = false
    @State private var zoom: CGFloat = 0
    @State private var shortLabels = false
    private var text: AppText { model.text }

    init(model: RulerModel) {
        self.model = model
        library = model.library
    }

    var body: some View {
        Group {
            if !loaded && library.items.isEmpty {
                ProgressView()
            } else if library.items.isEmpty {
                ContentUnavailableView {
                    Label(text("No Saved Screens"), systemImage: "photo.stack")
                } description: {
                    Text(text("Measure a line, then press ⌘S to keep the whole display and your measurements here."))
                        .frame(maxWidth: 340)
                }
            } else {
                NavigationSplitView {
                    List(library.items, selection: $library.selection) { item in
                        LibraryRow(item: item, store: library.store, text: text)
                            .tag(item.id)
                    }
                    .listStyle(.sidebar)
                    .navigationSplitViewColumnWidth(min: 208, ideal: 235, max: 310)
                    .navigationTitle(text("Library"))
                } detail: {
                    detail
                        .onGeometryChange(for: Bool.self) { $0.size.width < 660 } action: { shortLabels = $0 }
                }
                .navigationSplitViewStyle(.balanced)
            }
        }
        .frame(minWidth: 760, maxWidth: .infinity, minHeight: 444, maxHeight: .infinity)
        .background(LibraryBridge(model: model))
        .navigationTitle(text("Pica Library"))
        .toolbar { actions }
        .task {
            do { try await library.reload() }
            catch is CancellationError { return }
            catch { library.notice = Notice(title: text("Pica Library"), message: text.errorMessage(error)) }
            loaded = true
        }
        .task(id: library.selection) {
            let current = library.selection
            unreadable = false
            zoom = 0
            do { try await library.loadSelection() }
            catch is CancellationError { return }
            catch { if !Task.isCancelled, current == library.selection { unreadable = true } }
        }
        .onDisappear { library.releasePreview() }
        .alert(text("Delete this saved screen?"), isPresented: Binding(
            get: { confirming != nil }, set: { if !$0 { confirming = nil } }
        ), presenting: confirming) { item in
            Button(text("Cancel"), role: .cancel) {}
            Button(text("Delete"), role: .destructive) {
                library.perform(text: text) { try await library.remove(item) }
            }
        } message: { _ in
            Text(text("This permanently deletes the saved screen and its lines from Pica Library. Exported files and open copies stay intact."))
        }
        .alert(item: $library.notice) { error in
            Alert(title: Text(error.title), message: Text(error.message))
        }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let preview = library.preview {
                    LibraryImage(preview: preview, zoom: $zoom, text: text)
                        .id(preview.item.id)
                        .contextMenu {
                            Button(text("Copy Image")) { library.copySelected(text: text) }
                            Button(text("Export to Desktop…")) { library.exportSelected(text: text) }
                            Divider()
                            Button(text("Edit a Copy")) { edit() }.disabled(!canEdit)
                        }
                } else if unreadable {
                    ContentUnavailableView(text("Couldn’t open this screen"), systemImage: "photo.badge.exclamationmark")
                } else if library.selectedItem != nil {
                    ProgressView()
                } else {
                    Text(text("Select a saved screen")).foregroundStyle(.secondary)
                }
            }
            Divider()
            HStack(spacing: 9) {
                if let message = library.message {
                    Label(message, systemImage: "checkmark").lineLimit(1)
                } else if library.busy {
                    ProgressView().controlSize(.small)
                } else if let item = library.selectedItem {
                    Text(item.dimensions).monospacedDigit()
                    Text("·").foregroundStyle(.tertiary)
                    Text(item.lineLabel(text))
                }
                Spacer(minLength: 5)
                if library.preview != nil {
                    Button { zoom = zoom == 0 ? 1 : 0 } label: {
                        Label(text(zoom == 0 ? "Actual Pixels" : "Fit to Window"),
                              systemImage: zoom == 0 ? "1.magnifyingglass" : "arrow.down.right.and.arrow.up.left")
                    }
                    .buttonStyle(.borderless)
                    .help(text("Double-click the image to switch between fit and actual pixels."))
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .frame(height: 36)
        }
    }

    private var canEdit: Bool {
        model.canShowLibrary && !model.isSaving && !model.isReading && model.workCanvas?.anchor == nil
    }

    @ToolbarContentBuilder
    private var actions: some ToolbarContent {
        if library.selectedItem != nil {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { edit() } label: {
                    if shortLabels {
                        Label(text("Edit a Copy"), systemImage: "pencil").labelStyle(.iconOnly)
                    } else {
                        Label(text("Edit a Copy"), systemImage: "pencil").labelStyle(.titleAndIcon)
                    }
                }
                .disabled(library.preview == nil || library.busy || !canEdit)
                .help(text("Open a copy in the workspace. Your saved screen stays the same."))
                Button { library.copySelected(text: text) } label: {
                    Label(text("Copy") + " ⌘C", systemImage: "doc.on.doc").labelStyle(.titleAndIcon)
                }
                .disabled(library.preview == nil || library.busy)
                .help(text("Copy the full image with measurements (⌘C)"))
                Button { library.exportSelected(text: text) } label: {
                    Label(shortLabels ? text("Export") + "…" : text("Export to Desktop…"), systemImage: "square.and.arrow.up")
                        .labelStyle(.titleAndIcon)
                }
                .accessibilityLabel(text("Export to Desktop…"))
                .disabled(library.preview == nil || library.busy)
                .help(text("Export a PNG with measurements (⇧⌘S)"))
            }
            if #available(macOS 26, *) { ToolbarSpacer(.fixed) }
            ToolbarItem(placement: .primaryAction) {
                Button { confirming = library.selectedItem } label: {
                    Label(text("Delete"), systemImage: "trash").labelStyle(.iconOnly)
                }
                .disabled(library.busy)
                .help(text("Delete from Library"))
            }
        }
    }

    private func edit() {
        guard let item = library.selectedItem else { return }
        library.perform(text: text) {
            try await model.editLibraryItem(item)
            library.window?.performClose(nil)
            model.showMain()
        }
    }
}

private extension LibraryItem {
    func lineLabel(_ text: AppText) -> String {
        lineCount == 1 ? text("1 line") : text("%@ lines", String(lineCount))
    }
}

private struct LibraryRow: View {
    let item: LibraryItem
    let store: LibraryStore
    let text: AppText
    @State private var thumbnail: Raster?

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail.image, scale: 1)
                        .resizable().interpolation(.high).scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
            .frame(width: 64, height: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.created, format: .dateTime.hour().minute().second())
                    .font(.body.weight(.medium)).monospacedDigit()
                HStack(spacing: 4) {
                    Text(item.created, format: .dateTime.month(.abbreviated).day())
                    Text("·")
                    Text(item.lineLabel(text))
                }.font(.callout).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.87)
        }
        .padding(.vertical, 6)
        .help(Text(item.created, format: .dateTime.year().month().day().hour().minute().second()))
        .accessibilityElement(children: .combine)
        .task(id: item.id) {
            let thumb = try? await Task.detached(priority: .utility) { try store.thumbnail(item) }.value
            if !Task.isCancelled { thumbnail = thumb }
        }
        .onDisappear { thumbnail = nil }
    }
}

private struct LibraryImage: View {
    let preview: LibraryPreview
    @Binding var zoom: CGFloat
    let text: AppText
    @Environment(\.displayScale) private var scale
    @GestureState private var gesture: CGFloat = 1

    var body: some View {
        GeometryReader { geometry in
            let image = preview.raster.size
            let fit = min((geometry.size.width - 36) / image.width, (geometry.size.height - 36) / image.height)
            let current = zoom == 0 ? fit : zoom / scale
            let factor = gesture == 1 ? current : max(min(fit, 1 / scale), min(8 / scale, current * gesture))
            ScrollView([.horizontal, .vertical]) {
                Image(decorative: preview.raster.image, scale: 1)
                    .resizable().interpolation(factor * scale < 1 ? .high : .none)
                    .frame(width: image.width * factor, height: image.height * factor)
                    .shadow(color: .black.opacity(0.16), radius: 6, y: 1)
                    .padding(18)
                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                    .contentShape(.rect)
                    .onTapGesture(count: 2) { zoom = zoom == 0 ? 1 : 0 }
                    .accessibilityElement()
                    .accessibilityLabel(text("Saved screen with measurements"))
            }
            .defaultScrollAnchor(.center)
            .simultaneousGesture(MagnifyGesture().updating($gesture) { value, state, _ in
                state = value.magnification
            }.onEnded { value in
                let desired = current * value.magnification * scale
                zoom = desired <= min(fit * scale, 1) ? 0 : min(8, desired)
            })
        }
    }
}

/// Scope keys to this window. Do not replace the global edit menu or copy
/// from text fields in other windows, sheets and file panels.
private struct LibraryBridge: NSViewRepresentable {
    let model: RulerModel

    func makeNSView(context: Context) -> Bridge {
        let view = Bridge()
        view.model = model
        return view
    }

    func updateNSView(_ view: Bridge, context: Context) {}
    static func dismantleNSView(_ view: Bridge, coordinator: ()) { view.detach() }

    final class Bridge: NSView {
        weak var model: RulerModel?
        private var keys: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            detach()
            guard let window, let model else { return }
            model.library.window = window
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(changeFocus), name: NSWindow.didBecomeKeyNotification, object: window)
            center.addObserver(self, selector: #selector(resign), name: NSWindow.didResignKeyNotification, object: window)
            center.addObserver(self, selector: #selector(resign), name: NSApplication.didResignActiveNotification, object: nil)
            center.addObserver(self, selector: #selector(closing), name: NSWindow.willCloseNotification, object: window)
            keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let consumed = MainActor.assumeIsolated { self?.handle(event) == true }
                return consumed ? nil : event
            }
            DispatchQueue.main.async { [weak self] in self?.changeFocus() }
        }

        @objc private func changeFocus() {
            guard let window, let library = model?.library, library.window === window else { return }
            library.followFocus()
        }

        @objc private func resign() {
            guard let window, model?.library.window === window else { return }
            model?.library.leaveForeground()
        }

        @objc private func closing() {
            guard let library = model?.library else { return }
            library.leaveForeground()
            library.releasePreview()
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window, event.window === window, window.attachedSheet == nil, NSApp.modalWindow == nil,
                  let model, !(window.firstResponder is NSTextView) else { return false }
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
            if event.keyCode == 53 && flags.isEmpty {
                window.performClose(nil)
                return true
            }
            if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "c" {
                if !event.isARepeat { model.library.copySelected(text: model.text) }
                return true
            }
            return false
        }

        func detach() {
            NotificationCenter.default.removeObserver(self)
            if let keys { NSEvent.removeMonitor(keys) }
            keys = nil
        }
    }
}
