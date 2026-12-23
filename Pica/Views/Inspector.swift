import SwiftUI

struct Inspector: View {
    @Bindable var model: RulerModel
    var board: Board { model.board }
    var item: Reading? { board.selected }
    var scale: Calibration { board.current.calibration }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            readout.padding(.horizontal, 18).padding(.vertical, 17)
            Divider()
            comparisonHeader.padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 10)
            measurementList
            Divider()
            endpoints.padding(.horizontal, 16).padding(.vertical, 13)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let item {
                    Text(item.title).font(.headline).lineLimit(1).help(item.title)
                    if item.id == board.journal.fixedID {
                        Image(systemName: "pin.fill").foregroundStyle(.orange).help("Fixed reference")
                    }
                } else { Text("Length").font(.headline) }
                Spacer()
                Button { model.copy(.value) } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.borderless)
                    .help("Copy length (⌘C)").accessibilityLabel("Copy length")
                    .disabled(item == nil || scale.pixelsPerUnit(model.unit) == nil)
                Menu {
                    Button("Copy Details") { model.copy(.detail) }.disabled(item == nil)
                    Button("Rename…") { model.sheet = .rename }.disabled(item == nil)
                    Button("Zoom to Line") { model.canvas?.zoomToSelection() }.disabled(item == nil)
                    Divider()
                    Button("Delete Line", role: .destructive) { if let item { board.remove(item.id) } }.disabled(item == nil)
                } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Line actions")
            }
            if scale.pixelsPerUnit(model.unit) == nil {
                Button("Calibrate " + model.unit.rawValue + "…") { model.sheet = .calibration }
                    .controlSize(.large)
                    .frame(minHeight: 42)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    let number = item.flatMap { board.length($0, in: model.unit) }
                    Text(Readout.number(number, digits: model.precision))
                        .font(.system(size: 38, weight: .medium)).monospacedDigit()
                        .minimumScaleFactor(0.45).lineLimit(1)
                    Text(model.unit.rawValue).font(.system(size: 19, weight: .medium)).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    if let item, model.unit != .pixel {
                        ViewThatFits(in: .horizontal) {
                            Text(Readout.length(item.line.length, unit: .pixel, digits: model.precision))
                                .monospacedDigit().font(.callout).foregroundStyle(.secondary)
                                .fixedSize()
                                .help("Original length. One image pixel spans " +
                                      Readout.length(scale.convert(1, to: model.unit), unit: model.unit, digits: 6) + ".")
                            Color.clear.frame(width: 0, height: 0)
                        }
                    }
                }
                .frame(height: 44, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
            if let item, let comparison = board.comparison(item, in: model.unit) {
                HStack(spacing: 5) {
                    Text(model.display(comparison.difference, signed: true))
                        .fontWeight(.semibold).foregroundStyle(deltaColor(comparison.difference))
                    Text("vs " + comparison.reference).foregroundStyle(.secondary)
                    if let percent = comparison.percentage {
                        Text("(" + Readout.number(percent, digits: 2, signed: true) + "%)")
                            .foregroundStyle(.secondary)
                    }
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            } else if let item, let target = board.journal.target, target.amount(for: item.line) == nil {
                Text("Axis targets skip diagonals.").foregroundStyle(.secondary)
            } else if let item, board.journal.reference(for: item.id) != nil || board.journal.target != nil {
                Button("Calibrate to compare…") { model.calibrateToCompare(item) }.buttonStyle(.link)
            } else {
                Text(summaryHint).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
            }
            HStack(spacing: 12) {
                metric("Δx", item.flatMap { scale.convert($0.line.dx, to: model.unit) })
                metric("Δy", item.flatMap { scale.convert($0.line.dy, to: model.unit) })
                metric("Angle", item?.line.angle, suffix: "°")
            }
            .padding(.top, 3)
        }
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
            Text(Readout.number(number, digits: min(model.precision, 3)) + (number == nil ? "" : suffix))
                .monospacedDigit().fontWeight(.medium).lineLimit(1).minimumScaleFactor(0.65)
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
                    board.select(nil)
                    model.sheet = .endpoints
                } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless).help("Enter a new line by coordinates (⌘N)")
                .accessibilityLabel("Add by coordinates")
                Menu {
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
            HStack {
                Text("Compare with").foregroundStyle(.secondary)
                Spacer(minLength: 2)
                Picker("Compare with", selection: Binding(get: {
                    board.journal.target != nil ? -2 : (board.journal.fixedID ?? 0)
                }, set: { choice in
                    if choice == -1 { model.sheet = .target }
                    if choice >= 0 { board.setReference(choice == 0 ? nil : choice) }
                })) {
                    Text("Previous line").tag(0)
                    if let target = board.journal.target { Text(target.title).tag(-2) }
                    Text(board.journal.target != nil ? "Edit Target…" : "Set Target…").tag(-1)
                    if !board.journal.readings.isEmpty { Divider() }
                    ForEach(board.journal.readings) { line in
                        Text(line.name.isEmpty ? line.title : line.tag + " · " + line.name).tag(line.id)
                    }
                }.labelsHidden().frame(width: 136)
            }
        }
    }

    private var measurementList: some View {
        VStack(spacing: 0) {
            if board.journal.readings.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "ruler").font(.title2)
                    Text("No measurements yet").font(.callout)
                    Text("Hold G over a gap and click.").font(.caption)
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 4) {
                    Text("Line").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Length").frame(width: 71, alignment: .trailing)
                    Text(board.journal.target != nil ? "Δ Target" : (board.journal.fixed.map { "Δ vs " + $0.tag } ?? "Δ Prev.")).frame(width: 65, alignment: .trailing)
                    Color.clear.frame(width: 18, height: 1)
                }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 17).padding(.bottom, 5)
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(board.journal.readings) { line in
                                row(line).id(line.id)
                            }
                        }.padding(.horizontal, 9).padding(.bottom, 8)
                    }
                    .onChange(of: board.journal.selectedID) { _, next in
                        if let next { proxy.scrollTo(next) }
                    }
                }
                if board.journal.readings.count >= 3 { spread }
            }
        }
        .frame(minHeight: 78, maxHeight: .infinity)
    }

    private var spread: some View {
        let lengths = board.journal.readings.compactMap { board.length($0, in: model.unit) }
        return HStack {
            Text("Longest − shortest").foregroundStyle(.secondary)
            Spacer()
            if let high = lengths.max(), let low = lengths.min(), lengths.count == board.journal.readings.count {
                Text(model.display(Readout.delta(high, low))).monospacedDigit().lineLimit(1)
            } else { Text("—") }
        }.font(.caption).padding(.horizontal, 17).padding(.vertical, 8)
    }

    private func row(_ line: Reading) -> some View {
        let current = line.id == board.journal.selectedID
        let fixed = line.id == board.journal.fixedID
        let comparison = board.comparison(line, in: model.unit)
        let source = board.picture(line.source)
        let length = board.length(line, in: model.unit)
        return HStack(spacing: 4) {
            Button {
                board.select(line.id)
                model.canvas?.window?.makeFirstResponder(model.canvas)
                model.canvas?.hideCursorInfo()
            } label: {
                HStack(spacing: 4) {
                    HStack(spacing: 6) {
                        Text(line.tag)
                            .font(.system(size: 11.5, weight: .bold, design: .rounded))
                            .foregroundStyle(fixed ? .orange : (current ? Color.accentColor : .primary))
                        if !line.name.isEmpty || board.pictures.count > 1 {
                            Text(line.name.isEmpty ? (source?.name ?? "") : line.name)
                                .font(.callout).lineLimit(1).truncationMode(.tail)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(Readout.number(length, digits: model.precision))
                        .frame(width: 71, alignment: .trailing)
                    if let comparison {
                        Text(Readout.number(comparison.difference, digits: model.precision, signed: true))
                            .foregroundStyle(deltaColor(comparison.difference)).frame(width: 65, alignment: .trailing)
                    } else {
                        Text(fixed ? "Base" : "—").foregroundStyle(.secondary).frame(width: 65, alignment: .trailing)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.62).monospacedDigit()
                .frame(height: 31).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(model.detail(line))
            .accessibilityLabel(model.detail(line))
            .accessibilityAddTraits(current ? .isSelected : [])
            Button { board.toggleReference(line.id) } label: {
                Image(systemName: fixed ? "pin.fill" : "pin").font(.system(size: 11, weight: .medium))
                    .frame(width: 18, height: 24)
                    .foregroundStyle(fixed ? Color.orange : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(fixed ? "Compare each line with the previous one" : "Use " + line.tag + " as reference")
            .accessibilityLabel(fixed ? "Unpin reference" : "Use " + line.tag + " as reference")
        }
        .padding(.horizontal, 8)
        .background {
            RoundedRectangle(cornerRadius: 7)
                .fill(current ? Color.accentColor.opacity(0.14) : (board.highlightedID == line.id ? Color.secondary.opacity(0.09) : .clear))
        }
        .onHover { inside in
            if inside { board.highlightedID = line.id }
            else if board.highlightedID == line.id { board.highlightedID = nil }
        }
        .contextMenu {
            Button("Copy Details") { board.select(line.id); model.copy(.detail) }
            Button(fixed ? "Unpin Reference" : "Use as Reference") { board.toggleReference(line.id) }
            Button("Rename…") { board.select(line.id); model.sheet = .rename }
            Button("Edit Endpoints…") { board.select(line.id); model.sheet = .endpoints }
            Divider()
            Button("Delete Line", role: .destructive) { board.remove(line.id) }
        }
    }

    private var endpoints: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("Endpoints").font(.headline)
                Text("px").foregroundStyle(.secondary)
                Spacer()
                Button(item == nil ? "Add…" : "Fine-tune…") { model.sheet = .endpoints }
                    .buttonStyle(.link)
            }
            if let item {
                ForEach(Segment.End.allCases, id: \.self) { end in
                    let point = item.line[end]
                    Button {
                        board.activeEnd = end
                        model.canvas?.window?.makeFirstResponder(model.canvas)
                        model.canvas?.inspectEndpoint()
                    } label: {
                        HStack {
                            Image(systemName: board.activeEnd == end ? "circle.inset.filled" : "circle")
                                .foregroundStyle(board.activeEnd == end ? Color.accentColor : .secondary)
                            Text(end.rawValue)
                            Spacer()
                            Text("x " + Readout.number(point.x)).frame(minWidth: 58, alignment: .trailing)
                            Text("y " + Readout.number(point.y)).frame(minWidth: 58, alignment: .trailing)
                        }
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .monospacedDigit().contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(board.activeEnd == end ? .isSelected : [])
                }
                HStack {
                    Button("Start at Midpoint") { model.canvas?.beginAtMidpoint() }
                        .controlSize(.small).help("Begin the next line at the exact midpoint (M)")
                    Spacer()
                    Text("Arrows · 1 px").font(.caption).foregroundStyle(.secondary)
                }.padding(.top, 3)
            } else {
                Text("Select a line to fine-tune either end.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    private func deltaColor(_ delta: CGFloat) -> Color {
        if delta == 0 { return .green }
        return delta > 0 ? Color(nsColor: .systemOrange) : Color(nsColor: .systemTeal)
    }
}
