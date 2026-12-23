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

struct CalibrationEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var density: String
    @State private var zoom: String
    @State private var font: String
    @State private var ppi: String
    @State private var known = ""
    @State private var knownUnit: RulerUnit
    @State private var knownError = false
    @State private var useRatio = false
    @State private var applied = false

    init(model: RulerModel) {
        self.model = model
        let scale = model.board.current.calibration
        _density = State(initialValue: Input.exact(scale.pixelsPerPoint))
        _zoom = State(initialValue: Input.exact(scale.browserZoom * 100))
        _font = State(initialValue: Input.exact(scale.rootFont))
        _ppi = State(initialValue: scale.pixelsPerInch.map(Input.exact) ?? "")
        _knownUnit = State(initialValue: model.unit.isPhysical ? model.unit : (model.unit.isWeb ? .css : .point))
    }

    var scale: Calibration? {
        guard let d = Input.positive(density, within: 0.01...100),
              let z = Input.positive(zoom, within: 0.01...10000),
              let f = Input.positive(font, within: 0.01...10000) else { return nil }
        let p = Input.positive(ppi, within: 0.001...1_000_000)
        if !ppi.isEmpty && p == nil { return nil }
        let browserZoom = useRatio ? z / d : z / 100
        guard (0.01...100).contains(browserZoom) else { return nil }
        return Calibration(pixelsPerPoint: d, browserZoom: browserZoom, rootFont: f, pixelsPerInch: p)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Image Scale").font(.title2.bold()).padding(.horizontal, 20).padding(.top, 20)
            Text(model.board.current.name + "  ·  " + model.board.current.sizeLabel)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1).padding(.horizontal, 20).padding(.top, 4)
            Form {
                Section {
                    HStack {
                        Text("Pixels per point")
                        Spacer()
                        ForEach(1...3, id: \.self) { n in
                            Button(String(n) + "×") { density = String(n) }
                        }
                        TextField("Scale", text: $density).labelsHidden().frame(width: 70).multilineTextAlignment(.trailing)
                    }
                    Text(model.board.current.scaleHint + ". A 2× screenshot has two pixels per macOS point on each axis.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Section("Web") {
                    HStack {
                        Picker("Input", selection: Binding(get: { useRatio }, set: { ratio in
                            if let scale {
                                zoom = Input.exact(ratio ? scale.pixelsPerCSSPixel : scale.browserZoom * 100)
                            }
                            useRatio = ratio
                        })) {
                            Text("Page zoom (%)").tag(false)
                            Text("Pixels per CSS px").tag(true)
                        }.labelsHidden().frame(width: 174)
                        Spacer()
                        TextField("Page scale", text: $zoom).labelsHidden().frame(width: 90).multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Root font (CSS px)") {
                        TextField("Root font", text: $font).labelsHidden().frame(width: 90).multilineTextAlignment(.trailing)
                    }
                    Text("1 CSS px = " + Readout.number(scale?.pixelsPerCSSPixel, digits: 5) + " image px. Use the effective ratio or a known width for resized or pinch-zoomed pages.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Section("Physical length") {
                    LabeledContent("Image pixels per inch") {
                        TextField("Uncalibrated", text: $ppi).labelsHidden().frame(width: 126).multilineTextAlignment(.trailing)
                    }
                    Text("Use a known distance in this image. Screen scaling can make panel PPI inaccurate.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                if let item = model.board.selected {
                    Section("Calibrate using line " + item.tag) {
                        HStack {
                            Text(Readout.number(item.line.length) + " px =")
                            TextField("Known length", text: $known).multilineTextAlignment(.trailing)
                                .onChange(of: known) { _, value in
                                    if !value.isEmpty { knownError = false; applied = false }
                                }
                            Picker("Unit", selection: $knownUnit) {
                                ForEach([RulerUnit.point, .css, .millimeter, .centimeter, .inch]) { unit in
                                    Text(unit.rawValue).tag(unit)
                                }
                            }.labelsHidden().frame(width: 80)
                            Button("Apply") { setDistance(item) }
                                .disabled(known.isEmpty)
                        }
                        if knownError {
                            Text("Enter a positive, finite length within range.").foregroundStyle(.red).font(.callout)
                        } else if applied {
                            Text("Updated the scale above. Choose Done to save it.").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            HStack {
                if scale == nil { Text("Check the scale values.").foregroundStyle(.red).font(.callout) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(known.isEmpty ? "Done" : "Apply & Save") {
                    if !known.isEmpty, let item = model.board.selected {
                        setDistance(item)
                        if knownError { return }
                    }
                    guard let scale else { return }
                    model.board.updateScale(scale)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(scale == nil)
            }.padding(.horizontal, 20).padding(.bottom, 17)
        }
        .frame(width: 480, height: model.board.selected == nil ? 546 : 635)
    }

    func setDistance(_ item: Reading) {
        guard let value = Input.number(known), var cal = scale,
              cal.calibrate(pixels: item.line.length, length: value, unit: knownUnit) else {
            knownError = true
            return
        }
        density = Input.exact(cal.pixelsPerPoint)
        zoom = Input.exact(useRatio ? cal.pixelsPerCSSPixel : cal.browserZoom * 100)
        ppi = cal.pixelsPerInch.map(Input.exact) ?? ""
        knownError = scale == nil
        applied = !knownError
        if applied { known = "" }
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
