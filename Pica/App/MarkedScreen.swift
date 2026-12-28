import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A save freezes exactly one display and its committed marks together.
/// Keep the source editable without storing a second full-screen photograph.
struct MarkedScreen: Sendable {
    let set: MeasurementSet
    let marks: Raster
    let scale: CGFloat
    var source: Raster { self.set.pictures[0].raster }

    @MainActor
    init(_ session: LiveMeasurement, screen: LiveScreen, frame: Raster) throws {
        let lines = session.ink(on: screen)
        guard session.isDesktop, session.canSave, session.workingBoard === session.model.board,
              let first = lines.first, lines.allSatisfy({ $0.source == first.source }) else {
            throw PictureError.invalid
        }
        let visible = session.stillImage(on: screen) ?? frame
        guard visible.size == screen.pixels else { throw PictureError.differentScale }
        try self.init(model: session.model, frame: visible, scale: screen.scale, lines: lines, replacing: true,
                      activeID: session.readout?.reading.id)
    }

    /// Never start a stream just to save a past measurement. Reuse the
    /// image the user is editing, even when the desktop has since changed.
    @MainActor
    init(reviewing model: RulerModel) throws {
        let picture = model.board.current
        try self.init(model: model, frame: picture.raster, scale: picture.calibration.pixelsPerPoint,
                      lines: model.board.visible, replacing: false, activeID: model.board.selected?.id)
    }

    @MainActor
    private init(model: RulerModel, frame: Raster, scale: CGFloat, lines: [Reading], replacing: Bool,
                 activeID: Int?) throws {
        guard let first = lines.first, Calibration.pointScaleRange.contains(scale) else {
            throw MeasurementFileError.invalid
        }
        let factor = replacing ? scale : Annotations.exportScale(for: scale)
        let bounds = CGRect(x: 0, y: 0, width: frame.size.width / factor, height: frame.size.height / factor)
        set = try MeasurementSet(model.board, unit: model.unit, including: [first.source],
                                 lines: Set(lines.map(\.id)), currentFrame: replacing ? frame : nil)
        self.scale = scale
        marks = try Raster(width: frame.width, height: frame.height) { context in
            context.translateBy(x: 0, y: frame.size.height)
            context.scaleBy(x: factor, y: -factor)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            let viewport = Viewport(size: frame.size, bounds: bounds, scale: 1 / factor, origin: .zero)
            var pen = Annotations(viewport: viewport, bounds: bounds, raster: frame, labelFontSize: 13, alignCallouts: true)
            _ = pen.screenLines(lines, model: model)
            pen.angle(AngleMark(in: lines, activeID: activeID, fixedID: model.board.journal.fixedID), model: model)
        }
    }

    init(set: MeasurementSet, marks: Raster, scale: CGFloat) throws {
        guard set.pictures.count == 1, set.pictures[0].raster.size == marks.size,
              Calibration.pointScaleRange.contains(scale), !set.journal.readings.isEmpty else { throw MeasurementFileError.invalid }
        self.set = set
        self.marks = marks
        self.scale = scale
    }

    func render(maxDimension: Int? = nil) throws -> Raster {
        let factor = min(1, CGFloat(maxDimension ?? Int.max) / CGFloat(max(source.width, source.height)))
        let width = max(1, Int((CGFloat(source.width) * factor).rounded()))
        let height = max(1, Int((CGFloat(source.height) * factor).rounded()))
        return try Raster(width: width, height: height) { context in
            let area = CGRect(x: 0, y: 0, width: width, height: height)
            context.interpolationQuality = factor == 1 ? .none : .high
            context.draw(source.image, in: area)
            context.draw(marks.image, in: area)
        }
    }

    func png() throws -> Data { try render().png(scale: scale) }
}

extension Raster {
    func png(scale: CGFloat) throws -> Data {
        let bytes = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            throw PictureError.allocation
        }
        let dpi = 72 * scale
        let properties = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi] as CFDictionary
        CGImageDestinationAddImage(encoder, image, properties)
        guard CGImageDestinationFinalize(encoder) else { throw PictureError.allocation }
        return bytes as Data
    }
}

extension RulerModel {
    var prefersLibrarySave: Bool {
        live == nil && !inOverlay && !isPractice && (board.groupNumber != nil || board.libraryCopy)
    }

    var canSaveReviewedScreen: Bool {
        prefersLibrarySave && ready && !board.visible.isEmpty && !library.isKey
    }

    func saveReviewedScreen() {
        guard canSaveReviewedScreen else { return }
        guard canvas?.anchor == nil, canvas?.gapHeld != true else {
            announce(text("Finish the line or press Esc before saving."), symbol: "info.circle")
            return
        }
        do { writeScreen(try MarkedScreen(reviewing: self)) }
        catch { announce(text.libraryError(error), symbol: "exclamationmark.triangle", duration: .seconds(5)) }
    }

    var canSaveScreen: Bool {
        guard let live, live.isDesktop, canRequestSave else { return false }
        return live.hasInk
    }

    func writeScreen(_ shot: MarkedScreen) {
        guard pendingSave == nil else { return }
        savingScreen = true
        let store = library.store
        let requested = Date()
        pendingSave = Task { @MainActor in
            defer { pendingSave = nil; savingScreen = false }
            do {
                let entry = try await Task.detached(priority: .userInitiated) {
                    try store.insert(shot, now: requested)
                }.value
                library.didSave(entry)
                announce(text("Saved to Library"))
                return true
            } catch {
                announce(text.libraryError(error), symbol: "exclamationmark.triangle", duration: .seconds(5))
                return false
            }
        }
    }
}
