import SwiftUI

enum Input {
    static func number(_ text: String) -> CGFloat? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite else { return nil }
        return CGFloat(value)
    }

    static func positive(_ text: String, within range: ClosedRange<CGFloat>) -> CGFloat? {
        guard let value = number(text), range.contains(value), value > 0 else { return nil }
        return value
    }

    static func exact(_ value: CGFloat) -> String {
        if value.rounded() == value { return String(format: "%.0f", Double(value)) }
        return String(Double(value))
    }
}

/// Validates the whole sheet, including an optional calibration line, before any values are committed.
struct ScaleEntry: Equatable {
    var density: String
    var zoom: String
    var font: String
    var ppi: String
    var ratio = false
    var known = ""
    var knownUnit: RulerUnit

    init(_ current: Calibration, unit: RulerUnit) {
        density = Input.exact(current.pixelsPerPoint)
        zoom = Input.exact(current.browserZoom * 100)
        font = Input.exact(current.rootFont)
        ppi = current.pixelsPerInch.map(Input.exact) ?? ""
        knownUnit = unit.isPhysical ? unit : (unit.isWeb ? .css : .point)
    }

    var base: Calibration? {
        guard let d = Input.positive(density, within: 0.01...100),
              let z = Input.positive(zoom, within: 0.0001...10_000),
              let f = Input.positive(font, within: 0.01...10_000) else { return nil }
        let p = Input.positive(ppi, within: 0.001...1_000_000)
        if !ppi.isEmpty && p == nil { return nil }
        let browserZoom = ratio ? z / d : z / 100
        guard (0.01...100).contains(browserZoom) else { return nil }
        return Calibration(pixelsPerPoint: d, browserZoom: browserZoom, rootFont: f, pixelsPerInch: p)
    }

    mutating func setRatio(_ newValue: Bool) {
        if let base { zoom = Input.exact(newValue ? base.pixelsPerCSSPixel : base.browserZoom * 100) }
        ratio = newValue
    }

    func calibrated(with pixelLength: CGFloat?) -> Calibration? {
        guard var scale = base else { return nil }
        guard !known.isEmpty else { return scale }
        guard let pixelLength, let value = Input.number(known),
              scale.calibrate(pixels: pixelLength, length: value, unit: knownUnit) else { return nil }
        // In ratio mode the user supplied an independent CSS scale. Keep it fixed
        // when correcting the image density from a known macOS point distance.
        if ratio && knownUnit == .point, let previous = base {
            let equivalent = previous.pixelsPerCSSPixel / scale.pixelsPerPoint
            guard (0.01...100).contains(equivalent) else { return nil }
            scale.browserZoom = equivalent
        }
        return scale
    }
}

struct CalibrationEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var entry: ScaleEntry

    init(model: RulerModel) {
        self.model = model
        _entry = State(initialValue: ScaleEntry(model.board.current.calibration, unit: model.unit))
    }

    var scale: Calibration? { entry.calibrated(with: model.board.selected?.line.length) }
    var missingLength: Bool { model.unit.isPhysical && scale?.pixelsPerInch == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Image Scale").font(.title2.bold())
                Text(model.board.current.name + "  ·  " + model.board.current.sizeLabel)
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }.padding(.horizontal, 20).padding(.top, 20)
            Form {
                Section {
                    HStack {
                        Text("Pixels per point")
                        Spacer()
                        ForEach(1...3, id: \.self) { n in
                            Button(String(n) + "×") { entry.density = String(n) }
                        }
                        field("Scale", $entry.density, width: 64)
                    }
                    Text(model.board.current.scaleHint + ". A 2× image has two pixels per point.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Section("Web") {
                    HStack {
                        Picker("Input", selection: Binding(get: { entry.ratio }, set: { entry.setRatio($0) })) {
                            Text("Page zoom (%)").tag(false)
                            Text("Pixels per CSS px").tag(true)
                        }.labelsHidden().frame(width: 174)
                        Spacer()
                        field("Page scale", $entry.zoom)
                    }
                    LabeledContent("Root font (CSS px)") { field("Root font", $entry.font) }
                    Text("1 CSS px = " + Readout.number(scale?.pixelsPerCSSPixel, digits: 6)
                         + " image px. Verify on resized pages.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Section("Physical length") {
                    LabeledContent("Image pixels per inch") { field("Uncalibrated", $entry.ppi, width: 126) }
                    Text("Use a known length if the image was scaled.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }.formStyle(.grouped)
            if let item = model.board.selected {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Calibrate using line " + item.tag).font(.headline)
                    HStack {
                        Text(Readout.number(item.line.length, digits: 6) + " px =").monospacedDigit().lineLimit(1)
                        TextField("Known length (optional)", text: $entry.known)
                            .multilineTextAlignment(.trailing)
                        Picker("Unit", selection: $entry.knownUnit) {
                            ForEach([RulerUnit.point, .css, .millimeter, .centimeter, .inch]) { u in
                                Text(u.rawValue).tag(u)
                            }
                        }.labelsHidden().frame(width: 84)
                    }
                }.padding(.horizontal, 20).padding(.vertical, 13)
            }
            HStack(spacing: 8) {
                if scale == nil {
                    Text("Check the length and scale values.").foregroundStyle(.red)
                } else if missingLength {
                    Text("Enter a known length or image PPI.").foregroundStyle(.secondary)
                } else if !entry.known.isEmpty, let scale, let factor = scale.pixelsPerUnit(entry.knownUnit) {
                    Text("Result   " + Readout.number(factor, digits: 6) + " px per " + entry.knownUnit.rawValue)
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Done") {
                    guard let scale else { return }
                    model.board.updateScale(scale)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(scale == nil || missingLength)
            }
            .padding(.horizontal, 20).padding(.bottom, 17).padding(.top, 4)
        }
        .frame(width: 496, height: model.board.selected == nil ? 528 : 613)
    }

    private func field(_ name: String, _ value: Binding<String>, width: CGFloat = 95) -> some View {
        TextField(name, text: value, prompt: Text(name))
            .labelsHidden().textFieldStyle(.roundedBorder)
            .frame(width: width).multilineTextAlignment(.trailing)
    }
}

struct RenameEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    init(model: RulerModel) {
        self.model = model
        _name = State(initialValue: model.board.selected?.name ?? "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("Rename Line").font(.headline)
            TextField("Line name", text: $name)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Done") {
                    if let selected = model.board.selected { model.board.change { $0.rename(selected.id, name: name) } }
                    dismiss()
                }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 310)
    }
}

