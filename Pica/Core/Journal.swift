import Foundation

struct Reading: Identifiable, Equatable, Sendable {
    let id: Int
    let source: UUID
    var line: Segment
    var name: String = ""
    var studyLabel = false
    var tag: String { Readout.tag(id) }
    var title: String { name.isEmpty ? "Line " + tag : name }
}

/// A design requirement such as 20 pt. Evaluate it in the source image's scale
/// even when the current readout has been switched to a different unit.
struct TargetLength: Equatable, Sendable, Codable {
    let amount: CGFloat
    let unit: RulerUnit
    let vertical: CGFloat?

    init?(_ amount: CGFloat, unit: RulerUnit, vertical: CGFloat? = nil) {
        let allowed: ClosedRange<CGFloat> = 0.000001...1_000_000
        guard allowed.contains(amount), vertical.map(allowed.contains) ?? true else { return nil }
        self.amount = amount
        self.unit = unit
        self.vertical = vertical
    }

    var title: String {
        if let vertical {
            return Readout.number(amount, digits: 6) + " × " + Readout.length(vertical, unit: unit, digits: 6)
        }
        return Readout.length(amount, unit: unit, digits: 6)
    }

    /// With two targets, direction is meaningful only on an exact axis. A diagonal
    /// still has a length, but it must not quietly inherit an unrelated design rule.
    func amount(for line: Segment) -> CGFloat? {
        guard let vertical else { return amount }
        if line.dx == 0 { return vertical }
        if line.dy == 0 { return amount }
        return nil
    }

    func label(for line: Segment) -> String? {
        amount(for: line).map { Readout.length($0, unit: unit, digits: 6) }
    }

    func difference(for line: Segment, in displayUnit: RulerUnit, scale: Calibration) -> CGFloat? {
        guard let factor = scale.pixelsPerUnit(unit), let length = amount(for: line) else { return nil }
        return scale.convert(Readout.delta(line.length, length * factor), to: displayUnit)
    }

    func value(for line: Segment, in displayUnit: RulerUnit, scale: Calibration) -> CGFloat? {
        guard let pixels = scale.pixelsPerUnit(unit), let length = amount(for: line) else { return nil }
        if unit == displayUnit { return length }
        return scale.convert(length * pixels, to: displayUnit)
    }
}

struct Comparison: Equatable, Sendable {
    let reference: String
    let value: CGFloat
    let difference: CGFloat
    var percentage: CGFloat? { value > 0 ? difference / value * 100 : nil }
}

/// A journal can span several captures. Always convert each line with its own scale
/// before comparing. A missing calibration must never silently count as zero.
struct Journal: Equatable, Sendable {
    private(set) var readings: [Reading] = []
    // Line tags start over at A after the last deletion. Undo also restores
    // this in-memory identity so reused tags can never share a live overlay.
    private(set) var sequenceID = UUID()
    private(set) var nextID = 1
    private(set) var selectedID: Int?
    private(set) var fixedID: Int?
    private(set) var target: TargetLength?

    init() {}

    /// Reconstruct the current measurements only. Deleted lines and undo history
    /// must not reappear in a saved document.
    init?(restoring items: [Reading], selectedID: Int?, fixedID: Int?, target: TargetLength?) {
        var previous = 0
        for item in items {
            guard item.id > previous, item.id < Int.max / 2, item.name.count <= 64 else { return nil }
            previous = item.id
        }
        guard selectedID == nil || items.contains(where: { $0.id == selectedID }),
              fixedID == nil || items.contains(where: { $0.id == fixedID }) else { return nil }
        if let target {
            guard fixedID == nil, TargetLength(target.amount, unit: target.unit, vertical: target.vertical) != nil
            else { return nil }
        }
        readings = items
        nextID = previous + 1
        self.selectedID = selectedID
        self.fixedID = fixedID
        self.target = target
    }

    var selection: Reading? { reading(selectedID) }
    var fixed: Reading? { reading(fixedID) }
    var referenceForNext: Reading? { target == nil ? (fixed ?? readings.last) : nil }

    // IDs are strictly increasing, including after a file is reopened.
    // Usually the ID gives the row directly. Deletions can leave gaps.
    private func index(for id: Int) -> Int? {
        guard id > 0, id < nextID else { return nil }
        if id <= readings.count, readings[id - 1].id == id { return id - 1 }
        var low = 0, high = min(id, readings.count)
        while low < high {
            let mid = low + (high - low) / 2
            let current = readings[mid].id
            if current == id { return mid }
            if current < id { low = mid + 1 }
            else { high = mid }
        }
        return nil
    }

    func reading(_ id: Int?) -> Reading? {
        guard let id, let index = index(for: id) else { return nil }
        return readings[index]
    }

