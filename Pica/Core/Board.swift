import Foundation
import Observation

struct Picture: Identifiable, Sendable {
    enum Kind: Sendable { case practice, file, capture }
    fileprivate(set) var id = UUID()
    var name: String
    fileprivate(set) var raster: Raster
    let kind: Kind
    var calibration: Calibration
    var scaleHint: String
    var verified = false
    var hasGeneratedName = false
    var usesSystemName: Bool { kind == .capture || hasGeneratedName }
    var needsScaleCheck: Bool { kind == .file && !verified }

    struct Scale: Equatable {
        var calibration: Calibration
        var hint: String
        var verified: Bool
    }

    var scaleState: Scale {
        get { Scale(calibration: calibration, hint: scaleHint, verified: verified) }
        set {
            calibration = newValue.calibration
            scaleHint = newValue.hint
            verified = newValue.verified
        }
    }

    /// Pixel distances and independently calibrated ratios do not inherit an
    /// estimate of the original screen's pixels per point.
    func estimatesScale(for unit: RulerUnit) -> Bool {
        guard needsScaleCheck else { return false }
        if unit == .point { return true }
        if unit.isWeb, case .pageZoom = calibration.webScale { return true }
        return false
    }

    func withPixels(from frame: Raster) -> Self {
        var next = self
        if kind == .capture, frame.size == raster.size { next.raster = frame }
        return next
    }

    var sizeLabel: String { "\(raster.width) × \(raster.height) px" }
    var densityLabel: String { Readout.number(calibration.pixelsPerPoint) + "×" }
}

@Observable
@MainActor
final class Board: Identifiable {
    let id: UUID
    var title = "Untitled"
    var groupNumber: Int?
    var libraryCopy = false
    private(set) var hasFileName = false
    var savedUnit = RulerUnit.point
    nonisolated static let imageBudget = 384 * 1024 * 1024
    var pictureIndex: Int { pictures.firstIndex { $0.id == currentID } ?? 0 }

    func moveImage(by offset: Int) {
        let index = pictureIndex + offset
        guard pictures.indices.contains(index) else { return }
        show(pictures[index].id)
    }

    private(set) var pictures: [Picture]
    private(set) var currentID: UUID
    private(set) var journal = Journal()
    private(set) var history = History()
    /// An in-memory selection shortcut only. No picture, extra journal or file metadata.
    var lastLiveGroup: Set<Int> = []
    var activeEnd: Segment.End = .end
    var highlightedID: Int?
    var selected: Reading? { journal.selection }
    var visible: [Reading] { journal.readings.filter { $0.source == currentID } }
    var current: Picture { picture(currentID) ?? pictures[0] }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var bytes: Int { pictures.reduce(0) { $0 + $1.raster.byteCount } }

    init(_ first: Picture, id: UUID = UUID()) {
        self.id = id
        pictures = [first]
        currentID = first.id
    }

    init(_ set: MeasurementSet, title: String) {
        id = UUID()
        self.title = title
        hasFileName = true
        pictures = set.pictures
        currentID = set.currentID
        journal = set.journal
        activeEnd = set.activeEnd
        savedUnit = set.unit
    }

    func picture(_ id: UUID) -> Picture? { pictures.first { $0.id == id } }
    /// Only the app's own generated practice artwork is translated. Keep
    /// the image identity, selection, undo stack, targets and original grid.
    func translateStudy(_ raster: Raster) {
        guard pictures.count == 1, pictures[0].kind == .practice,
              pictures[0].raster.size == raster.size else { return }
        pictures[0].raster = raster
    }
    func scale(_ id: UUID) -> Calibration? { picture(id)?.calibration }

    func updateScale(_ calibration: Calibration, for source: UUID? = nil, confirmingPoints: Bool = true) {
        guard let index = pictures.firstIndex(where: { $0.id == (source ?? currentID) }) else { return }
        let before = pictures[index].scaleState
        var after = before
        after.calibration = calibration
        if calibration.pixelsPerPoint != before.calibration.pixelsPerPoint {
            after.hint = "Set manually"
            after.verified = true
        } else if confirmingPoints && pictures[index].needsScaleCheck {
            after.hint = "Confirmed in Pica"
            after.verified = true
        }
        guard before != after else { return }
        history.record(.scales([History.ScaleChange(source: pictures[index].id, restore: before, replace: after)]))
        pictures[index].scaleState = after
    }

