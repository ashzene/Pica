import AppKit
import UniformTypeIdentifiers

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
        switch self {
        case .file(let url):
            guard url.isFileURL else { throw PictureError.invalid }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            image = try ImportedImage.decode(data, name: name, remaining: remaining)
        case .clipboard(let data):
            image = try ImportedImage.decode(data, name: name, remaining: remaining)
        }
        return Picture(name: name, raster: image.raster, kind: .file,
                       calibration: Calibration(pixelsPerPoint: image.scale), scaleHint: image.scaleHint)
    }
}

/// Read sequentially to cap the number of full-size allocations. Never downsample to make an image fit.
struct ImageBatch: Sendable {
    var pictures: [Picture] = []
    var failures: [String] = []

    init(_ requests: [ImageRequest], remaining: Int) {
        var limit = remaining
        for request in requests {
            do {
                let picture = try autoreleasepool { try request.read(remaining: limit) }
                pictures.append(picture)
                limit -= picture.raster.byteCount
            } catch {
                failures.append(request.name + " — " + error.localizedDescription)
            }
        }
    }
}

extension RulerModel {
    func openImage() {
        guard ready else { return }
        showMain()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "Choose one or more images at their original resolution."
        if panel.runModal() == .OK { load(files: panel.urls) }
    }

    func load(files: [URL]) {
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
            notice = Notice(title: "No image found", message: "Copy a screenshot or image files, then paste here.")
        }
    }

    /// Finder can deliver one open event per file. Drain subsequent arrivals before selecting the first image.
    func enqueue(_ inputs: [ImageRequest]) {
        guard !inputs.isEmpty, ready || isReading else { return }
        incoming.append(contentsOf: inputs)
        guard !isReading else { return }
        isReading = true
        Task { @MainActor in
            defer { isReading = false }
            var pictures: [Picture] = []
            var failures: [String] = []
            var remaining = Board.imageBudget - (personal?.bytes ?? 0)
            while !incoming.isEmpty {
                let batch = incoming
                incoming.removeAll()
                let response = await Task.detached(priority: .userInitiated) { [remaining] in
                    ImageBatch(batch, remaining: remaining)
                }.value
                pictures += response.pictures
                failures += response.failures
                remaining -= response.pictures.reduce(0) { $0 + $1.raster.byteCount }
            }
            // Release the large batch before leaving this task. The board keeps only accepted pictures.
            let added = pictures.filter { accept($0) }
            if let first = added.first {
                if added.count > 1 { personal?.show(first.id) }
                showMain()
                if failures.isEmpty {
                    announce(added.count > 1 ? "Opened \(added.count) images  ·  Switch with ⌘[ and ⌘]"
                             : "Image scale " + first.densityLabel + " · Change in Scale")
                }
            }
            if !failures.isEmpty {
                let summary = failures.prefix(3).joined(separator: "\n\n")
                let more = failures.count > 3 ? "\n\nAnd \(failures.count - 3) more." : ""
                let title = added.isEmpty ? "Couldn’t open images" : "Opened \(added.count) of \(added.count + failures.count) images"
                notice = Notice(title: title, message: summary + more)
            }
        }
    }
}
