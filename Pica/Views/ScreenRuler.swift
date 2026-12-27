import SwiftUI

struct ScreenRuler: View {
    @Bindable var model: RulerModel
    @State private var controlFrame = CGRect.zero

    var body: some View {
        let showMeter = model.meter.compact && model.loupe
        let alignment: Alignment = showMeter ? (model.barAtTop ? .topTrailing : .bottomTrailing)
                                             : (model.barAtTop ? .top : .bottom)
        return ZStack(alignment: alignment) {
            CanvasHost(model: model, fullScreen: true, controlFrame: controlFrame)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                if let toast = model.toast {
                    Text(toast).font(.callout).padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                }
                if showMeter {
                    ScreenMeter(model: model)
                } else { controls }
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named("ruler"))
            } action: { controlFrame = $0 }
            .padding(.vertical, model.barAtTop ? 42 : 24)
            .padding(.trailing, showMeter ? 24 : 0)
        }
        .coordinateSpace(name: "ruler")
        .ignoresSafeArea()
        .environment(\.locale, model.text.locale)
    }

    private var controls: some View {
        HStack(spacing: 9) {
            Button { model.capture.dismiss() } label: {
                symbol("xmark")
            }
            .accessibilityLabel("Return to Previous App")
            .help("Return to the previous app (Esc)")
            Divider()
            if let selected = model.board.selected {
                let comparison = model.board.comparison(selected, in: model.unit)
                VStack(alignment: .leading, spacing: 1) {
                    Text(selected.tag + "   " + model.lengthText(selected))
                        .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                    if let comparison {
                        Text(model.text("vs %@", comparison.reference) + "   " + model.differenceText(comparison.difference, for: selected))
                            .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    } else if model.board.current.estimatesScale(for: model.unit) {
                        Text("Estimated scale").font(.caption).foregroundStyle(.secondary)
                    } else if model.board.journal.fixedID == selected.id {
                        Text("Reference").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.86)
                .frame(minWidth: 96, alignment: .leading)
                .padding(.horizontal, 3)
                .accessibilityElement(children: .combine)
                Button { model.board.toggleReference(selected.id) } label: {
                    symbol(model.board.journal.fixedID == selected.id ? "pin.fill" : "pin")
                }
                .accessibilityLabel(model.text(model.board.journal.fixedID == selected.id ? "Unpin Reference" : "Pin Reference"))
                .help("Use as reference (R)")
                Button { model.copy(.value) } label: { symbol("doc.on.doc") }
                    .accessibilityLabel("Copy Length")
                    .help("Copy length (⌘C)")
            } else {
                Text("Drag or hold G for gaps").fontWeight(.medium)
            }
            Divider()
            Menu(model.unit.rawValue) {
                UnitPicker(model: model)
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
            }.menuStyle(.borderlessButton).fixedSize()
                .help("Change units or precision")
            Toggle(isOn: $model.snap) {
                Label("Snap to edges and midpoints", systemImage: "scope")
            }
            .toggleStyle(ToolSwitch())
            .help("Snap to edges and midpoints (S). Hold Option to measure freely.")
            Toggle(isOn: $model.loupe) {
                Label("Loupe", systemImage: "plus.magnifyingglass")
            }
            .toggleStyle(ToolSwitch())
            .help("Show loupe (L)")
            Button { model.barAtTop.toggle() } label: {
                symbol(model.barAtTop ? "arrow.down.to.line" : "arrow.up.to.line")
            }.accessibilityLabel("Move toolbar").help("Move toolbar (T)")
            Button("Done") { model.finishScreenMeasurement() }
                .buttonStyle(.borderedProminent).controlSize(.regular)
                .help("Review all measurements (Return)")
        }
        .buttonStyle(.plain)
        .imageScale(.large)
        .frame(height: 34)
        .padding(.horizontal, 17).padding(.vertical, 9)
        .modifier(FloatingControls())
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).frame(width: 28, height: 30).contentShape(Rectangle())
    }
}

