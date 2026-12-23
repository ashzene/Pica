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
                Button("Done") {
                    if let scale { model.board.updateScale(scale) }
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
    }
}

struct EndpointEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var inputs: [String]
    @State private var name: String
    @FocusState private var focused: Int?
    private let id: Int?

    init(model: RulerModel) {
        self.model = model
        let selection = model.board.selected
        id = selection?.id
        let line = selection?.line ?? Segment(start: .zero, end: .zero)
        _inputs = State(initialValue: [line.start.x, line.start.y, line.end.x, line.end.y].map(Input.exact))
        _name = State(initialValue: selection?.name ?? "")
    }

    var proposed: Segment? {
        let coordinates = inputs.compactMap { Input.number($0) }
        guard coordinates.count == 4 else { return nil }
        let segment = Segment(start: CGPoint(x: coordinates[0], y: coordinates[1]),
                              end: CGPoint(x: coordinates[2], y: coordinates[3]))
        let size = model.board.current.raster.size
        guard segment.start.clamped(to: size) == segment.start, segment.end.clamped(to: size) == segment.end,
              segment.length > 0 else { return nil }
        return segment
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(id == nil ? "New Measurement" : "Edit Endpoints").font(.title2.bold())
            Text("Enter coordinates in original image pixels from the top-left boundary. X increases rightward and Y downward.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Line name (optional)", text: $name)
            Grid(horizontalSpacing: 12, verticalSpacing: 9) {
                GridRow {
                    Color.clear.frame(width: 52, height: 1)
                    Text("X  ·  0–" + String(model.board.current.raster.width))
                    Text("Y  ·  0–" + String(model.board.current.raster.height))
                }.font(.callout).foregroundStyle(.secondary)
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        Text(row == 0 ? "Start" : "End").gridColumnAlignment(.leading)
                        ForEach(0..<2, id: \.self) { col in
                            let n = row * 2 + col
                            TextField((row == 0 ? "Start " : "End ") + (col == 0 ? "X" : "Y"),
                                      text: $inputs[n])
                            .focused($focused, equals: n)
                            .multilineTextAlignment(.trailing)
                        }
                    }
                }
            }.monospacedDigit()
            HStack {
                if let proposed {
                    Text(model.display(model.board.current.calibration.convert(proposed.length, to: model.unit)))
                        .fontWeight(.medium).monospacedDigit()
                } else { Text("Enter two distinct points in bounds.").font(.callout).foregroundStyle(.secondary) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(id == nil ? "Add" : "Done") { save() }.keyboardShortcut(.defaultAction).disabled(proposed == nil)
            }
        }
        .padding(22).frame(width: 438)
        .onAppear { focused = 0 }
    }

    func save() {
        guard let proposed else { return }
        if let id {
            model.board.change {
                $0.revise(id, line: proposed)
                $0.rename(id, name: name)
            }
        } else { model.board.add(proposed, name: String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))) }
        dismiss()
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