    /// Apply the same browser setting to the captures from one live session.
    /// One undo reverses the whole choice without touching any pixel positions.
    func setPageZoom(_ factor: CGFloat, for sources: Set<UUID>) {
        guard (0.01...100).contains(factor) else { return }
        var changes: [History.ScaleChange] = []
        for index in pictures.indices where sources.contains(pictures[index].id) {
            let before = pictures[index].scaleState
            var after = before
            after.calibration.webScale = .pageZoom(factor)
            guard before != after else { continue }
            changes.append(History.ScaleChange(source: pictures[index].id, restore: before, replace: after))
            pictures[index].scaleState = after
        }
        if !changes.isEmpty { history.record(.scales(changes)) }
    }

    /// The image changes independently of geometric undo. Never keep old
    /// full-display frames in the edit history or overwrite an imported image.
    func updateBackdrop(for source: UUID, with frame: Raster) {
        guard let i = pictures.firstIndex(where: { $0.id == source }),
              pictures[i].kind == .capture, pictures[i].raster.size == frame.size,
              pictures[i].raster !== frame else { return }
        pictures[i].raster = frame
    }

    func append(_ picture: Picture, select: Bool = true) {
        pictures.append(picture)
        if select { show(picture.id) }
    }

    /// Release this buffer. Undo can still revisit every edit on the remaining pictures.
    func closeCurrent() {
        guard pictures.count > 1 else { return }
        let id = currentID
        let index = pictureIndex
        journal.removeSource(id)
        pictures.remove(at: index)
        show(pictures[min(index, pictures.count - 1)].id)
        history.discard(id, current: journal)
    }

    func show(_ id: UUID) {
        guard picture(id) != nil else { return }
        currentID = id
        journal.select(visible.last?.id)
        activeEnd = .end
        highlightedID = nil
    }

    func select(_ id: Int?, end: Segment.End = .end) {
        journal.select(id)
        activeEnd = end
        if let selected { currentID = selected.source }
    }

    func length(_ reading: Reading, in unit: RulerUnit) -> CGFloat? {
        scale(reading.source)?.convert(reading.line.length, to: unit)
    }

    func comparison(_ reading: Reading, in unit: RulerUnit) -> Comparison? {
        journal.comparison(for: reading, unit: unit, scale: scale)
    }

    func lengthRange(in unit: RulerUnit) -> CGFloat? {
        guard let first = journal.readings.first, let initial = length(first, in: unit) else { return nil }
        var high = (first, initial), low = high
        for line in journal.readings.dropFirst() {
            guard let value = length(line, in: unit) else { return nil }
            if value > high.1 { high = (line, value) }
            if value < low.1 { low = (line, value) }
        }
        guard let reference = scale(low.0.source) else { return nil }
        return scale(high.0.source)?.difference(high.0.line.length, from: low.0.line.length,
                                                scale: reference, in: unit)
    }

    /// The reference can belong to another screenshot. Its estimated point
    /// scale still matters when the displayed image is from a known display.
    func scaleToVerify(for reading: Reading, in unit: RulerUnit) -> Reading? {
        if let picture = picture(reading.source) {
            if picture.estimatesScale(for: unit) { return reading }
            if let goal = journal.target, goal.amount(for: reading.line) != nil,
               picture.estimatesScale(for: goal.unit) { return reading }
        }
        if let reference = journal.reference(for: reading.id),
           picture(reference.source)?.estimatesScale(for: unit) == true { return reference }
        return nil
    }

    struct DifferenceSummary {
        let line: Reading
        let difference: CGFloat
        let compared: Int
        let total: Int
        let unverified: Reading?

        var allMatch: Bool { compared == total && difference == 0 && unverified == nil }
    }

    /// Judge each measurement against its own applicable target or the shared
    /// reference. Preserve the sign of the largest deviation and break ties by
    /// measurement order. Uncalibrated or diagonal lines are never a match.
    func differenceSummary(in unit: RulerUnit) -> DifferenceSummary? {
        guard journal.target != nil || journal.fixedID != nil else { return nil }
        var farthest: Reading?
        var unverified: Reading?
        if let base = journal.fixed, picture(base.source)?.estimatesScale(for: unit) == true { unverified = base }
        var difference: CGFloat = 0
        var compared = 0
        var total = 0
        for reading in journal.readings where reading.id != journal.fixedID {
            total += 1
            guard let result = comparison(reading, in: unit) else { continue }
            compared += 1
            if unverified == nil, let picture = picture(reading.source),
               picture.estimatesScale(for: unit) || journal.target.map({ picture.estimatesScale(for: $0.unit) }) == true {
                unverified = reading
            }
            if farthest == nil || abs(result.difference) > abs(difference) {
                farthest = reading
                difference = result.difference
            }
        }
        guard let farthest else { return nil }
        return DifferenceSummary(line: farthest, difference: difference, compared: compared,
                                 total: total, unverified: unverified)
    }

