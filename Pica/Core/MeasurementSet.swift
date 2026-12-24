import Foundation
import ImageIO
import UniformTypeIdentifiers

enum MeasurementFileError: LocalizedError {
    case empty, invalid, version, tooLarge, image

    var errorDescription: String? {
        switch self {
        case .empty: "Select at least one image to save."
        case .invalid: "This measurement set is incomplete or damaged."
        case .version: "This measurement set requires a newer version of Pica."
        case .tooLarge: "This set is too large to open. Try saving fewer images in one set."
        case .image: "Pica couldn’t preserve an image at its original pixel dimensions."
        }
    }
}

/// A self-contained, opt-in snapshot. It contains no URLs, bookmarks, undo
/// history, original file metadata or images outside the explicit selection.
struct MeasurementSet: Sendable {
    static let fileExtension = "picaset"
    static let maximumBytes = Board.imageBudget + 32 * 1024 * 1024
    let pictures: [Picture]
    let currentID: UUID
    let journal: Journal
    let activeEnd: Segment.End
    let unit: RulerUnit
    var byteCount: Int { pictures.reduce(0) { $0 + $1.raster.byteCount } }

    @MainActor
    init(_ board: Board, unit: RulerUnit, including ids: Set<UUID>, lines: Set<Int>? = nil,
         currentFrame: Raster? = nil) throws {
        let included = board.pictures.filter { ids.contains($0.id) }
        guard let first = included.first else { throw MeasurementFileError.empty }
        if let currentFrame {
            guard included.count == 1, first.kind == .capture, first.raster.size == currentFrame.size else {
                throw PictureError.differentScale
            }
            pictures = [first.withPixels(from: currentFrame)]
        } else {
            pictures = included
        }
        let current = ids.contains(board.currentID) ? board.currentID : first.id
        currentID = current
        var journal = board.journal
        journal.remove(Set(journal.readings.filter {
            !ids.contains($0.source) || lines?.contains($0.id) == false
        }.map(\.id)))
        if current != board.currentID || journal.selectedID != board.journal.selectedID {
            journal.select(journal.readings.last { $0.source == current }?.id)
        }
        self.journal = journal
        activeEnd = current == board.currentID && journal.selectedID == board.journal.selectedID ? board.activeEnd : .end
        self.unit = unit
    }

    /// Indices are local to this document. Reopening a duplicate issues fresh
    /// picture IDs so its calibration and selection can never affect the original.
    private struct Contents: Codable {
        let version: Int
        let images: [SavedImage]
        let lines: [SavedLine]
        let currentIndex: Int
        let activeEnd: Segment.End
        let selection: Int?
        let reference: Int?
        let target: TargetLength?
        let unit: RulerUnit
    }

    private struct SavedLine: Codable {
        let id: Int
        let imageIndex: Int
        let name: String
        let segment: Segment
    }

    private struct SavedImage: Codable {
        let name: String
        /// Absent in earlier files. Treat unmarked names as the user's text,
        /// even when the file happens to be called "Clipboard" or "Window".
        let generatedName: Bool?
        let calibration: Calibration
        let checked: Bool
        let png: Data

        init(_ picture: Picture) throws {
            name = picture.name
            generatedName = picture.usesSystemName ? true : nil
            calibration = picture.calibration
            checked = !picture.needsScaleCheck
            let bytes = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
            else { throw MeasurementFileError.image }
            CGImageDestinationAddImage(dest, picture.raster.image, nil)
            guard CGImageDestinationFinalize(dest) else { throw MeasurementFileError.image }
            png = bytes as Data
        }

        func decode(remaining: Int) throws -> Picture {
            guard !name.isEmpty, name.utf8.count <= 4096, !name.contains("/"), calibration.isValid,
                  let source = CGImageSourceCreateWithData(png as CFData, nil),
                  CGImageSourceGetType(source) as String? == UTType.png.identifier,
                  CGImageSourceGetStatus(source) == .statusComplete, CGImageSourceGetCount(source) == 1
            else { throw MeasurementFileError.invalid }
            let image = try ImportedImage.decode(png, name: name, remaining: remaining)
            return Picture(name: name, raster: image.raster, kind: .file, calibration: calibration,
                           scaleHint: checked ? "Saved in Pica" : "Saved estimate · verify scale",
                           verified: checked, hasGeneratedName: generatedName ?? false)
        }
    }

    func encode() throws -> Data {
        let positions = Dictionary(uniqueKeysWithValues: pictures.enumerated().map { ($1.id, $0) })
        guard let index = positions[currentID] else { throw MeasurementFileError.invalid }
        let lines = try journal.readings.map { item -> SavedLine in
            guard let position = positions[item.source] else { throw MeasurementFileError.invalid }
            return SavedLine(id: item.id, imageIndex: position, name: item.name, segment: item.line)
        }
        let images = try pictures.map { picture in try autoreleasepool { try SavedImage(picture) } }
        let document = Contents(version: 1, images: images, lines: lines, currentIndex: index, activeEnd: activeEnd,
                                selection: journal.selectedID, reference: journal.fixedID,
                                target: journal.target, unit: unit)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let data = try encoder.encode(document)
        guard data.count <= Self.maximumBytes else { throw MeasurementFileError.tooLarge }
        return data
    }

    init(data: Data, remaining: Int = Board.imageBudget) throws {
        guard data.count <= Self.maximumBytes else { throw MeasurementFileError.tooLarge }
        guard data.starts(with: "bplist00".utf8),
              let file = try? PropertyListDecoder().decode(Contents.self, from: data) else {
            throw MeasurementFileError.invalid
        }
        guard file.version == 1 else { throw MeasurementFileError.version }
        guard file.images.indices.contains(file.currentIndex) else { throw MeasurementFileError.invalid }
        var budget = min(remaining, Board.imageBudget)
        let images = try file.images.map { saved in
            let picture = try autoreleasepool { try saved.decode(remaining: budget) }
            budget -= picture.raster.byteCount
            return picture
        }
        let current = images[file.currentIndex].id
        let readings = try file.lines.map { saved -> Reading in
            guard images.indices.contains(saved.imageIndex) else { throw MeasurementFileError.invalid }
            let picture = images[saved.imageIndex]
            let size = picture.raster.size
            let line = saved.segment
            guard line.length.isFinite, line.length > 0, line.start == line.start.clamped(to: size),
                  line.end == line.end.clamped(to: size) else { throw MeasurementFileError.invalid }
            return Reading(id: saved.id, source: picture.id, line: line, name: saved.name)
        }
        guard let journal = Journal(restoring: readings, selectedID: file.selection, fixedID: file.reference,
                                    target: file.target),
              journal.selection == nil || journal.selection?.source == current else { throw MeasurementFileError.invalid }
        pictures = images
        currentID = current
        self.journal = journal
        activeEnd = file.activeEnd
        unit = file.unit
    }

    init(url: URL, remaining: Int) throws {
        guard url.isFileURL else { throw MeasurementFileError.invalid }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard info.isRegularFile == true, let size = info.fileSize else { throw MeasurementFileError.invalid }
        guard size <= Self.maximumBytes else { throw MeasurementFileError.tooLarge }
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe), remaining: remaining)
    }
}
