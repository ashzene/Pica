import AppKit
import Observation
import UniformTypeIdentifiers

struct LibraryPreview: Sendable {
    let item: LibraryItem
    let raster: Raster

    /// The view may be scaled to fit. Output always comes from the original grid.
    @MainActor func copy(to pasteboard: NSPasteboard) async throws {
        let change = pasteboard.changeCount
        let bytes = try await Task.detached(priority: .userInitiated) {
            try raster.png(scale: item.scale)
        }.value
        try Task.checkCancellation()
        guard pasteboard.changeCount == change else { throw CancellationError() }
        pasteboard.clearContents()
        guard pasteboard.setData(bytes, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
    }

    func export(to destination: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let scoped = destination.startAccessingSecurityScopedResource()
            defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
            try raster.png(scale: item.scale).write(to: destination, options: .atomic)
        }.value
    }
}

extension LibraryItem {
    var fileName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return "Pica " + formatter.string(from: created)
    }
}

/// Serialize full-size decodes. Rapid keyboard navigation must not decode
/// several desktop images in parallel, or show a stale selection.
private actor LibraryReader {
    func preview(_ item: LibraryItem, in store: LibraryStore) throws -> LibraryPreview {
        try Task.checkCancellation()
        return try autoreleasepool {
            let screen = try store.load(item)
            try Task.checkCancellation()
            return try LibraryPreview(item: item, raster: screen.render())
        }
    }
}

@MainActor @Observable
final class CaptureLibrary {
    let store: LibraryStore
    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored var reveal: (() -> Void)?
    private(set) var isKey = false
    @ObservationIgnored private var openingAboveMeter = false
    var busy = false
    var notice: Notice?
    private(set) var message: String?
    @ObservationIgnored private var messageTask: Task<Void, Never>?

    /// A request can arrive from a nonactivating panel. The library may
    /// become visible before it becomes key, behind the input surface.
    func prepareToShow(aboveMeter: Bool) {
        openingAboveMeter = aboveMeter
        updateLevel()
    }

    func followFocus() {
        isKey = window?.isKeyWindow == true
        if isKey { openingAboveMeter = false }
        updateLevel()
    }

    func leaveForeground() {
        openingAboveMeter = false
        isKey = false
        updateLevel()
    }

    private func updateLevel() {
        guard let window else { return }
        let level = isKey || openingAboveMeter ? NSWindow.Level(rawValue: LivePanel.meterLevel.rawValue + 1) : .normal
        if window.level != level { window.level = level }
    }
    private let reader = LibraryReader()
    private(set) var items: [LibraryItem] = []
    private(set) var preview: LibraryPreview?
    var selection: UUID? {
        didSet { if oldValue != selection { releasePreview() } }
    }
    var selectedItem: LibraryItem? { items.first { $0.id == selection } }
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var generation = 0

    init(directory: URL) {
        store = LibraryStore(directory: directory)
    }

    func didSave(_ item: LibraryItem) {
        revision += 1
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        selection = item.id
    }

    func reload() async throws {
        let store = store
        while true {
            let before = revision
            let entries = try await Task.detached(priority: .userInitiated) { try store.list() }.value
            try Task.checkCancellation()
            guard revision == before else { continue }
            items = entries
            if selectedItem == nil { selection = entries.first?.id }
            return
        }
    }

    func loadSelection() async throws {
        guard let item = selectedItem, preview?.item != item else { return }
        let token = generation
        let loaded = try await reader.preview(item, in: store)
        try Task.checkCancellation()
        guard token == generation, item == selectedItem else { return }
        preview = loaded
    }

    func releasePreview() {
        messageTask?.cancel()
        message = nil
        generation += 1
        preview = nil
    }

    private func confirm(_ value: String) {
        messageTask?.cancel()
        message = value
        messageTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(1.8)) } catch { return }
            self?.message = nil
        }
    }

    func perform(text: AppText, _ action: @escaping @MainActor () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do { try await action() }
            catch is CancellationError {}
            catch { notice = Notice(title: text("Pica Library"), message: text.errorMessage(error)) }
        }
    }

    func copySelected(text: AppText) {
        guard let preview else { return }
        perform(text: text) {
            try await preview.copy(to: .general)
            if self.selection == preview.item.id { self.confirm(text("Image copied")) }
        }
    }

    func exportSelected(text: AppText) {
        guard let preview, let window, window.attachedSheet == nil else { return }
        perform(text: text) {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = preview.item.fileName + ".png"
            panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            panel.prompt = text("Export")
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
            try await preview.export(to: url)
            if self.selection == preview.item.id { self.confirm(text("Exported %@", url.lastPathComponent)) }
        }
    }

    func remove(_ item: LibraryItem) async throws {
        let store = store
        try await Task.detached(priority: .userInitiated) { try store.remove(item) }.value
        revision += 1
        let index = items.firstIndex(of: item) ?? 0
        items.removeAll { $0.id == item.id }
        if selection == item.id {
            selection = items.isEmpty ? nil : items[min(index, items.count - 1)].id
        }
    }
}

extension RulerModel {
    var canShowLibrary: Bool {
        !inOverlay && live?.dragging != true && live?.popupCountdown == nil && !isCapturing && sheet == nil && mainWindow?.attachedSheet == nil
    }

    func showLibrary() {
        guard canShowLibrary else { return }
        library.prepareToShow(aboveMeter: live != nil)
        if let window = library.window, window.isVisible || window.isMiniaturized {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else { library.reveal?() }
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Opening an editable copy never mutates the saved snapshot.
    func editLibraryItem(_ item: LibraryItem) async throws {
        guard !inOverlay, !isSaving, !isReading, !isCapturing, live?.dragging != true,
              workCanvas?.anchor == nil, sheet == nil else { throw CancellationError() }
        isReading = true
        defer {
            isReading = false
            drainImports()
        }
        let store = library.store
        let file = try await Task.detached(priority: .userInitiated) { try store.load(item).set }.value
        try Task.checkCancellation()
        guard library.selectedItem == item, live?.dragging != true, workCanvas?.anchor == nil,
              !inOverlay, !isCapturing, sheet == nil else { throw CancellationError() }
        guard usedBytes + file.byteCount <= Board.imageBudget else { throw PictureError.outOfSpace }
        if live != nil { liveControl.finish() }
        restore(file, title: item.fileName, libraryCopy: true)
        showMeter(false)
    }
}
