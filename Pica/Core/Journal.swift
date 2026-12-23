import Foundation

struct Reading: Identifiable, Equatable, Sendable {
    let id: Int
    let source: UUID
    var line: Segment
    var name: String = ""
    var tag: String { Readout.tag(id) }
    var title: String { name.isEmpty ? "Line " + tag : name }
}

/// A design requirement such as 20 pt. Evaluate it in the source image's scale
/// even when the current readout has been switched to a different unit.
struct TargetLength: Equatable, Sendable {
    let amount: CGFloat
    let unit: RulerUnit

    init?(_ amount: CGFloat, unit: RulerUnit) {
        guard amount.isFinite, (0.000001...1_000_000).contains(amount) else { return nil }
        self.amount = amount
        self.unit = unit
    }

    var title: String { Readout.length(amount, unit: unit, digits: 6) }

    func value(in displayUnit: RulerUnit, scale: Calibration) -> CGFloat? {
        guard let pixels = scale.pixelsPerUnit(unit) else { return nil }
        if unit == displayUnit { return amount }
        return scale.convert(amount * pixels, to: displayUnit)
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
    private(set) var nextID = 1
    private(set) var selectedID: Int?
    private(set) var fixedID: Int?
    private(set) var target: TargetLength?

    var selection: Reading? { reading(selectedID) }
    var fixed: Reading? { reading(fixedID) }
    var referenceForNext: Reading? { target == nil ? (fixed ?? readings.last) : nil }

    func reading(_ id: Int?) -> Reading? {
        guard let id else { return nil }
        return readings.first { $0.id == id }
    }

    func reference(for id: Int) -> Reading? {
        guard target == nil, let index = readings.firstIndex(where: { $0.id == id }) else { return nil }
        if let fixed { return fixed.id == id ? nil : fixed }
        return index == 0 ? nil : readings[index - 1]
    }

    func comparison(for reading: Reading, unit: RulerUnit, scale: (UUID) -> Calibration?) -> Comparison? {
        guard let calibration = scale(reading.source),
              let measured = calibration.convert(reading.line.length, to: unit) else { return nil }
        if let target {
            guard let value = target.value(in: unit, scale: calibration) else { return nil }
            return Comparison(reference: target.title, value: value, difference: Readout.delta(measured, value))
        }
        guard let reference = reference(for: reading.id),
              let value = scale(reference.source)?.convert(reference.line.length, to: unit) else { return nil }
        return Comparison(reference: reference.tag, value: value, difference: Readout.delta(measured, value))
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
    mutating func add(_ line: Segment, source: UUID, name: String = "") -> Reading? {
        guard line.length.isFinite, line.length > 0 else { return nil }
        let added = Reading(id: nextID, source: source, line: line, name: name)
        nextID += 1
        readings.append(added)
        selectedID = added.id
        return added
    }

    mutating func revise(_ id: Int, line: Segment) {
        guard line.length.isFinite, line.length > 0,
              let index = readings.firstIndex(where: { $0.id == id }) else { return }
        readings[index].line = line
        selectedID = id
    }

    mutating func rename(_ id: Int, name: String) {
        guard let index = readings.firstIndex(where: { $0.id == id }) else { return }
        readings[index].name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))
    }

    mutating func remove(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        readings.removeAll { ids.contains($0.id) }
        if let fixedID, ids.contains(fixedID) { self.fixedID = nil }
        if let selectedID, ids.contains(selectedID) { self.selectedID = readings.last?.id }
        if readings.isEmpty { nextID = 1 }
    }
}

/// Snapshots contain only numbers and names, never image buffers.
struct History {
    private var past: [Journal] = []
    private var future: [Journal] = []
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }

    mutating func record(_ journal: Journal) {
        past.append(journal)
        if past.count > 100 { past.removeFirst() }
        future.removeAll()
    }

    mutating func undo(_ current: Journal) -> Journal {
        guard let prior = past.popLast() else { return current }
        future.append(current)
        return prior
    }

    mutating func redo(_ current: Journal) -> Journal {
        guard let next = future.popLast() else { return current }
        past.append(current)
        return next
    }
}
