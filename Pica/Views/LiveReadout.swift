import SwiftUI

struct LiveAperture: View {
    let model: RulerModel
    let live: LiveMeasurement
    var body: some View {
        if let lens = live.lens, !live.outside {
            PixelLoupe(raster: lens.raster, hit: lens.local, power: live.power)
                .accessibilityLabel("Magnified pixels")
                .accessibilityValue(model.text.color(lens.color))
                .help(model.text("Color under the crosshair. Copy with ⇧⌘K."))
        } else {
            ZStack {
                Color(nsColor: .controlBackgroundColor)
                if live.isStarting { ProgressView().controlSize(.small) }
                else { Image(systemName: "viewfinder").font(.largeTitle).foregroundStyle(.secondary) }
            }
        }
    }
}

struct LiveValues: View {
    @Bindable var model: RulerModel
    let live: LiveMeasurement

    var body: some View {
        let sample = live.readout
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if let reading = sample?.reading, !live.previewing {
                    editMenu(reading)
                } else {
                    Text(status(sample)).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                if model.unit.isWeb { pageZoom }
                Button { model.copy(.value) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless).accessibilityLabel("Copy length").help("Copy length (⌘C)")
                    .disabled(sample == nil || live.previewing)
            }.frame(height: 21)
            value(sample).frame(height: 48)
            comparison(sample).frame(height: 22)
            Spacer(minLength: 6)
            LivePosition(model: model, live: live).frame(height: 22).padding(.bottom, 6)
            HStack(spacing: 10) {
                Toggle("Snap", systemImage: "scope", isOn: $model.snap)
                    .toggleStyle(.button).controlSize(.small)
                    .help("Snap (S). Hold Option to measure freely.")
                if live.hasMeasurements { referenceMenu }
                else { Text("Esc to exit").font(.callout).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
                Button { model.liveControl.moveMeter() } label: { Image(systemName: "arrow.left.and.right") }
                    .buttonStyle(.borderless).accessibilityLabel("Move Meter").help("Move meter (T)")
            }.frame(height: 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 163)
    }

    private var pageZoom: some View {
        Menu {
            Section(model.text("Page zoom")) {
                ForEach(LiveMeasurement.pageZoomChoices, id: \.self) { percent in
                    let title = String(percent) + "%"
                    Button { live.setPageZoom(percent: percent) } label: {
                        if live.pageZoomLabel == title { Label(title, systemImage: "checkmark") }
                        else { Text(verbatim: title) }
                    }
                }
            }
            Divider()
            Text("Applies to all images from this live session.")
            Text("For other ratios, press ⌘I after measuring.")
        } label: {
            Text(model.text("Page %@", live.pageZoomLabel)).font(.callout).monospacedDigit()
        }
        .menuStyle(.borderlessButton).fixedSize()
        .disabled(live.previewing || live.isStarting)
        .accessibilityLabel("Page zoom").accessibilityValue(live.pageZoomLabel)
        .help("Match the zoom shown in your browser. This changes web units for this session only.")
    }

    private func editMenu(_ line: Reading) -> some View {
        let title = model.text("Line %@", line.tag)
        return Menu {
            ForEach(Segment.End.allCases, id: \.self) { end in
                Button(model.text(end == .start ? "Adjust Start" : "Adjust End")) {
                    live.focusEndpoint(of: line.id, end: end, at: NSEvent.mouseLocation)
                    model.liveControl.refresh()
                }
            }
            Menu("Precision") { PrecisionMenu(model: model) }
            Divider()
            Button("Delete Line", role: .destructive) {
                live.removeVisibleLine(line.id)
                model.liveControl.refresh()
            }
        } label: {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8)
        }
        .menuStyle(.borderlessButton).fixedSize()
        .accessibilityLabel(title)
        .help("Adjust an endpoint with the arrow keys. Tab switches ends.")
    }

    private func status(_ sample: LiveReadout?) -> String {
        if live.outside {
            if live.windowOnly { return model.text("Stay inside the window") }
            return model.text(live.studyScreen == nil ? "Stay on one display" : "Stay inside the sample")
        }
        if live.isStarting { return model.text("Starting live preview…") }
        if live.hoveringGap { return model.text(sample == nil ? "No edge pair" : "Click to keep") }
        if let line = sample?.reading { return model.text("Measuring %@", line.tag) }
        return model.text("Drag to measure")
    }

