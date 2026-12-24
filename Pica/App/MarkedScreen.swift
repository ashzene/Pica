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
        guard session.isDesktop, session.canSave, let board = session.workingBoard,
              let first = lines.first, lines.allSatisfy({ $0.source == first.source }) else {
            throw PictureError.invalid
        }
        let visible = session.stillImage(on: screen) ?? frame
        guard visible.size == screen.pixels else { throw PictureError.differentScale }
        let factor = screen.scale
        let bounds = CGRect(origin: .zero, size: screen.frame.size)
        set = try MeasurementSet(board, unit: session.model.unit, including: [first.source],
                                 lines: Set(lines.map(\.id)), currentFrame: visible)
        scale = factor
        marks = try Raster(width: visible.width, height: visible.height) { context in
            context.translateBy(x: 0, y: visible.size.height)
            context.scaleBy(x: factor, y: -factor)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            _ = LiveRuler(session: session, screen: screen).draw(
                in: bounds, avoiding: nil, backing: factor, exportFrame: visible)
        }
    }

    init(set: MeasurementSet, marks: Raster, scale: CGFloat) throws {
        guard set.pictures.count == 1, set.pictures[0].raster.size == marks.size,
              scale.isFinite, scale > 0, !set.journal.readings.isEmpty else { throw MeasurementFileError.invalid }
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
                announce(text("Couldn’t save to Library. %@", text.errorMessage(error)),
                         symbol: "exclamationmark.triangle")
                return false
            }
        }
    }
}