    func change(_ edit: (inout Journal) -> Void) {
        var next = journal
        edit(&next)
        guard next != journal else { return }
        history.record(.lines(journal))
        // A new edit after Undo can reuse a line number from the previous group.
        if next.nextID != journal.nextID { lastLiveGroup.removeAll() }
        journal = next
    }

    /// A live measurement may land on a different image. Record the old
    /// selection before switching, so Undo returns to the preceding line.
    func add(_ line: Segment, on source: UUID? = nil, name: String = "", studyLabel: Bool = false) {
        let id = source ?? currentID
        guard id == currentID || picture(id) != nil else { return }
        change { $0.add(line, source: id, name: name, studyLabel: studyLabel) }
        if source != nil, selected?.source == id {
            currentID = id
            highlightedID = nil
        }
        activeEnd = .end
    }

    func setReference(_ id: Int?) { change { $0.useReference(id) } }
    func setTarget(_ value: TargetLength) { change { $0.useTarget(value) } }
    func toggleReference(_ id: Int) { setReference(journal.fixedID == id ? nil : id) }

    func nudge(dx: CGFloat, dy: CGFloat) {
        guard let selected else { return }
        var line = selected.line
        let point = line[activeEnd]
        line[activeEnd] = CGPoint(x: point.x + dx, y: point.y + dy).clamped(to: current.raster.size)
        change { $0.revise(selected.id, line: line) }
    }

    func remove(_ id: Int) {
        change { $0.remove([id]) }
        if selected?.source != currentID { journal.select(visible.last?.id) }
    }

    func clear() {
        change { journal in
            let target = journal.target
            journal = Journal()
            if let target { journal.useTarget(target) }
        }
    }

    func undo() { apply(history.undo(journal)) }
    func redo() { apply(history.redo(journal)) }

    private func apply(_ edit: History.Edit?) {
        switch edit {
        case .lines(let previous):
            journal = previous
            if let selected { currentID = selected.source }
        case .scales(let changes):
            for change in changes {
                if let index = pictures.firstIndex(where: { $0.id == change.source }) {
                    pictures[index].scaleState = change.restore
                }
            }
        case nil: break
        }
    }
}

/// The document's pixel provider is its large allocation. An inactive group
/// keeps the rest of its state, including undo, IDs and calibration, as values.
extension Board {
    struct Packed {
        private struct Frame {
            let id: UUID
            let pixels: Raster.Packed
            let name: String
            let kind: Picture.Kind
            let scale: Picture.Scale
            let generated: Bool

            init(_ picture: Picture) throws {
                id = picture.id
                pixels = try Raster.Packed(picture.raster)
                name = picture.name
                kind = picture.kind
                scale = picture.scaleState
                generated = picture.hasGeneratedName
            }

            func unpack() throws -> Picture {
                var picture = Picture(name: name, raster: try pixels.unpack(), kind: kind,
                                      calibration: scale.calibration, scaleHint: scale.hint,
                                      verified: scale.verified, hasGeneratedName: generated)
                picture.id = id
                return picture
            }
        }

        let id: UUID
        let title: String
        let groupNumber: Int?
        private let libraryCopy: Bool
        private let hasFileName: Bool
        private let frames: [Frame]
        private let currentID: UUID
        private let journal: Journal
        private let history: History
        private let selectedEnd: Segment.End
        private let lastGroup: Set<Int>
        private let unit: RulerUnit
        var lineCount: Int { journal.readings.count }
        var byteCount: Int { frames.reduce(0) { $0 + $1.pixels.data.count } }

        @MainActor init(_ board: Board) throws {
            id = board.id
            title = board.title
            groupNumber = board.groupNumber
            libraryCopy = board.libraryCopy
            hasFileName = board.hasFileName
            frames = try board.pictures.map { item in try autoreleasepool { try Frame(item) } }
            currentID = board.currentID
            journal = board.journal
            history = board.history
            selectedEnd = board.activeEnd
            lastGroup = board.lastLiveGroup
            unit = board.savedUnit
        }

        @MainActor func unpack() throws -> Board {
            let pictures = try frames.map { try $0.unpack() }
            guard let first = pictures.first, pictures.contains(where: { $0.id == currentID }) else {
                throw PictureError.invalid
            }
            let board = Board(first, id: id)
            board.title = title
            board.groupNumber = groupNumber
            board.libraryCopy = libraryCopy
            board.hasFileName = hasFileName
            board.pictures = pictures
            board.currentID = currentID
            board.journal = journal
            board.history = history
            board.activeEnd = selectedEnd
            board.lastLiveGroup = lastGroup
            board.savedUnit = unit
            return board
        }
    }
}
