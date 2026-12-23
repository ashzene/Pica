import Foundation
import Observation

struct Picture: Identifiable, Sendable {
    enum Kind: Sendable { case practice, file, capture }
    let id = UUID()
    var name: String
    let raster: Raster
    let kind: Kind
    var calibration: Calibration
    var scaleHint: String
    var verified = false
    var needsScaleCheck: Bool { kind == .file && !verified }

    var sizeLabel: String { "\(raster.width) × \(raster.height) px" }
    var densityLabel: String { Readout.number(calibration.pixelsPerPoint) + "×" }
}

@Observable
@MainActor
final class Board: Identifiable {
    let id = UUID()
    var title = "Untitled"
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
    var activeEnd: Segment.End = .end
    var highlightedID: Int?
    var selected: Reading? { journal.selection }
    var visible: [Reading] { journal.readings.filter { $0.source == currentID } }
    var current: Picture { picture(currentID) ?? pictures[0] }
    var canUndo: Bool { history.canUndo }
    var canRedo: Bool { history.canRedo }
    var bytes: Int { pictures.reduce(0) { $0 + $1.raster.byteCount } }

    init(_ first: Picture) {
        pictures = [first]
        currentID = first.id
    }

    init(_ set: MeasurementSet, title: String) {
        self.title = title
        pictures = set.pictures
        currentID = set.currentID
        journal = set.journal
        activeEnd = set.activeEnd
        savedUnit = set.unit
    }

    func picture(_ id: UUID) -> Picture? { pictures.first { $0.id == id } }
    func scale(_ id: UUID) -> Calibration? { picture(id)?.calibration }

    func updateScale(_ calibration: Calibration, for source: UUID? = nil) {
        guard let index = pictures.firstIndex(where: { $0.id == (source ?? currentID) }) else { return }
        if calibration.pixelsPerPoint != pictures[index].calibration.pixelsPerPoint {
            pictures[index].scaleHint = "Set manually"
        }
        pictures[index].calibration = calibration
        pictures[index].verified = true
    }

    func append(_ picture: Picture) {
        pictures.append(picture)
        show(picture.id)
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

    func change(_ edit: (inout Journal) -> Void) {
        var next = journal
        edit(&next)
        guard next != journal else { return }
        history.record(journal)
        journal = next
    }

    func add(_ line: Segment, name: String = "") {
        let id = currentID
        change { $0.add(line, source: id, name: name) }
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

    func undo() {
        journal = history.undo(journal)
        if let selected { currentID = selected.source }
    }

    func redo() {
        journal = history.redo(journal)
        if let selected { currentID = selected.source }
    }
}
