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
            VStack(alignment: .leading, spacing: 6) {
                if let sample, !live.twoPointLine || sample.length != 0 {
                    value(sample)
                    comparison(sample)
                } else {
                    Text(prompt)
                        .font(.system(size: 18, weight: .semibold))
                        .lineLimit(1).minimumScaleFactor(0.78)
                    Text(instruction)
                        .foregroundStyle(.secondary)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if live.isDesktop {
                routeMouse
            } else {
                Text("Esc to exit").font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 115)
    }

    private var prompt: String {
        if live.outside { return model.text("Line canceled") }
        if live.isStarting { return model.text("Starting live preview…") }
        if live.passesClicks { return model.text("Preview only") }
        if live.choosingEnd { return model.text("Click the end point") }
        if live.hoveringGap { return model.text("No edge pair") }
        return model.text("Click two points")
    }

    private var instruction: String {
        if live.isStarting { return "" }
        if live.outside { return model.text("Stay on one display") }
        if live.passesClicks { return model.text("Clicks go to the app below.") }
        if live.choosingEnd { return model.text("Snaps to horizontal or vertical.") }
        if live.hoveringGap { return model.text("Release G to cancel.") }
        return model.text("Or drag to measure at any angle.")
    }

    private var routeMouse: some View {
        let action = model.text(live.passesClicks ? "Resume Measuring" : "Use Other Apps")
        return Button { model.liveControl.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: live.passesClicks ? "ruler" : "cursorarrow")
                Text(action).lineLimit(1).minimumScaleFactor(0.8)
                if model.liveShortcutRegistered {
                    Text(verbatim: "⌃⌥L").font(.callout).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityLabel(action)
        .help(model.text(live.passesClicks ? "Measure again without removing your lines." :
                         "Keep the lines visible and let clicks reach other apps."))
        .disabled(live.isStarting)
    }

    private func value(_ sample: LiveReadout) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(model.caption(sample.length, estimated: false, includeUnit: false))
                .font(.system(size: 32, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.40)
                .help(Readout.length(sample.length, unit: model.unit, digits: 6))
            Menu {
                UnitPicker(model: model)
                if model.unit.isWeb { pageZoom }
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
                if !live.previewing {
                    Button("Copy length") { model.copy(.value) }
                    if live.hasMeasurements { referenceMenu }
                }
            } label: { Text(model.unit.rawValue).font(.title3.weight(.medium)) }
                .menuStyle(.borderlessButton).fixedSize()
                .help("Unit and precision")
                .accessibilityLabel("Unit and precision").accessibilityValue(model.unit.rawValue)
        }
    }

    @ViewBuilder private func comparison(_ sample: LiveReadout) -> some View {
        if live.twoPointLine {
            Text(model.text(live.lens?.source.alignment == .vertical ?
                            "Vertical · Click to finish" : "Horizontal · Click to finish"))
                .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        } else if live.hoveringGap {
            Text("Click to keep").foregroundStyle(.secondary)
        } else if let result = sample.comparison {
            let delta = model.differenceText(result.difference, for: sample.reading)
            let detail = sample.reading.tag + "  " + model.text("%@ vs %@", delta, result.reference)
            Text(detail).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit().help(detail)
        } else if live.workingBoard?.journal.fixedID == sample.reading.id {
            Label("Reference", systemImage: "pin.fill").foregroundStyle(.secondary)
        } else if let goal = live.workingBoard?.journal.target, goal.amount(for: sample.reading.line) == nil {
            Text("Axis targets skip diagonals.").foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        } else if live.hasMeasurements && live.workingBoard?.journal.referenceForNext != nil && live.dragging {
            Text("Calibration required").foregroundStyle(.secondary)
        } else if model.unit.isWeb {
            Text(model.text("Page %@", live.pageZoomLabel)).foregroundStyle(.secondary)
        } else if live.passesClicks {
            Text("Clicks go to the app below.").foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
        } else {
            Text("Hold Shift to add a line").foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
        }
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
