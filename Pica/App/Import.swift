import AppKit
import UniformTypeIdentifiers

extension UTType {
    static let picaSet = UTType(exportedAs: "studio.ashzene.pica.measurement-set", conformingTo: .data)
}

enum ImageRequest: Sendable {
    case file(URL)
    case clipboard(Data)

    var name: String {
        switch self {
        case .file(let url): url.lastPathComponent
        case .clipboard: "Clipboard"
        }
    }

    func read(remaining: Int) throws -> Picture {
        let image: ImportedImage
        let fromClipboard: Bool
        switch self {
        case .file(let url):
            fromClipboard = false
            guard url.isFileURL else { throw PictureError.invalid }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            image = try ImportedImage.decode(data, name: name, remaining: remaining)
        case .clipboard(let data):
            fromClipboard = true
            image = try ImportedImage.decode(data, name: name, remaining: remaining)
        }
        return Picture(name: name, raster: image.raster, kind: .file,
                       calibration: Calibration(pixelsPerPoint: image.scale), scaleHint: image.scaleHint,
                       hasGeneratedName: fromClipboard)
    }
}

/// Read sequentially to cap the number of full-size allocations. Never downsample to make an image fit.
struct ImageBatch: Sendable {
    var pictures: [Picture] = []
    var sets: [(MeasurementSet, String)] = []
    var failures: [String] = []

    init(_ requests: [ImageRequest], remaining: Int, text: AppText = .english) {
        var limit = remaining
        for request in requests {
            do {
                if case .file(let url) = request, url.pathExtension.lowercased() == MeasurementSet.fileExtension {
                    let set = try autoreleasepool { try MeasurementSet(url: url, remaining: limit) }
                    sets.append((set, url.deletingPathExtension().lastPathComponent))
                    limit -= set.byteCount
                    continue
                }
                let picture = try autoreleasepool { try request.read(remaining: limit) }
                pictures.append(picture)
                limit -= picture.raster.byteCount
            } catch {
                let name: String
                if case .clipboard = request { name = text("Clipboard") } else { name = request.name }
                failures.append(name + " — " + text.errorMessage(error))
            }
        }
    }
}

extension RulerModel {
    func openImage() {
        guard ready else { return }
        showMain()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image, .picaSet]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = text("Choose original images or Pica measurement sets.")
        if panel.runModal() == .OK { load(files: panel.urls) }
    }

    func load(files: [URL]) {
        if live != nil, files.contains(where: \.isFileURL) { liveControl.finish() }
        enqueue(files.filter(\.isFileURL).map(ImageRequest.file))
    }

    func paste(_ pasteboard: NSPasteboard = .general) {
        guard ready else { return }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            load(files: urls)
        } else if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            enqueue([.clipboard(data)])
        } else {
            notice = Notice(title: text("No image found"), message: text("Copy a screenshot or image files, then paste here."))
        }
    }

    /// Finder can deliver one open event per file. Drain subsequent arrivals before selecting the first image.
    func enqueue(_ inputs: [ImageRequest]) {
        guard !inputs.isEmpty, ready || isReading else { return }
        // Opening even a damaged file is never a request to see the desktop.
        if meter.screen != .workspace { meter.screen = .stopped }
        incoming.append(contentsOf: inputs)
        drainImports()
    }

    /// Opening an editable library copy also uses the reader. Finder can
    /// send more files during that decode, even if there is no import task yet.
    func drainImports() {
        guard !isReading, !incoming.isEmpty else { return }
        isReading = true
        Task { @MainActor in
            defer { isReading = false }
            var pictures: [Picture] = []
            var documents: [(MeasurementSet, String)] = []
            var failures: [String] = []
            var remaining = Board.imageBudget - usedBytes
            while !incoming.isEmpty {
                let batch = incoming
                incoming.removeAll()
                let response = await Task.detached(priority: .userInitiated) { [remaining, text] in
                    ImageBatch(batch, remaining: remaining, text: text)
                }.value
                pictures += response.pictures
                documents += response.sets
                failures += response.failures
                remaining -= response.pictures.reduce(0) { $0 + $1.raster.byteCount }
                remaining -= response.sets.reduce(0) { $0 + $1.0.byteCount }
            }
            // Release the large batch before leaving this task. The board keeps only accepted pictures.
            let added = pictures.filter { accept($0) }
            if added.count > 1, let first = added.first { personal?.show(first.id) }
            for (set, title) in documents { restore(set, title: title) }
            if !documents.isEmpty || !added.isEmpty { showMeter(false) }
            if !documents.isEmpty {
                showMain()
                let count = board.journal.readings.count
                let summary = text(count == 1 ? "%@ measurement" : "%@ measurements", String(count))
                announce(text("Opened %@  ·  %@", board.title, summary))
            } else if let first = added.first {
                showMain()
                if failures.isEmpty {
                    announce(added.count > 1 ? text("Opened %@ images  ·  Switch with ⌘[ and ⌘]", String(added.count))
                             : text("Image scale %@ · Change in Scale", first.densityLabel))
                }
            }
            if !failures.isEmpty {
                let summary = failures.prefix(3).joined(separator: "\n\n")
                let more = failures.count > 3 ? "\n\n" + text("And %@ more.", String(failures.count - 3)) : ""
                let count = added.count + documents.count
                let title = count == 0 ? text("Couldn’t open files") :
                    text("Opened %@ of %@ files", String(count), String(count + failures.count))
                notice = Notice(title: title, message: summary + more)
            }
        }
    }
}