/// On a frozen display the meter follows the pointer in a fixed corner.
/// Only the crosshair and the measurement itself need to cover the source.
private struct ScreenMeter: View {
    @Bindable var model: RulerModel

    var body: some View {
        VStack(spacing: 10) {
            ScreenMeterValues(model: model)
            HStack(spacing: 9) {
                Button { model.capture.dismiss() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Return to previous app").help("Return to the previous app (Esc)")
                Divider().frame(height: 16)
                Menu(String(model.lensPower) + "×") {
                    Picker("Magnification", selection: $model.lensPower) {
                        ForEach(MeterState.loupePowers, id: \.self) { Text(String($0) + "×").tag($0) }
                    }.pickerStyle(.inline)
                    Divider()
                    Toggle("Show Loupe", isOn: $model.loupe)
                }
                .menuStyle(.borderlessButton).fixedSize().help("Loupe magnification")
                Toggle(isOn: $model.snap) { Label("Snap to edges and midpoints", systemImage: "scope") }
                    .toggleStyle(ToolSwitch()).help("Snap (S). Hold Option to measure freely.")
                ScreenLineActions(model: model)
                Spacer(minLength: 0)
                Button { model.barAtTop.toggle() } label: {
                    Image(systemName: model.barAtTop ? "arrow.down.to.line" : "arrow.up.to.line")
                }.accessibilityLabel("Move meter").help("Move meter (T)")
                Button {
                    if model.finishScreenMeasurement() { model.showMeter(false) }
                } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                .accessibilityLabel("Expand to compare").help("Expand to compare")
                Button("Done") { model.finishScreenMeasurement() }
                    .buttonStyle(.borderedProminent).help("Return to the meter (Return)")
            }
            .buttonStyle(.plain)
            .imageScale(.large)
            .frame(height: 30)
        }
        .padding(14)
        .frame(width: 361)
        .modifier(FloatingControls(panel: true))
    }
}

private struct ScreenLineActions: View {
    let model: RulerModel

    var body: some View {
        let line = model.board.selected
        let pinned = line != nil && line?.id == model.board.journal.fixedID
        Group {
            Button { if let line { model.board.toggleReference(line.id) } } label: {
                Image(systemName: pinned ? "pin.fill" : "pin")
            }
            .accessibilityLabel(model.text(pinned ? "Unpin reference" : "Pin reference"))
            .help(model.text(pinned ? "Unpin reference (R)" : "Use as reference (R)"))
            Button { model.copy(.value) } label: { Image(systemName: "doc.on.doc") }
                .accessibilityLabel("Copy length").help("Copy length (⌘C)")
        }
        .disabled(line == nil || model.meterReading.isPreview)
    }
}

private struct ScreenMeterValues: View {
    let model: RulerModel

