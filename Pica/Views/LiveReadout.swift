import SwiftUI

struct LiveAperture: View {
    let model: RulerModel
    let live: LiveMeasurement
    var body: some View {
        if let preview = live.meterPopup?.preview {
            Image(decorative: preview, scale: 1)
                .resizable().interpolation(.high).scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .controlBackgroundColor))
                .accessibilityLabel(model.text("Popup ready"))
        } else if let lens = live.lens, !live.outside {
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
        VStack(alignment: .leading, spacing: 4) {
            if let remaining = live.popupCountdown {
                Text(model.text("Open the menu now")).font(.system(size: 17, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.78)
                Text(model.text("Freezing in %@ s", String(remaining))).monospacedDigit()
                    .foregroundStyle(.secondary)
            } else if let sample, !live.twoPointLine || sample.length != 0 {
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
    }

    private var prompt: String {
        if live.outside { return model.text("Line canceled") }
        if live.isStarting { return model.text("Starting live preview…") }
        if live.passesClicks { return model.text(live.meterPopup == nil ? "Preview only" : "Popup ready") }
        if live.choosingEnd { return model.text("Click the end point") }
        if live.hoveringGap { return model.text("No edge pair") }
        return model.text("Click two points")
    }

    private var instruction: String {
        if live.isStarting { return "" }
        if live.outside { return model.text("Stay on one display") }
        if live.passesClicks {
            return live.meterPopup == nil ? model.text("Your lines stay visible. Click or scroll in other apps.") : passHint
        }
        if live.choosingEnd { return model.text("Hold ⌥ to place it freely.") }
        if live.hoveringGap { return model.text("Release G to cancel.") }
        return model.text("Click or drag at any angle.")
    }

    private var passHint: String {
        if live.meterPopup != nil { return model.text("Click Measure Popup below.") }
        return model.text("Click Resume to measure again.")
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
            Text(model.text.finishHint(sample.reading.line))
                .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.75)
        } else if live.hoveringGap {
            Text("Click to keep").foregroundStyle(.secondary)
        } else if live.passesClicks {
            Text(passHint).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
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
        } else if !live.dragging, let last = live.lastVisibleLine {
            HStack(spacing: 10) {
                Text(last.tag).foregroundStyle(.secondary)
                ForEach(LineAnchor.allCases, id: \.self) { anchor in
                    let name = model.text(anchor.shortTitle)
                    let action = anchor.label(model.text, line: last.tag)
                    Button(name + " " + anchor.keyLabel) {
                        model.liveControl.continueLine(at: anchor, from: last.id)
                    }
                    .buttonStyle(.link)
                    .help(action)
                    .accessibilityLabel(action)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.82)
        } else if model.unit.isWeb {
            Text(model.text("Page %@", live.pageZoomLabel)).foregroundStyle(.secondary)
        } else {
            Text("Click two more points to add a line").foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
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