struct TargetEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var entry: String
    @State private var vertical: String
    @State private var byAxis: Bool
    @State private var unit: RulerUnit
    @FocusState private var editing: Bool

    init(model: RulerModel) {
        self.model = model
        let target = model.board.journal.target
        _entry = State(initialValue: target.map { Input.exact($0.amount) } ?? "")
        _vertical = State(initialValue: target?.vertical.map(Input.exact) ?? "")
        _byAxis = State(initialValue: target?.vertical != nil)
        _unit = State(initialValue: target?.unit ?? model.unit)
    }

    private var target: TargetLength? {
        guard let amount = Input.number(entry) else { return nil }
        if byAxis {
            guard let y = Input.number(vertical) else { return nil }
            return TargetLength(amount, unit: unit, vertical: y)
        }
        return TargetLength(amount, unit: unit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("Target Length").font(.title2.bold())
            Picker("Target type", selection: $byAxis) {
                Text("One length").tag(false)
                Text("By axis").tag(true)
            }.pickerStyle(.segmented).labelsHidden()
            Text(byAxis ? "Compare horizontal and vertical gaps separately. Diagonals keep their length without a target."
                 : "Compare every line with a fixed length, even when you change the display unit.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    if byAxis { Label("Horizontal", systemImage: "arrow.left.and.right").font(.callout) }
                    TextField(byAxis ? "Width" : "Length", text: $entry).focused($editing)
                }
                if byAxis {
                    VStack(alignment: .leading, spacing: 5) {
                        Label("Vertical", systemImage: "arrow.up.and.down").font(.callout)
                        TextField("Height", text: $vertical)
                    }
                }
                Picker("Unit", selection: $unit) {
                    ForEach(RulerUnit.allCases) { Text($0.rawValue).tag($0) }
                }.labelsHidden().frame(width: 92)
            }.controlSize(.large)
            HStack(spacing: 7) {
                Text("Toss").font(.callout).foregroundStyle(.secondary)
                if byAxis {
                    Button("Use " + TargetLength.insets.title + " insets") {
                        unit = .point
                        entry = Input.exact(LayoutGuide.horizontalInset.rawValue)
                        vertical = Input.exact(LayoutGuide.verticalInset.rawValue)
                    }.controlSize(.small)
                } else {
                    ForEach(LayoutGuide.allCases) { guide in
                        Button(guide.title) {
                            unit = .point
                            entry = Input.exact(guide.rawValue)
                        }
                        .controlSize(.small)
                        .help(guide.label)
                        .accessibilityLabel(guide.label + ", " + guide.title)
                    }
                }
            }
            if unit.isPhysical && model.board.current.calibration.pixelsPerInch == nil {
                Text("Calibrate each image in Image Scale before comparing physical lengths.")
                    .font(.callout).foregroundStyle(.secondary)
            } else if let target, let line = model.board.selected, let amount = target.amount(for: line.line),
                      let value = model.board.current.calibration.convert(line.line.length, to: unit) {
                let delta = Readout.delta(value, amount)
                Text(delta == 0 ? line.tag + " matches the target." :
                     line.tag + " is " + Readout.length(delta, unit: unit, digits: model.precision, signed: true) + " from the target.")
                    .font(.callout).monospacedDigit()
            } else if !entry.isEmpty && (!byAxis || !vertical.isEmpty) && target == nil {
                Text("Use a positive value from 0.000001 to 1,000,000.").font(.callout).foregroundStyle(.red)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Compare") {
                    if let target { model.board.setTarget(target) }
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(target == nil)
            }
        }.padding(22).frame(width: 396).onAppear { editing = true }
    }
}