    var body: some View {
        let sample = model.meterReading
        let raster = model.board.current.raster
        let reading = sample.line
        let hit = sample.hit ?? sample.point.map { SnapResult(point: $0) }
        HStack(spacing: 15) {
            if let hit {
                PixelLoupe(raster: raster, hit: hit, power: model.lensPower)
                    .frame(width: 116, height: 100)
                    .accessibilityLabel("Magnified pixels")
            } else {
                Image(systemName: "viewfinder").font(.largeTitle).foregroundStyle(.secondary)
                    .frame(width: 116, height: 100).background(.quaternary, in: .rect(cornerRadius: 8))
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(model.text.activity(sample, in: model.board)).font(.headline)
                    Spacer(minLength: 2)
                    if let hit {
                        Text(model.text.color(raster.hex(at: hit.point)))
                            .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(reading.map { model.lengthText($0, includeUnit: false) } ?? "—")
                        .font(.system(size: 25, weight: .medium)).minimumScaleFactor(0.48)
                    Menu(model.unit.rawValue) {
                        UnitPicker(model: model)
                        Divider()
                        Menu("Precision") { PrecisionMenu(model: model) }
                    }.menuStyle(.borderlessButton).fixedSize().help("Change units or precision")
                }
                .frame(height: 31)
                if let reading {
                    if let delta = sample.comparison {
                        Text(reading.tag + "   " + model.text("%@ vs %@", model.differenceText(delta.difference, for: reading), delta.reference))
                    } else if reading.id == model.board.journal.fixedID {
                        Label(model.text("Reference %@", reading.tag), systemImage: "pin.fill")
                    } else {
                        Text(reading.title == sample.activity ? model.text("Line %@", reading.tag) : model.title(reading))
                    }
                } else { Text("Drag or hold G for gaps") }
                if let point = sample.point {
                    Text("X " + model.coordinate(point.x) + "   Y " + model.coordinate(point.y) + " px")
                        .font(.callout).foregroundStyle(.secondary)
                } else { Text("Move the pointer to inspect").font(.callout).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.77)
        }
    }
}

/// A filled circular control remains visibly selected over any image, including
/// when a display uses a grayscale filter or a non-blue accent color.
private struct ToolSwitch: ToggleStyle {
    @Environment(\.colorSchemeContrast) private var contrast

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            configuration.label
                .labelStyle(.iconOnly)
                .fontWeight(configuration.isOn ? .semibold : .regular)
                .frame(width: 32, height: 32)
                .background {
                    if configuration.isOn {
                        Circle().fill(.primary.opacity(0.16))
                            .overlay(Circle().stroke(.primary.opacity(contrast == .increased ? 0.85 : 0.38)))
                    }
                }
                .contentShape(.circle)
        }
        .accessibilityValue(configuration.isOn ? Text("On") : Text("Off"))
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// Only the controls receive a material. The image and its loupe draw from
/// the immutable raster, including when a toolbar moves across a measurement.
private struct FloatingControls: ViewModifier {
    var panel = false
    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: panel ? 22 : 26)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape)
                .overlay(shape.stroke(.separator, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.2), radius: 12, y: 2)
        }
    }
}

/// Draw measurement marks only. Hit testing uses the exact label rectangles
/// placed in this pass, including labels moved to leave room for the meter.
@MainActor
struct LiveRuler {
    let session: LiveMeasurement
    let screen: LiveScreen
    private let readings: [Reading]
    private let draft: Reading?
    let angleMark: AngleMark?

    init(session: LiveMeasurement, screen: LiveScreen) {
        self.session = session
        self.screen = screen
        draft = screen == session.activeScreen ? session.draft : nil
        var visible = session.ink(on: screen)
        if let draft, draft.line.length > 0 { visible.append(draft) }
        readings = visible
        angleMark = AngleMark(in: visible, activeID: draft?.id ?? session.readout?.reading.id,
                              fixedID: session.workingBoard?.journal.fixedID)
    }

