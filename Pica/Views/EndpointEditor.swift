import AppKit
import SwiftUI

/// Inspect both ends on their original pixel grids without losing the whole measurement
/// to a canvas zoom. Field edits remain local until Done, then become one undo step.
struct EndpointEditor: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var inputs: [String]
    @State private var name: String
    @State private var step: CGFloat
    @FocusState private var focused: Int?
    private let original: Reading?

    init(model: RulerModel, adding: Bool = false) {
        self.model = model
        _step = State(initialValue: model.arrowStep.pixels)
        let selection = adding ? nil : model.board.selected
        original = selection
        let line = selection?.line ?? Segment(start: .zero, end: .zero)
        _inputs = State(initialValue: [line.start.x, line.start.y, line.end.x, line.end.y].map(Input.exact))
        _name = State(initialValue: selection.map(model.nameForEditing) ?? "")
    }

    var picture: Picture { model.board.current }
    var size: CGSize { picture.raster.size }

    private func point(_ row: Int) -> CGPoint? {
        guard let x = Input.number(inputs[row * 2]), let y = Input.number(inputs[row * 2 + 1]) else { return nil }
        let sample = CGPoint(x: x, y: y)
        return sample.clamped(to: size) == sample ? sample : nil
    }

    private var proposed: Segment? {
        guard let start = point(0), let end = point(1), start != end else { return nil }
        return Segment(start: start, end: end)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text(model.text(original == nil ? "New Measurement" : "Fine-tune Endpoints")).font(.title2.bold())
                Spacer()
                Text(picture.sizeLabel + "  ·  " + picture.densityLabel).foregroundStyle(.secondary).monospacedDigit()
            }
            TextField("Line name (optional)", text: $name)
            HStack(alignment: .top, spacing: 22) {
                column(0)
                column(1)
            }
            HStack {
                Text("Arrow step").foregroundStyle(.secondary)
                Picker("Arrow step", selection: $step) {
                    ForEach(ArrowStep.allCases) { item in Text(item.label).tag(item.pixels) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 206)
                Spacer()
                Text("Click a grid to reposition.").foregroundStyle(.secondary).font(.callout)
            }
            Divider()
            if let proposed {
                formula(proposed)
            } else {
                Text("Enter two different points within the image. X starts at the left edge and Y at the top.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .frame(height: 50, alignment: .leading)
            }
            HStack {
                if let original {
                    Button("Reset") {
                        set(original.line.start, row: 0)
                        set(original.line.end, row: 1)
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(model.text(original == nil ? "Add" : "Done")) { save() }
                    .keyboardShortcut(.defaultAction).disabled(proposed == nil)
            }
        }
        .padding(22).frame(width: 564)
        .onAppear { focused = original == nil || model.board.activeEnd == .start ? 0 : 2 }
    }

    private func column(_ row: Int) -> some View {
        let sample = point(row)
        let title = model.text(row == 0 ? "Start" : "End")
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if let sample {
                    Text(model.text.color(picture.raster.hex(at: sample))).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                }
            }
            EndpointLens(raster: picture.raster, point: sample, step: step, label: model.text("%@ pixel grid", title)) { updated in
                set(updated, row: row)
            }
            .frame(height: 150)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator, lineWidth: 0.5))
            .help("Click a boundary, then press arrow keys to nudge this endpoint.")
            HStack(spacing: 7) {
                ForEach(0..<2, id: \.self) { col in
                    let n = row * 2 + col
                    let axis = col == 0 ? "X" : "Y"
                    Text(axis).foregroundStyle(.secondary)
                    TextField(title + " " + axis, text: $inputs[n])
                        .focused($focused, equals: n)
                        .monospacedDigit().multilineTextAlignment(.trailing)
                }
            }
            HStack(spacing: 7) {
                nudgeButton("left", row: row, dx: -step)
                nudgeButton("right", row: row, dx: step)
                nudgeButton("up", row: row, dy: -step)
                nudgeButton("down", row: row, dy: step)
            }.disabled(sample == nil)
        }.frame(maxWidth: .infinity)
    }

    private func nudgeButton(_ direction: String, row: Int, dx: CGFloat = 0, dy: CGFloat = 0) -> some View {
        Button {
            if var sample = point(row) {
                sample.x += dx
                sample.y += dy
                set(sample.clamped(to: size), row: row)
            }
        } label: {
            Image(systemName: "arrow." + direction).frame(maxWidth: .infinity)
        }
        .accessibilityLabel(model.text("Move %@ %@", model.text(row == 0 ? "start" : "end"), model.text(direction)))
    }

    private func formula(_ line: Segment) -> some View {
        let length = picture.calibration.convert(line.length, to: model.unit)
        let formula = "√(" + Readout.number(abs(line.dx), digits: 6) + "² + "
            + Readout.number(abs(line.dy), digits: 6) + "²) = " + Readout.length(line.length, unit: .pixel, digits: 6)
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(formula).font(.system(.callout, design: .monospaced))
                if let factor = picture.calibration.pixelsPerUnit(model.unit), model.unit != .pixel {
                    Text(model.text("Divide by %@ px per %@", Readout.number(factor, digits: 6), model.unit.rawValue))
                        .font(.callout).foregroundStyle(.secondary)
                } else if length == nil {
                    Text("This unit needs calibration.").foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 12)
            Text(model.caption(length)).font(.title2.weight(.medium)).monospacedDigit()
        }
        .minimumScaleFactor(0.85).lineLimit(2)
        .frame(minHeight: 50)
    }

    private func set(_ sample: CGPoint, row: Int) {
        inputs[row * 2] = Input.exact(sample.x)
        inputs[row * 2 + 1] = Input.exact(sample.y)
    }

    private func save() {
        guard let proposed else { return }
        if let original {
            let stored = model.storedName(name, for: original)
            model.board.change {
                $0.revise(original.id, line: proposed)
                $0.rename(original.id, name: stored)
            }
        } else { model.board.add(proposed, name: String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(64))) }
        model.canvas?.cancelDraft()
        model.canvas?.revealSelection()
        dismiss()
    }
}

