import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Only the small header is needed to list a capture, even on a 6K display.
struct LibraryItem: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let created: Date
    let width: Int
    let height: Int
    let scale: CGFloat
    let lineCount: Int

    var dimensions: String { "\(width) × \(height) px" }
}

/// One directory per deliberate save. A completed item contains a lossless
/// editable document, a transparent ink layer and a small list thumbnail.
/// The final rename is on the same volume, so a failed write stays invisible.
struct LibraryStore: Sendable {
    let directory: URL

    private func url(_ id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    func insert(_ screen: MarkedScreen, now: Date = Date()) throws -> LibraryItem {
        let item = LibraryItem(id: UUID(), created: now, width: screen.source.width, height: screen.source.height,
                               scale: screen.scale, lineCount: screen.set.journal.readings.count)
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let staging = directory.appending(path: ".writing-" + item.id.uuidString, directoryHint: .isDirectory)
        try manager.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            try autoreleasepool { try screen.set.encode().write(to: staging.appending(path: "Image.picaset")) }
            try autoreleasepool { try screen.marks.png(scale: screen.scale).write(to: staging.appending(path: "Marks.png")) }
            try screen.render(maxDimension: 420).png(scale: 1).write(to: staging.appending(path: "Preview.png"))
            try JSONEncoder().encode(item).write(to: staging.appending(path: "Info.json"))
            try manager.moveItem(at: staging, to: url(item.id))
            return item
        } catch {
            try? manager.removeItem(at: staging)
            throw error
        }
    }

    func list() throws -> [LibraryItem] {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
        } catch CocoaError.fileReadNoSuchFile { return [] }
        return urls.compactMap { dir -> LibraryItem? in
            guard let id = UUID(uuidString: dir.lastPathComponent), id.uuidString == dir.lastPathComponent,
                  let item = try? header(id) else { return nil }
            return item
        }.sorted { $0.created == $1.created ? $0.id.uuidString > $1.id.uuidString : $0.created > $1.created }
    }

    private func header(_ id: UUID) throws -> LibraryItem {
        let dir = url(id)
        let values = try dir.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw MeasurementFileError.invalid }
        let info = try read(dir.appending(path: "Info.json"), limit: 4096)
        let item = try JSONDecoder().decode(LibraryItem.self, from: info)
        try Raster.checkSize(width: item.width, height: item.height)
        guard item.id == id, item.lineCount > 0, item.scale.isFinite, item.scale > 0, item.scale <= 16 else {
            throw MeasurementFileError.invalid
        }
        return item
    }

    private func read(_ url: URL, limit: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true, let count = values.fileSize,
              count > 0, count <= limit else { throw MeasurementFileError.invalid }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }

    private func png(_ url: URL, maxWidth: Int, maxHeight: Int) throws -> Raster {
        let data = try read(url, limit: maxWidth * maxHeight * 5 + 64 * 1024)
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(src) as String? == UTType.png.identifier, CGImageSourceGetCount(src) == 1,
              let info = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0, width <= maxWidth,
              let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0, height <= maxHeight,
              let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw MeasurementFileError.invalid }
        return try Raster(image)
    }

    func thumbnail(_ item: LibraryItem) throws -> Raster {
        try png(url(item.id).appending(path: "Preview.png"), maxWidth: 420, maxHeight: 420)
    }

    func load(_ item: LibraryItem) throws -> MarkedScreen {
        guard try header(item.id) == item else { throw MeasurementFileError.invalid }
        let dir = url(item.id)
        let data = try read(dir.appending(path: "Image.picaset"), limit: MeasurementSet.maximumBytes)
        let set = try MeasurementSet(data: data, remaining: item.width * item.height * 4)
        let marks = try png(dir.appending(path: "Marks.png"), maxWidth: item.width, maxHeight: item.height)
        guard marks.width == item.width, marks.height == item.height,
              set.journal.readings.count == item.lineCount else { throw MeasurementFileError.invalid }
        return try MarkedScreen(set: set, marks: marks, scale: item.scale)
    }

    func remove(_ item: LibraryItem) throws {
        guard try header(item.id) == item else { throw MeasurementFileError.invalid }
        try FileManager.default.removeItem(at: url(item.id))
    }
}
