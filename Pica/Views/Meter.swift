import SwiftUI

/// A stored image has additional controls for editing individual endpoints.
private struct MeterLayout<Preview: View, Zoom: View, Values: View>: View {
    let preview: Preview
    let zoom: Zoom
    let values: Values

    var body: some View {
        HStack(alignment: .top, spacing: 19) {
            VStack(spacing: 9) {
                preview
                    .frame(width: 166, height: 132)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(.separator, lineWidth: 0.5).allowsHitTesting(false)
                    }
                zoom
            }.frame(width: 166)
            values
        }
        .padding(.horizontal, 18)
        .frame(width: MeterState.width, height: MeterState.height)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// Keep the live preview still while the hint gives way to the reading.
struct LiveMeter: View {
    @Bindable var model: RulerModel
    let live: LiveMeasurement

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 17) {
                LiveAperture(model: model, live: live)
                    .frame(width: 142, height: 96)
                    .clipShape(.rect(cornerRadius: 9))
                    .overlay {
                        RoundedRectangle(cornerRadius: 9)
                            .strokeBorder(.separator, lineWidth: 0.5).allowsHitTesting(false)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    LiveValues(model: model, live: live)
                    zoom
                }.frame(height: 96)
            }
            .padding(.horizontal, 16)
            .frame(height: 114)
            Divider()
            if live.isDesktop {
                MeterActions(model: model, live: live)
            } else {
                HStack {
                    Text("Esc to exit")
                    Spacer()
                    Button("Save Measurement Set…") { model.saveMeasurementSet() }.disabled(!model.canRequestSave)
                }.padding(.horizontal, 16).frame(height: 54)
            }
        }
        .frame(width: MeterState.desktopSize.width, height: MeterState.desktopSize.height)
            .background(MeterWindowLink(model: model))
            .onChange(of: model.snap) { model.liveControl.refresh() }
            .onChange(of: model.straighten) { model.liveControl.refresh() }
            .onChange(of: model.snapRadius) { model.liveControl.refresh() }
            .onChange(of: model.showLabels) { model.liveControl.draw() }
            .onChange(of: model.liveLoupe) { model.liveControl.draw() }
            .onChange(of: model.lensPower) { model.liveControl.draw() }
            .onChange(of: model.unit) { model.liveControl.draw() }
            .onChange(of: model.precision) { model.liveControl.draw() }
            .onChange(of: model.trailingZeros) { model.liveControl.draw() }
            .onChange(of: model.resolvedLanguage) { model.liveControl.refresh() }
            .onChange(of: live.workingBoard?.journal) { model.liveControl.refresh() }
            .onChange(of: live.pageZoom) { model.liveControl.refresh() }
    }

    private var zoom: some View {
        let stops = MeterState.loupePowers
        return HStack(spacing: live.isDesktop ? 4 : 12) {
            zoomButton(up: false, disabled: model.lensPower == stops.first)
            Menu { LoupePowerPicker(model: model) } label: {
                Text(String(live.power) + "×").monospacedDigit()
            }
            .menuStyle(.borderlessButton).fixedSize().help("Hold Z for a closer look. Release to restore the zoom.")
            .accessibilityLabel("Loupe Zoom").accessibilityValue(String(live.power) + "×")
            zoomButton(up: true, disabled: model.lensPower == stops.last)
            if live.isDesktop {
                Spacer(minLength: 1)
                if live.isHoldingImage {
                    Label(model.text("Frozen"), systemImage: "pause.fill")
                        .font(.callout).foregroundStyle(.secondary).fixedSize()
                } else if live.meterPopup == nil {
                    Button { model.liveControl.togglePopupTimer() } label: {
                        Text(timerTitle).monospacedDigit().lineLimit(1).minimumScaleFactor(0.84)
                            .frame(minWidth: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .disabled(live.isStarting || live.previewing)
                    .accessibilityLabel(timerTitle)
                    .help(timerHelp)
                }
            }
        }.frame(height: 22)
    }

    private var timerTitle: String {
        if live.popupCountdown != nil { return model.text("Cancel") }
        return model.text("Freeze in 3s")
    }

    private var timerHelp: String {
        if live.popupCountdown != nil { return model.text("Cancel the countdown without clearing lines.") }
        let hint = model.text("Click, then open a popup or menu. Pica freezes that display after three seconds.")
        return model.shortcutRegistered ? hint + " " + model.text("Already open? Press ⌥F to freeze it now.") : hint
    }

    private func zoomButton(up: Bool, disabled: Bool) -> some View {
        Button { model.stepMagnification(up: up) } label: {
            Image(systemName: up ? "plus.magnifyingglass" : "minus.magnifyingglass")
                .frame(width: 26, height: 22).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(disabled)
        .accessibilityLabel(model.text(up ? "Zoom in" : "Zoom out"))
        .help(model.text(up ? "Zoom in (⌘+)" : "Zoom out (⌘−)"))
    }
}

struct LoupePowerPicker: View {
    @Bindable var model: RulerModel
    var body: some View {
        Picker(model.text("Magnification"), selection: $model.lensPower) {
            ForEach(MeterState.loupePowers, id: \.self) { n in Text(String(n) + "×").tag(n) }
        }.pickerStyle(.inline)
    }
}

/// A compact, editable detail of the selected line. The preview is the same
/// pixel canvas as the expanded workspace, at a fixed backing-pixel ratio.
struct Meter: View {
    @Bindable var model: RulerModel
    private var board: Board { model.board }

    var body: some View {
        MeterLayout(preview: CanvasHost(model: model, compact: true),
                    zoom: zoom, values: MeterValues(model: model))
    }

    private var zoom: some View {
        HStack(spacing: 8) {
            Button { model.workCanvas?.zoom(factor: 0.8) } label: { Image(systemName: "minus.magnifyingglass") }
                .accessibilityLabel("Zoom out").help("Zoom out (⌘−)")
                .disabled(model.meter.power == MeterState.powers.first || board.selected == nil)
            Slider(value: Binding(get: {
                board.selected == nil ? 0 : Double(MeterState.powers.firstIndex(of: model.meter.power) ?? 0)
            }, set: { value in
                model.meter.power = MeterState.powers[Int(value.rounded())]
                model.workCanvas?.focusMeter()
            }), in: 0...Double(MeterState.powers.count - 1), step: 1)
                .controlSize(.small)
                .accessibilityLabel("Magnification")
                .accessibilityValue(model.meter.power == 0 ? model.text("Fit") : model.text("%@ times", String(Int(model.meter.power))))
                .disabled(board.selected == nil)
            Button { model.workCanvas?.zoom(factor: 1.25) } label: { Image(systemName: "plus.magnifyingglass") }
                .accessibilityLabel("Zoom in").help("Zoom in (⌘+)")
                .disabled(model.meter.power == MeterState.powers.last || board.selected == nil)
            Button { model.workCanvas?.zoomToSelection() } label: {
                Text(board.selected == nil || model.meter.power == 0 ? model.text("Fit") : "\(Int(model.meter.power))×")
                    .monospacedDigit().font(.callout).frame(minWidth: 24)
            }
            .help("Center on the selected line (Z)").accessibilityLabel("Center on the selected line")
            .disabled(board.selected == nil)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .frame(height: 22)
    }
}

/// Observe the cursor separately so moving it never rebuilds the canvas.
private struct MeterValues: View {
    @Bindable var model: RulerModel
    private var board: Board { model.board }
    private var reading: MeterReading { model.meterReading }

    var body: some View {
        let sample = reading
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                linePicker(sample)
                Spacer(minLength: 0)
                if let line = sample.line, let source = board.scaleToVerify(for: line, in: model.unit), !sample.isPreview {
                    Button("Verify…") { model.verifyScale(for: source) }
                        .buttonStyle(.link).font(.callout).fixedSize()
                        .help(model.text("Verify image scale for line %@", source.tag))
                }
                Button { model.copy(.value) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless).accessibilityLabel("Copy length").help("Copy length (⌘C)")
                    .disabled(sample.line == nil || sample.isPreview)
            }
            .frame(height: 21)
            value(sample).frame(height: 48)
            comparison(sample).frame(height: 22)
            Spacer(minLength: 6)
            position(sample)
                .frame(height: 22)
                .padding(.bottom, 6)
            HStack(spacing: 10) {
                Picker("Active endpoint", selection: Binding(get: { board.activeEnd }, set: { end in
                    board.activeEnd = end
                    model.workCanvas?.window?.makeFirstResponder(model.workCanvas)
                    model.workCanvas?.focusMeter()
                    model.workCanvas?.inspectEndpoint()
                })) {
                    ForEach(Segment.End.allCases, id: \.self) { Text(model.text($0.rawValue)).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                .disabled(sample.isPreview || board.selected == nil)
                .help("Choose the endpoint to adjust (Tab). Use arrow keys to move it.")
                Spacer(minLength: 0)
                Button("Edit…") { model.sheet = .endpoints }
                    .controlSize(.small)
                    .help("Edit endpoint coordinates (⌘E)")
                    .disabled(sample.isPreview || board.selected == nil)
                if let line = sample.line {
                    let pinned = board.journal.fixedID == line.id
                    Button { board.toggleReference(line.id) } label: {
                        Image(systemName: pinned ? "pin.fill" : "pin").frame(width: 19, height: 22)
                    }
                    .buttonStyle(.borderless)
                    .help(model.text(pinned ? "Unpin reference (R)" : "Use as reference (R)"))
                    .accessibilityLabel(model.text(pinned ? "Unpin reference" : "Use as reference"))
                    .disabled(sample.isPreview)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 163)
    }

    @ViewBuilder
    private func linePicker(_ sample: MeterReading) -> some View {
        if sample.isPreview {
            Text(model.text.activity(sample, in: board)).font(.headline)
        } else {
            Menu {
                ForEach(board.journal.readings) { line in
                    Button {
                        model.workCanvas?.cancelDraft()
                        model.workCanvas?.hideCursorInfo()
                        board.select(line.id)
                        model.workCanvas?.window?.makeFirstResponder(model.workCanvas)
                    } label: {
                        let name = (line.name.isEmpty ? "" : line.tag + "   ") + model.title(line)
                        let label = name + "    " + model.lengthText(line)
                        if line.id == board.journal.selectedID { Label(label, systemImage: "checkmark") }
                        else { Text(label) }
                    }
                }
                if board.selected != nil {
                    Divider()
                    Button("Rename…") { model.sheet = .rename }
                    ForEach(LineAnchor.allCases, id: \.self) { anchor in
                        Button(anchor.label(model.text)) { model.workCanvas?.beginLine(at: anchor) }
                    }
                }
                Button("Add by Coordinates…") { model.sheet = .newMeasurement }
                Divider()
                Button("Expand to Compare") { model.showMeter(false) }
            } label: {
                let title = sample.line.map { ($0.name.isEmpty ? "" : $0.tag + "   ") + model.title($0) } ?? model.text("Measurements")
                Text(title).font(.headline).lineLimit(1).truncationMode(.tail)
            }
            .menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Measurement").accessibilityValue(sample.line.map(model.title) ?? model.text("None"))
            .help("Choose a line or change its reference")
        }
    }

    private func value(_ sample: MeterReading) -> some View {
        let length = sample.line.flatMap { board.length($0, in: model.unit) }
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(sample.line.map { model.lengthText($0, includeUnit: false) } ?? "—")
                .font(.system(size: 35, weight: .medium)).monospacedDigit()
                .minimumScaleFactor(0.4).lineLimit(1)
                .help(Readout.length(length, unit: model.unit, digits: 6))
            Menu {
                UnitPicker(model: model)
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
                Button("Image Scale…") { model.sheet = .calibration }
            } label: {
                Text(model.unit.rawValue).font(.title3.weight(.medium))
            }
            .menuStyle(.borderlessButton).fixedSize().help("Units, precision and image scale")
            .accessibilityLabel("Unit and precision").accessibilityValue(model.unit.rawValue)
            Spacer(minLength: 0)
            if let line = sample.line, model.unit != .pixel, model.coordinate(line.line.length).count <= 7,
               model.number(length).count <= 7 {
                Text(model.coordinate(line.line.length) + " px")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit().fixedSize()
            }
        }
    }

    @ViewBuilder
    private func comparison(_ sample: MeterReading) -> some View {
        if let result = sample.comparison, let line = sample.line {
            let label = model.text("%@ vs %@", model.differenceText(result.difference, for: line), result.reference)
            ViewThatFits(in: .horizontal) {
                if let percent = result.percentage {
                    HStack(spacing: 5) {
                        Text(label)
                        Text("(" + model.number(percent, signed: true) + "%)").foregroundStyle(.secondary)
                    }.fixedSize()
                }
                Text(label).lineLimit(1).minimumScaleFactor(0.76).help(label)
            }
            .monospacedDigit()
        } else if sample.line == nil {
            Button("Expand to Measure") { model.showMeter(false) }.buttonStyle(.link)
        } else if sample.line?.id == board.journal.fixedID {
            Label("Reference", systemImage: "pin.fill").foregroundStyle(.secondary)
        } else if model.isPractice, !sample.isPreview, model.studyPair.1 == nil {
            Button("Compare Insets") { model.showStudyDifference() }
                .controlSize(.small).help("Measure the second inset using edge detection")
        } else if let source = sample.line, board.journal.target != nil || board.journal.reference(for: source.id) != nil {
            if let target = board.journal.target, target.amount(for: source.line) == nil {
                Text("Axis targets skip diagonals.").foregroundStyle(.secondary)
            } else {
                Button("Calibrate to compare…") { model.calibrateToCompare(source) }.buttonStyle(.link)
            }
        } else {
            Text(sample.isPreview ? "Measuring…" : "First line in this set").foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func position(_ sample: MeterReading) -> some View {
        if let point = sample.point {
            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Text("X").foregroundStyle(.secondary)
                    Text(model.coordinate(point.x))
                }
                HStack(spacing: 4) {
                    Text("Y").foregroundStyle(.secondary)
                    Text(model.coordinate(point.y))
                }
                Text("px").foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let hit = sample.hit, hit.hasSnap {
                    Text(model.text(hit.midpoint != nil ? "Midpoint" : "Edge")).font(.callout)
                        .foregroundStyle(.secondary)
                        .help(model.text(hit.hint))
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.76)
            .accessibilityElement(children: .combine)
            .help("Position in the original image. Shift-Command-K copies the pixel color.")
        } else {
            Text("Drag to measure.").foregroundStyle(.secondary)
        }
    }
}