private struct EndpointLens: NSViewRepresentable {
    let raster: Raster
    let point: CGPoint?
    let step: CGFloat
    let label: String
    let update: (CGPoint) -> Void

    func makeNSView(context: Context) -> LensView { LensView(frame: .zero) }

    func updateNSView(_ view: LensView, context: Context) {
        view.input = self
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.group)
        view.setAccessibilityLabel(label)
        if let point { view.setAccessibilityValue("X " + Input.exact(point.x) + ", Y " + Input.exact(point.y)) }
        view.needsDisplay = true
    }

    final class LensView: NSView {
        var input: EndpointLens?
        let cell: CGFloat = 12
        override var acceptsFirstResponder: Bool { true }
        override var isFlipped: Bool { true }

        override func draw(_ dirtyRect: NSRect) {
            guard let input, let point = input.point, let ctx = NSGraphicsContext.current?.cgContext else {
                NSColor.controlBackgroundColor.setFill()
                NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
                return
            }
            RulerCanvas.drawPixels(of: input.raster, centeredAt: point, inside: bounds,
                                   cell: cell, backing: window?.backingScaleFactor ?? 2,
                                   context: ctx, hit: SnapResult(point: point))
            if window?.firstResponder === self {
                NSColor.controlAccentColor.setStroke()
                let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
                outline.lineWidth = 2
                outline.stroke()
            }
        }

        override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
        override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

        override func mouseDown(with event: NSEvent) {
            guard let input, let point = input.point else { return }
            window?.makeFirstResponder(self)
            let location = convert(event.locationInWindow, from: nil)
            let new = CGPoint(x: point.x + (location.x - bounds.midX) / cell,
                              y: point.y + (location.y - bounds.midY) / cell)
            input.update(new.roundedToPixel().clamped(to: input.raster.size))
        }

        override func keyDown(with event: NSEvent) {
            guard let input, var point = input.point else { return super.keyDown(with: event) }
            switch event.keyCode {
            case 123: point.x -= input.step
            case 124: point.x += input.step
            case 125: point.y += input.step
            case 126: point.y -= input.step
            default: return super.keyDown(with: event)
            }
            input.update(point.clamped(to: input.raster.size))
        }
    }
}
