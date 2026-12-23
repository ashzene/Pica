import SwiftUI

struct ScreenRuler: View {
    @Bindable var model: RulerModel
    @State private var controlFrame = CGRect.zero

    var body: some View {
        ZStack(alignment: model.barAtTop ? .top : .bottom) {
            CanvasHost(model: model, fullScreen: true, controlFrame: controlFrame)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                if let toast = model.toast {
                    Text(toast).font(.callout).padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                }
                HStack(spacing: 9) {
                    Button { model.capture.dismiss() } label: {
                        symbol("xmark")
                    }
                    .accessibilityLabel("Return to Previous App")
                    .help("Return to the previous app (Esc)")
                    Divider()
                    if let selected = model.board.selected {
                        let comparison = model.board.comparison(selected, in: model.unit)
                        let value = model.board.length(selected, in: model.unit)
                        let estimated = model.board.scaleToVerify(for: selected, in: model.unit)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(selected.tag + "   " + model.caption(value))
                                .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                            if let comparison {
                                let note = estimated == nil ? "" : "  ·  estimate"
                                Text("vs " + comparison.reference + "   " + model.display(comparison.difference, signed: true) + note)
                                    .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                            } else if estimated != nil {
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
                        .accessibilityLabel(model.board.journal.fixedID == selected.id ? "Unpin Reference" : "Pin Reference")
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
                    Button("Done") { model.capture.finish() }
                        .buttonStyle(.borderedProminent).controlSize(.regular)
                        .help("Review all measurements (Return)")
                }
                .buttonStyle(.plain)
                .imageScale(.large)
                .frame(height: 34)
                .padding(.horizontal, 17).padding(.vertical, 9)
                .modifier(FloatingControls())
            }
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named("ruler"))
            } action: { controlFrame = $0 }
            .padding(.vertical, model.barAtTop ? 42 : 24)
        }
        .coordinateSpace(name: "ruler")
        .ignoresSafeArea()
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).frame(width: 28, height: 30).contentShape(Rectangle())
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
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

/// Only the controls receive a material. The image and its loupe draw from
/// the immutable raster, including when a toolbar moves across a measurement.
private struct FloatingControls: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content.background(.regularMaterial, in: Capsule())
                .overlay(Capsule().stroke(.separator, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.2), radius: 12, y: 2)
        }
    }
}
