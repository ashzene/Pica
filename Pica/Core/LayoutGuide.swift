import Foundation

/// The designer's reference dimensions. None of these values influence edge detection.
/// The panel's visible bounds exclude the shadow and the arrow pointing to the menu bar.
enum LayoutGuide: CGFloat, CaseIterable, Identifiable {
    case horizontalInset = 20
    case verticalInset = 26
    case settingsInset = 36
    case titleMidpoint = 67.75

    var id: Self { self }
    var label: String {
        switch self {
        case .horizontalInset: "Left and right · divider"
        case .verticalInset: "Top and bottom · visible content"
        case .settingsInset: "Settings inset"
        case .titleMidpoint: "Title midpoint"
        }
    }
    var title: String { Readout.length(rawValue, unit: .point) }
}
