import SwiftUI

/// The same set of choices is available at the readout, in the menu bar and
/// while measuring full screen. Raw endpoints are never edited by this view.
struct PrecisionMenu: View {
    @Bindable var model: RulerModel

    var body: some View {
        Section("Decimal Places") {
            Picker("Decimal Places", selection: $model.precision) {
                ForEach(0...6, id: \.self) { n in
                    let example = Readout.number(16.528475, digits: n, padded: true)
                    Text("\(n)    ·    \(example)").monospacedDigit().tag(n)
                }
            }
            .pickerStyle(.inline)
            Toggle("Show Trailing Zeros", isOn: $model.trailingZeros)
                .disabled(model.precision == 0)
        }
        Divider()
        Picker("Arrow Key Step", selection: $model.arrowStep) {
            ForEach(ArrowStep.allCases) { step in Text(step.label).tag(step) }
        }
    }
}