    func draw(in bounds: CGRect, avoiding meter: CGRect?, backing: CGFloat = 2) -> [(rect: CGRect, id: Int)] {
        let model = session.model
        let viewport = Viewport(size: screen.pixels, bounds: bounds, scale: 1 / screen.scale, origin: .zero)
        var pen = Annotations(viewport: viewport, bounds: bounds, labelFontSize: 13, alignCallouts: true)
        if let meter { pen.reserve(meter.insetBy(dx: -6, dy: -6)) }
        let labels = pen.screenLines(readings, model: model, live: session, draftID: draft?.id)
        pen.angle(angleMark, model: model)
        if let index = session.missingInset, !session.previewing {
            let inset = SpacingStudy.measure(index, on: model.practice.current.raster)
            // These marks show where to aim. They must never become clickable readings.
            pen.line(inset, tag: "", caption: nil, color: Ink.orange, hint: true)
            pen.protectStroke(Segment(start: viewport.view(inset.start), end: viewport.view(inset.end)))
        }
        if let draft, session.twoPointLine {
            Ink.disk(viewport.view(draft.line.start), radius: 4, fill: .white, stroke: Ink.blue, width: 2)
        }
        if let lens = session.lens, lens.screen == screen, !session.outside, lens.source.hasSnap {
            let hit = lens.source
            let at = viewport.view(hit.point)
            if let guide = hit.midpoint {
                let span = guide.ends(through: hit.point)
                Ink.path(viewport.view(span.start), viewport.view(span.end), Ink.orange, width: 1, dash: [3, 2])
            }
            Ink.disk(at, radius: 3, fill: Ink.orange, stroke: .white, width: 1)
        }
        if let lens = session.pointerLoupe, lens.screen == screen {
            var blockers = pen.occupied
            if session.studyScreen != nil {
                blockers.append(CGRect(x: 0, y: bounds.maxY - 48, width: bounds.width, height: 48))
            }
            LivePointerLoupe.draw(lens, for: session, in: viewport, avoiding: blockers,
                                  lines: pen.protectedStrokes, backing: backing)
        }
        return labels
    }
}

extension Annotations {
    /// Use the same labels and collision rules during capture and when
    /// reviewing a group. Only the live view draws selection handles.
    @MainActor
    mutating func screenLines(_ readings: [Reading], model: RulerModel, live: LiveMeasurement? = nil,
                              draftID: Int? = nil) -> [(rect: CGRect, id: Int)] {
        var labels = [(rect: CGRect, id: Int)]()
        protect(readings)
        let board = live == nil ? model.board : live?.workingBoard
        let selected = live == nil ? board?.selected?.id : live?.readout?.reading.id
        let fixedID = board?.journal.fixedID
        let background = raster
        let adjustedID = live?.adjustedLine?.id
        let highlightedID = live?.highlighted
        let showLabels = model.showLabels
        func emphasized(_ id: Int) -> Bool { id == draftID || id == adjustedID || id == highlightedID }
        let details = readings.map { item -> String in
            guard showLabels || emphasized(item.id) else { return "" }
            let value = live?.value(for: item)
            var detail = value.map { model.caption($0.length, estimated: false) } ?? model.lengthText(item)
            if fixedID == item.id { detail += "  ·  " + model.text("Ref") }
            else if let comparison = live == nil ? board?.comparison(item, in: model.unit) : value?.comparison {
                let delta = model.differenceText(comparison.difference, for: item, includeUnit: false)
                detail += "  (" + delta + ")"
            }
            return detail
        }
        let columns = showLabels && readings.count >= 4 ? LiveLabelColumns.layout(
            protectedStrokes, captions: zip(readings, details).map { $0.tag + "  " + $1 },
            fontSize: labelFontSize, in: bounds, avoiding: occupied) : [:]
        for (index, item) in readings.enumerated() {
            let isDraft = item.id == draftID
            let adjusting = item.id == adjustedID
            let active = emphasized(item.id)
            let fixed = fixedID == item.id
            let color = fixed ? Ink.orange : (active || item.id == selected ? Ink.blue : Ink.graphite)
            raster = readings.count <= 100 ? (background ?? live?.sourcePicture(for: item)?.raster) : nil
            let count = occupied.count
            let slot = columns[index]
            if let slot {
                Ink.path(slot.from, slot.to, color.withAlphaComponent(0.8), width: 1)
                Ink.chip(slot.text, rect: slot.rect, fill: color)
                reserve(slot.rect.insetBy(dx: -3, dy: -2))
            }
            let caption = slot == nil && (showLabels || active) ? details[index] : nil
            line(item.line, tag: item.tag, caption: caption, color: color,
                 active: adjusting ? model.board.activeEnd : (active ? .end : nil), handles: active)
            if occupied.count > count, let rect = occupied.last, !isDraft { labels.append((rect, item.id)) }
        }
        return labels
    }
}