    func reference(for id: Int) -> Reading? {
        // A live preview uses exactly the next identifier, without committing it.
        if id == nextID { return referenceForNext }
        guard target == nil, let index = index(for: id) else { return nil }
        if let fixed { return fixed.id == id ? nil : fixed }
        return index == 0 ? nil : readings[index - 1]
    }

    func comparison(for reading: Reading, unit: RulerUnit, scale: (UUID) -> Calibration?) -> Comparison? {
        guard let calibration = scale(reading.source) else { return nil }
        if let target {
            guard let value = target.value(for: reading.line, in: unit, scale: calibration),
                  let difference = target.difference(for: reading.line, in: unit, scale: calibration),
                  let caption = target.label(for: reading.line) else { return nil }
            return Comparison(reference: caption, value: value, difference: difference)
        }
        guard let reference = reference(for: reading.id), let other = scale(reference.source),
              let value = other.convert(reference.line.length, to: unit),
              let difference = calibration.difference(reading.line.length, from: reference.line.length,
                                                       scale: other, in: unit) else { return nil }
        return Comparison(reference: reference.tag, value: value, difference: difference)
    }

    mutating func select(_ id: Int?) { selectedID = reading(id)?.id }

    mutating func useReference(_ id: Int?) {
        target = nil
        fixedID = reading(id)?.id
    }

    mutating func useTarget(_ value: TargetLength) {
        fixedID = nil
        target = value
    }

    @discardableResult
    mutating func add(_ line: Segment, source: UUID, name: String = "", studyLabel: Bool = false) -> Reading? {
        guard line.length.isFinite, line.length > 0 else { return nil }
        let added = Reading(id: nextID, source: source, line: line, name: name, studyLabel: studyLabel)
        nextID += 1
        readings.append(added)
        selectedID = added.id
        return added
    }

    mutating func revise(_ id: Int, line: Segment) {
        guard line.length.isFinite, line.length > 0,
              let index = index(for: id) else { return }
        readings[index].line = line
        selectedID = id
    }

    mutating func rename(_ id: Int, name: String) {
        guard let index = index(for: id) else { return }
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
        guard readings[index].name != clean else { return }
        readings[index].name = clean
        readings[index].studyLabel = false
    }

    mutating func remove(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        readings.removeAll { ids.contains($0.id) }
        if let fixedID, ids.contains(fixedID) { self.fixedID = nil }
        if let selectedID, ids.contains(selectedID) { self.selectedID = readings.last?.id }
        if readings.isEmpty, nextID != 1 {
            sequenceID = UUID()
            nextID = 1
        }
    }

    mutating func removeSource(_ id: UUID) {
        remove(Set(readings.lazy.filter { $0.source == id }.map(\.id)))
    }

    func hasSameMeasurements(as other: Journal) -> Bool {
        fixedID == other.fixedID && target == other.target && readings == other.readings
    }
}

/// Undo stores only values. A scale correction can affect measurements on
/// other images, but undoing it must not change the current line or image.
struct History {
    struct ScaleChange {
        let source: UUID
        let restore: Picture.Scale
        let replace: Picture.Scale

        var inverse: ScaleChange { ScaleChange(source: source, restore: replace, replace: restore) }
    }

    enum Edit {
        case lines(Journal)
        case scales([ScaleChange])

        func inverse(current: Journal) -> Edit {
            switch self {
            case .lines: .lines(current)
            case .scales(let changes): .scales(changes.map(\.inverse))
            }
        }

        var isScale: Bool {
            if case .scales = self { return true }
            return false
        }
    }

    private var past: [Edit] = []
    private var future: [Edit] = []
    var undoScale: Bool { past.last?.isScale == true }
    var redoScale: Bool { future.last?.isScale == true }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    /// A snapshot that differs only in selection or next tag is not an undo step.
    /// Each stack pops from the end, so compare from newest to oldest.
    mutating func discard(_ id: UUID, current: Journal) {
        func kept(_ entries: [Edit]) -> [Edit] {
            var result: [Edit] = []
            var latest = current
            for edit in entries.reversed() {
                switch edit {
                case .scales(let changes):
                    let remaining = changes.filter { $0.source != id }
                    if !remaining.isEmpty { result.append(.scales(remaining)) }
                case .lines(var entry):
                    entry.removeSource(id)
                    if !entry.hasSameMeasurements(as: latest) {
                        result.append(.lines(entry))
                        latest = entry
                    }
                }
            }
            return result.reversed()
        }
        past = kept(past)
        future = kept(future)
    }

    mutating func record(_ edit: Edit) {
        past.append(edit)
        if past.count > 100 { past.removeFirst() }
        future.removeAll()
    }

    mutating func undo(_ current: Journal) -> Edit? {
        guard let prior = past.popLast() else { return nil }
        future.append(prior.inverse(current: current))
        return prior
    }

    mutating func redo(_ current: Journal) -> Edit? {
        guard let next = future.popLast() else { return nil }
        past.append(next.inverse(current: current))
        return next
    }
}
