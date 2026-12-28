import SwiftUI

struct Inspector: View {
    @Bindable var model: RulerModel
    @State private var roomForPreviews = false
    var board: Board { model.board }
    var item: Reading? { board.selected }
    var scale: Calibration { board.current.calibration }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !board.journal.readings.isEmpty {
                readout.padding(.horizontal, 16).padding(.vertical, 16)
                Divider()
            }
            comparisonHeader.padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 10)
            measurementList
            if !board.journal.readings.isEmpty {
                Divider()
                endpoints.padding(.horizontal, 16).padding(.vertical, 13)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.height >= 585 && proxy.size.width >= 280
        } action: { roomForPreviews = $0 }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let item {
                    Text((item.name.isEmpty ? "" : item.tag + "   ") + model.title(item))
                        .font(.headline).lineLimit(1).help(model.title(item))
                    if item.id == board.journal.fixedID {
                        Image(systemName: "pin.fill").accessibilityLabel("Fixed reference").help("Fixed reference")
                    }
                } else { Text("Length").font(.headline) }
                Spacer(minLength: 4)
                if let item, let estimated = board.scaleToVerify(for: item, in: model.unit) {
                    Button(estimated.source == item.source ? model.text("Verify Scale…") : model.text("Verify %@…", estimated.tag)) {
                        model.verifyScale(for: estimated)
                    }
                    .buttonStyle(.link).font(.callout).fixedSize()
                    .help(model.text("This result uses an estimated image scale for line %@.", estimated.tag))
                    .accessibilityLabel(model.text("Verify image scale for line %@", estimated.tag))
                }
                Button { model.copy(.value) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless)
                    .help("Copy length (⌘C)").accessibilityLabel("Copy length")
                    .disabled(item == nil || scale.pixelsPerUnit(model.unit) == nil)
                Menu {
                    Menu("Precision") { PrecisionMenu(model: model) }
                    Divider()
                    Button("Copy Details") { model.copy(.detail) }.disabled(item == nil)
                    Button("Rename…") { model.sheet = .rename }.disabled(item == nil)
                    Button("Zoom to Line") { model.canvas?.zoomToSelection() }.disabled(item == nil)
                    Divider()
                    Button("Delete Line", role: .destructive) { if let item { board.remove(item.id) } }.disabled(item == nil)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Line actions")
            }
            if scale.pixelsPerUnit(model.unit) == nil {
                Button(model.text("Calibrate %@…", model.unit.rawValue)) { model.sheet = .calibration }
                    .controlSize(.large)
                    .frame(minHeight: 42)
            } else {
                length
            }
            if let item, let comparison = board.comparison(item, in: model.unit) {
                difference(comparison, for: item)
            } else if let item, let target = board.journal.target, target.amount(for: item.line) == nil {
                Text("Axis targets skip diagonals.").foregroundStyle(.secondary)
            } else if let item, board.journal.reference(for: item.id) != nil || board.journal.target != nil {
                Button("Calibrate to compare…") { model.calibrateToCompare(item) }.buttonStyle(.link)
            } else {
                Text(model.text(summaryHint)).foregroundStyle(.secondary).lineLimit(2)
            }
            HStack(alignment: .top, spacing: 10) {
                metric("Δx", item.flatMap { scale.convert($0.line.dx, to: model.unit) })
                metric("Δy", item.flatMap { scale.convert($0.line.dy, to: model.unit) })
                metric(model.text("Angle"), item?.line.angle, suffix: "°")
            }
            .padding(.top, 3)
        }
    }

    private var length: some View {
        let value = item.flatMap { board.length($0, in: model.unit) }
        let rounded = Readout.isRounded(value, digits: model.precision)
        let estimated = board.current.estimatesScale(for: model.unit)
        let measure = HStack(alignment: .firstTextBaseline, spacing: 6) {
            if rounded || estimated {
                Text("≈").font(.title2).foregroundStyle(.secondary)
                    .help(model.text(estimated ? "Based on an estimated image scale" : "Rounded to the selected precision"))
            }
            Text(model.number(value))
                .font(.system(size: 36, weight: .medium)).monospacedDigit()
                .minimumScaleFactor(0.43).lineLimit(1)
                .help(Readout.length(value, unit: model.unit, digits: 6))
            Menu {
                UnitPicker(model: model)
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
            } label: {
                Text(model.unit.rawValue).font(.title3.weight(.medium))
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel("Unit and precision").accessibilityValue(model.unit.rawValue)
            .help("Change units or precision")
        }
        return ViewThatFits(in: .horizontal) {
            if let item, model.unit != .pixel {
                let source = Text(model.coordinate(item.line.length) + " px")
                    .monospacedDigit().font(.callout).foregroundStyle(.secondary).fixedSize()
                    .help(model.text("Original length. One image pixel spans %@.",
                                     Readout.length(scale.convert(1, to: model.unit), unit: model.unit, digits: 6)))
                HStack(alignment: .firstTextBaseline) { measure.fixedSize(); Spacer(minLength: 8); source }
                VStack(alignment: .leading, spacing: 2) { measure; source }
            } else { measure }
        }
        .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func difference(_ comparison: Comparison, for line: Reading) -> some View {
        let delta = Text(model.differenceText(comparison.difference, for: line)).fontWeight(.semibold)
        let reference = Text(model.text("vs %@", comparison.reference)).foregroundStyle(.secondary)
        let parts = Group {
            if model.resolvedLanguage == .simplifiedChinese {
                reference
                delta
            } else {
                delta
                reference
            }
        }
        return ViewThatFits(in: .horizontal) {
            if let percent = comparison.percentage {
                let proportion = Text("(" + model.number(percent, signed: true) + "%)").foregroundStyle(.secondary)
                HStack(spacing: 5) { parts; proportion }.fixedSize()
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) { parts }
                    proportion.font(.callout)
                }.fixedSize()
                VStack(alignment: .leading, spacing: 2) {
                    delta
                    reference.font(.callout)
                    proportion.font(.callout)
                }
            } else {
                HStack(spacing: 5) { parts }
            }
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    private var summaryHint: String {
        if item == nil { return "Drag a line or hold G over a gap." }
        if board.journal.fixedID == item?.id { return "Reference for all other lines" }
        if board.journal.readings.count == 1 { return "Draw another line to compare." }
        return "First line in this set"
    }

    private func metric(_ title: String, _ number: CGFloat?, suffix: String = "") -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(model.number(number) + (number == nil ? "" : suffix))
                .monospacedDigit().fontWeight(.medium).lineLimit(2).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var comparisonHeader: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("Measurements").font(.headline)
                Text(String(board.journal.readings.count)).foregroundStyle(.secondary).monospacedDigit()
                Spacer()
                Button {
                    model.sheet = .newMeasurement
                } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless).help("Enter a new line by coordinates (⌘N)")
                .accessibilityLabel("Add by coordinates")
                Menu {
                    if model.prefersLibrarySave {
                        Button("Save to Library") { model.saveReviewedScreen() }.disabled(!model.canSaveReviewedScreen)
                    }
                    Button("Save Measurement Set…") { model.saveMeasurementSet() }.disabled(!model.ready)
                    Button("Copy Table") { model.copy(.table) }
                    Button("Export CSV…") { model.save(csv: true) }
                    Button("Export Marked Image…") { model.save(csv: false) }.disabled(board.visible.isEmpty)
                    Divider()
                    Button("Clear Measurements", role: .destructive) { board.clear() }
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .disabled(board.journal.readings.isEmpty).accessibilityLabel("Measurement actions")
            }
            HStack(spacing: 10) {
                Text("Compare with").foregroundStyle(.secondary).fixedSize()
                Picker("Compare with", selection: Binding(get: {
                    board.journal.target != nil ? -2 : (board.journal.fixedID ?? 0)
                }, set: { choice in
                    if choice == -1 { model.sheet = .target }
                    if choice >= 0 { board.setReference(choice == 0 ? nil : choice) }
                })) {
                    Text("Previous line").tag(0)
                    if let target = board.journal.target {
                        Text(target.title.count <= 18 ? target.title : model.text(target.vertical == nil ? "Target Length" : "Axis Targets")).tag(-2)
                    }
                    Text(model.text(board.journal.target != nil ? "Edit Target…" : "Set Target…")).tag(-1)
                    if !board.journal.readings.isEmpty { Divider() }
                    ForEach(board.journal.readings) { line in
                        Text((line.name.isEmpty ? "" : line.tag + " · ") + model.title(line)).tag(line.id)
                    }
                }.labelsHidden().frame(maxWidth: .infinity, alignment: .trailing)
                    .help(board.journal.target?.title ?? board.journal.fixed.map(model.title) ?? model.text("Previous line"))
            }
        }
    }

    private var numberWidth: CGFloat {
        65 + CGFloat(max(0, model.precision - 3)) * 6
    }

    private var selection: Binding<Int?> {
        Binding(get: { board.journal.selectedID }, set: { id in
            guard id != board.journal.selectedID else { return }
            model.canvas?.cancelDraft()
            board.select(id)
            model.canvas?.hideCursorInfo()
            model.canvas?.window?.makeFirstResponder(model.canvas)
        })
    }

    private var measurementList: some View {
        VStack(spacing: 0) {
            if board.journal.readings.isEmpty {
                ContentUnavailableView {
                    Label("No Measurements", systemImage: "ruler")
                } description: {
                    Text("Drag a line, or hold G over a gap and click to measure it.")
                } actions: {
                    Button("Enter Coordinates…") { model.sheet = .endpoints }
                }
            } else {
                HStack(spacing: 4) {
                    Text("Line").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Length").frame(width: numberWidth, alignment: .trailing)
                    Text(board.journal.target != nil ? model.text("Δ Target") : (board.journal.fixed.map { model.text("Δ vs %@", $0.tag) } ?? model.text("Δ Prev."))).frame(width: numberWidth, alignment: .trailing)
                    Color.clear.frame(width: 18, height: 1)
                }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 16).padding(.bottom, 4)
                ScrollViewReader { proxy in
                    List(selection: selection) {
                        ForEach(board.journal.readings) { line in
                            row(line)
                                .tag(line.id)
                                .listRowSeparator(.hidden)
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.vertical, 2, for: .scrollContent)
                    .environment(\.defaultMinListRowHeight, 27)
                    .onChange(of: board.journal.selectedID, initial: true) { _, next in
                        if let next { proxy.scrollTo(next) }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { old, height in
                        guard height < old, let selected = board.journal.selectedID else { return }
                        // NSTableView applies its clip bounds after SwiftUI has
                        // proposed the new height.
                        Task { @MainActor in
                            await Task.yield()
                            guard selected == board.journal.selectedID else { return }
                            proxy.scrollTo(selected, anchor: .center)
                        }
                    }
                }
                .id(board.id)
                if board.journal.readings.count >= 3 { spread }
            }
        }
        .frame(minHeight: 78, maxHeight: .infinity)
    }

    private var spread: some View {
        HStack(spacing: 5) {
            if board.journal.target != nil || board.journal.fixedID != nil {
                if let result = board.differenceSummary(in: model.unit) {
                    if result.allMatch {
                        Label(model.text("All %@ match", String(result.total)), systemImage: "checkmark")
                        Spacer(minLength: 4)
                        Text(model.caption(0, estimated: false))
                    } else if let source = result.unverified, result.difference == 0, result.compared == result.total {
                        Button(model.text("Verify scale for %@…", source.tag)) { model.verifyScale(for: source) }
                            .buttonStyle(.link)
                            .help("Check the image scale before confirming a match")
                        Spacer(minLength: 4)
                        Text(model.caption(0, estimated: true))
                    } else {
                        let partial = result.compared < result.total
                        Text(partial ? model.text("Largest Δ · %@/%@", String(result.compared), String(result.total)) :
                                model.text(result.unverified == nil ? "Largest difference" : "Largest Δ · estimate"))
                            .help(model.text(partial ? "Only comparable lines count. Check scales and axis targets." :
                                  "Largest absolute difference, shown with its sign"))
                        Spacer(minLength: 4)
                        let value = model.differenceText(result.difference, for: result.line)
                        Button(result.line.tag + "  " + value) {
                            selection.wrappedValue = result.line.id
                            model.canvas?.revealSelection()
                        }
                        .buttonStyle(.link)
                        .help(model.text("Show %@", model.title(result.line)))
                        .accessibilityLabel(model.text("Show line %@, difference %@", result.line.tag, value))
                    }
                } else {
                    Text("No comparable measurements")
                    Spacer()
                }
            } else {
                rangeSummary
            }
        }
        .font(.callout).monospacedDigit().foregroundStyle(.secondary)
        .lineLimit(1).minimumScaleFactor(0.86)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private var rangeSummary: some View {
        HStack {
            Text("Longest − shortest").foregroundStyle(.secondary)
            Spacer()
            if let range = board.lengthRange(in: model.unit) {
                let estimate = board.journal.readings.contains { board.picture($0.source)?.estimatesScale(for: model.unit) == true }
                Text(model.caption(range, estimated: estimate)).monospacedDigit().lineLimit(1)
            } else { Text("—") }
        }
    }

    private func row(_ line: Reading) -> some View {
        let fixed = line.id == board.journal.fixedID
        let comparison = board.comparison(line, in: model.unit)
        let source = board.picture(line.source)
        let length = model.lengthText(line, includeUnit: false)
        let difference = comparison.map { model.differenceText($0.difference, for: line, includeUnit: false) }
            ?? (fixed ? model.text("Base") : "—")
        let compact = max(length.count, difference.count) <= (model.precision > 3 ? 11 : 9)
        let caption = board.pictures.count > 1 ? source.map(model.text.pictureName) : nil
        let detail = model.detail(line)
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    HStack(spacing: 7) {
                        Text(line.tag).font(.callout.weight(.semibold)).fixedSize()
                        if !line.name.isEmpty {
                            Text(model.title(line)).font(.callout).lineLimit(1)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    if compact {
                        Text(length).frame(width: numberWidth, alignment: .trailing)
                        Text(difference).foregroundStyle(comparison == nil ? .secondary : .primary)
                            .frame(width: numberWidth, alignment: .trailing)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.85)
                if !compact {
                    Text(model.text("Length") + "  " + length)
                    Text("Δ  " + difference)
                }
                if let caption {
                    Text(caption).foregroundStyle(.secondary).font(.caption).lineLimit(1).truncationMode(.middle)
                }
            }
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(detail)
            .help(detail)
            Button { board.toggleReference(line.id) } label: {
                Image(systemName: fixed ? "pin.fill" : "pin").font(.callout.weight(.medium))
                    .frame(width: 18, height: 24)
                    .foregroundStyle(fixed ? .primary : .secondary)
            }
            .buttonStyle(.plain)
            .help(fixed ? model.text("Compare each line with the previous one") : model.text("Use %@ as reference", line.tag))
            .accessibilityLabel(fixed ? model.text("Unpin reference") : model.text("Use %@ as reference", line.tag))
        }
        .contentShape(Rectangle())
        .onHover { inside in
            if inside { board.highlightedID = line.id }
            else if board.highlightedID == line.id { board.highlightedID = nil }
        }
        .contextMenu {
            Button("Copy Details") { board.select(line.id); model.copy(.detail) }
            Button(model.text(fixed ? "Unpin Reference" : "Use as Reference")) { board.toggleReference(line.id) }
            Button("Rename…") { board.select(line.id); model.sheet = .rename }
            Button("Edit Endpoints…") { board.select(line.id); model.sheet = .endpoints }
            Divider()
            Button("Delete Line", role: .destructive) { board.remove(line.id) }
        }
    }

    private func selectEndpoint(_ end: Segment.End) {
        board.activeEnd = end
        model.canvas?.window?.makeFirstResponder(model.canvas)
        model.canvas?.inspectEndpoint()
    }

    private func endpointPreview(_ point: CGPoint, end: Segment.End) -> some View {
        let chosen = board.activeEnd == end
        let coordinates = model.coordinate(point.x) + ", " + model.coordinate(point.y)
        return Button { selectEndpoint(end) } label: {
            VStack(alignment: .leading, spacing: 5) {
                PixelLoupe(raster: board.current.raster, hit: SnapResult(point: point), power: model.lensPower)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(chosen ? Color.accentColor : Color(nsColor: .separatorColor),
                                          lineWidth: chosen ? 2 : 0.5)
                    }
                HStack(spacing: 4) {
                    Image(systemName: chosen ? "circle.inset.filled" : "circle")
                        .foregroundStyle(chosen ? Color.accentColor : .secondary)
                    Text(model.text(end.rawValue))
                    Spacer(minLength: 0)
                }
                .font(.callout)
                Text(coordinates).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .help(coordinates + " px")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(model.text("Inspect %@ at %@×. Use arrows to adjust.", model.text(end.rawValue.lowercased()), String(model.lensPower)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.text(end == .start ? "Start point" : "End point"))
        .accessibilityValue(model.text("%@ pixels", coordinates))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var endpoints: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Endpoints").font(.headline)
                Text("px").foregroundStyle(.secondary)
                Spacer()
                Button(model.text(item == nil ? "Add…" : "Edit…")) { model.sheet = .endpoints }
                    .controlSize(.small).help("Edit endpoint coordinates (⌘E)")
            }
            if let item {
                if roomForPreviews && model.loupe && board.journal.readings.count <= 3 {
                    HStack(spacing: 12) {
                        ForEach(Segment.End.allCases, id: \.self) { end in
                            endpointPreview(item.line[end], end: end)
                        }
                    }
                } else {
                    ForEach(Segment.End.allCases, id: \.self) { end in
                        let point = item.line[end]
                        Button {
                            selectEndpoint(end)
                        } label: {
                            HStack {
                                Image(systemName: board.activeEnd == end ? "circle.inset.filled" : "circle")
                                    .foregroundStyle(board.activeEnd == end ? Color.accentColor : .secondary)
                                Text(model.text(end.rawValue))
                                Spacer()
                                Text("x " + model.coordinate(point.x)).frame(minWidth: 58, alignment: .trailing)
                                Text("y " + model.coordinate(point.y)).frame(minWidth: 58, alignment: .trailing)
                            }
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .monospacedDigit().contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(board.activeEnd == end ? .isSelected : [])
                    }
                }
                HStack {
                    Button("Start at Midpoint") { model.canvas?.beginLine(at: .midpoint) }
                        .disabled(model.canvas?.canBeginLine != true)
                        .controlSize(.small).help("Begin the next line at the exact midpoint (⌘M or M)")
                    Spacer()
                    Menu(model.text("Arrows · %@", model.arrowStep.label)) {
                        Picker("Arrow Key Step", selection: $model.arrowStep) {
                            ForEach(ArrowStep.allCases) { choice in Text(choice.label).tag(choice) }
                        }.pickerStyle(.inline)
                    }.menuStyle(.borderlessButton).fixedSize().font(.callout)
                        .help("Choose the arrow key step in original pixels")
                }.padding(.top, 3)
            } else {
                Text("Select a line to fine-tune either end.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