    private func value(_ sample: LiveReadout?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(model.caption(sample?.length, estimated: false, includeUnit: false))
                .font(.system(size: 35, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                .help(Readout.length(sample?.length, unit: model.unit, digits: 6))
            Menu {
                UnitPicker(model: model)
                if model.unit.isWeb {
                    Text("Match the zoom shown in your browser.")
                }
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
            } label: { Text(model.unit.rawValue).font(.title3.weight(.medium)) }
                .menuStyle(.borderlessButton).fixedSize()
                .help(model.unit.isWeb ? model.text("Match the zoom shown in your browser.") : model.text("Unit and precision"))
                .accessibilityLabel("Unit and precision").accessibilityValue(model.unit.rawValue)
            Spacer(minLength: 0)
            if let sample, model.unit != .pixel, model.coordinate(sample.reading.line.length).count <= 7,
               model.number(sample.length).count <= 7 {
                Text(model.coordinate(sample.reading.line.length) + " px")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit().fixedSize()
            } else if sample == nil, !live.outside, let lens = live.lens {
                Text(model.text.color(lens.color)).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func comparison(_ sample: LiveReadout?) -> some View {
        if live.outside {
            Text(model.text(live.studyScreen == nil && !live.windowOnly ? "Cross-display line canceled" : "Line canceled")).foregroundStyle(.secondary)
        } else if let sample, let result = sample.comparison {
            let difference = model.differenceText(result.difference, for: sample.reading)
            let label = model.text("%@ vs %@", difference, result.reference)
            Text(label).lineLimit(1).minimumScaleFactor(0.72).monospacedDigit().help(label)
        } else if let sample, live.workingBoard?.journal.fixedID == sample.reading.id {
            Label("Reference", systemImage: "pin.fill").foregroundStyle(.secondary)
        } else if let goal = live.workingBoard?.journal.target, let sample, goal.amount(for: sample.reading.line) == nil {
            Text("Axis targets skip diagonals.").foregroundStyle(.secondary)
        } else if live.hasMeasurements && live.workingBoard?.journal.referenceForNext != nil && live.dragging {
            Text("Calibration required").foregroundStyle(.secondary)
        } else {
            Text("Shift-drag to add a line").foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var referenceMenu: some View {
        let journal = live.workingBoard?.journal
        let label = journal?.fixed.map { model.text("Ref %@", $0.tag) }
            ?? journal?.target?.title ?? model.text("Previous")
        return Menu {
            Button("Compare with Previous") { live.workingBoard?.setReference(nil) }
            Divider()
            ForEach(journal?.readings ?? []) { item in
                Button {
                    live.workingBoard?.setReference(item.id)
                } label: {
                    let title = item.tag + "    " + model.lengthText(item)
                    if journal?.fixedID == item.id { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
        } label: {
            Label(label, systemImage: journal?.fixedID == nil ? "arrow.left.arrow.right" : "pin.fill")
                .labelStyle(.titleAndIcon).lineLimit(1)
        }.menuStyle(.borderlessButton).controlSize(.small)
            .accessibilityLabel("Reference").accessibilityValue(label)
            .help("Click a line or its label to use it as the reference.")
    }
}

private struct LivePosition: View {
    let model: RulerModel
    let live: LiveMeasurement
    var body: some View {
        if let lens = live.lens, !live.outside {
            let hit = lens.source
            HStack(spacing: 7) {
                Text("X").foregroundStyle(.secondary)
                Text(model.coordinate(hit.point.x))
                Text("Y").foregroundStyle(.secondary)
                Text(model.coordinate(hit.point.y))
                Text("px").foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if live.adjustedLine != nil {
                    Text(model.text(model.board.activeEnd.rawValue)).font(.callout.weight(.medium))
                } else {
                    Text(hit.hasSnap ? model.text(hit.midpoint == nil ? "Edge" : "Midpoint")
                         : Readout.number(live.studyScreen == nil ? lens.screen.scale : model.practice.current.calibration.pixelsPerPoint) + "×").font(.callout).foregroundStyle(.secondary)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.72)
            .accessibilityElement(children: .combine)
        } else {
            Text(model.text(live.windowOnly ? "Move the pointer over the window" :
                            (live.studyScreen == nil ? "Move the pointer outside Pica" : "Move the pointer over the sample")))
                .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}
