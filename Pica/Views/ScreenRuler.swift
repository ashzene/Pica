import SwiftUI

struct ScreenRuler: View {
    @Bindable var model: RulerModel

    var body: some View {
        ZStack(alignment: model.barAtTop ? .top : .bottom) {
            CanvasHost(model: model, fullScreen: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                if let toast = model.toast {
                    Text(toast).font(.callout).padding(.horizontal, 14).padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                }
                HStack(spacing: 12) {
                    Button { model.capture.dismiss() } label: {
                        symbol("xmark")
                    }
                    .accessibilityLabel("Return to Previous App")
                    .help("Return to the previous app (Esc)")
                    Divider()
                    if let selected = model.board.selected {
                        let comparison = model.board.comparison(selected, in: model.unit)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(selected.tag + "   " + model.display(model.board.length(selected, in: model.unit)))
                                .font(.system(size: 14, weight: .semibold)).monospacedDigit()
                            if let comparison {
                                Text("vs " + comparison.reference + "   " + model.display(comparison.difference, signed: true))
                                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                            } else if model.board.journal.fixedID == selected.id {
                                Text("Reference").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(minWidth: 80, idealWidth: 143, maxWidth: 196, alignment: .leading)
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
                        ForEach(RulerUnit.allCases.filter { !$0.isPhysical || model.board.current.calibration.pixelsPerInch != nil }) { unit in
                            Button(unit.label + " (" + unit.rawValue + ")") { model.selectUnit(unit) }
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                    Button { model.snap.toggle() } label: {
                        symbol("scope").foregroundStyle(model.snap ? Color.accentColor : .secondary)
                    }
                    .accessibilityLabel("Snap to edges and midpoints").accessibilityValue(model.snap ? "On" : "Off")
                    .help("Snap to edges and midpoints (S). Hold Option to measure freely.")
                    Button { model.loupe.toggle() } label: {
                        symbol("plus.magnifyingglass").foregroundStyle(model.loupe ? Color.accentColor : .secondary)
                    }.accessibilityLabel("Loupe").accessibilityValue(model.loupe ? "On" : "Off").help("Show loupe (L)")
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
            .padding(.vertical, model.barAtTop ? 42 : 24)
        }
        .ignoresSafeArea()
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name).frame(width: 24, height: 26).contentShape(Rectangle())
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
