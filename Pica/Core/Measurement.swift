import Foundation

/// Every endpoint is in the *original* image's coordinate system, y increasing downward.
/// The boundaries of a single pixel are 0 and 1. No inclusive-pixel correction is needed.
struct Segment: Equatable, Sendable, Codable {
    var start: CGPoint
    var end: CGPoint

    var dx: CGFloat { end.x - start.x }
    var dy: CGFloat { end.y - start.y }
    var length: CGFloat { hypot(dx, dy) }
    var angle: CGFloat { atan2(dy, dx) * 180 / .pi }
    var midpoint: CGPoint { CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2) }

    enum End: String, CaseIterable, Sendable, Codable {
        case start = "Start"
        case end = "End"
        var other: Self { self == .start ? .end : .start }
    }

    subscript(_ side: End) -> CGPoint {
        get { side == .start ? start : end }
        set {
            if side == .start { start = newValue } else { end = newValue }
        }
    }

    func distance(to point: CGPoint) -> CGFloat {
        guard length > 0 else { return start.distance(to: point) }
        let position = ((point.x - start.x) * dx + (point.y - start.y) * dy) / (dx * dx + dy * dy)
        let t = min(max(position, 0), 1)
        return CGPoint(x: start.x + t * dx, y: start.y + t * dy).distance(to: point)
    }
}

extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }

    func clamped(to size: CGSize) -> Self {
        CGPoint(x: min(max(x, 0), size.width), y: min(max(y, 0), size.height))
    }

    func roundedToPixel() -> Self { CGPoint(x: x.rounded(), y: y.rounded()) }
}

enum RulerUnit: String, CaseIterable, Identifiable, Sendable, Codable {
    case point = "pt"
    case pixel = "px"
    case css = "CSS px"
    case rem = "rem"
    case pica = "pc"
    case millimeter = "mm"
    case centimeter = "cm"
    case inch = "in"

    var id: Self { self }
    var label: String {
        switch self {
        case .point: "macOS points"
        case .pixel: "Image pixels"
        case .css: "CSS pixels"
        case .rem: "Root ems"
        case .pica: "CSS picas"
        case .millimeter: "Millimeters"
        case .centimeter: "Centimeters"
        case .inch: "Inches"
        }
    }
    var isWeb: Bool { self == .css || self == .rem || self == .pica }
    var isPhysical: Bool { self == .millimeter || self == .centimeter || self == .inch }
    var perInch: CGFloat? {
        switch self {
        case .millimeter: 25.4
        case .centimeter: 2.54
        case .inch: 1
        default: nil
        }
    }
}

/// Captured screen scale, browser scale and physical calibration are independent.
/// Zooming the canvas never changes any of them.
struct Calibration: Equatable, Sendable, Codable {
    static let pointScaleRange: ClosedRange<CGFloat> = 0.01...100

    /// A measured web scale is independent of the Mac point scale. A page
    /// zoom percentage, in contrast, is relative to that point scale.
    enum WebScale: Equatable, Sendable, Codable {
        case pageZoom(CGFloat)
        case imagePixelsPerCSSPixel(CGFloat)
    }

    var pixelsPerPoint: CGFloat
    var webScale: WebScale
    var rootFont: CGFloat
    var pixelsPerInch: CGFloat?

    init(pixelsPerPoint: CGFloat, browserZoom: CGFloat = 1, rootFont: CGFloat = 16, pixelsPerInch: CGFloat? = nil) {
        self.pixelsPerPoint = pixelsPerPoint
        webScale = .pageZoom(browserZoom)
        self.rootFont = rootFont
        self.pixelsPerInch = pixelsPerInch
    }

    var browserZoom: CGFloat {
        switch webScale {
        case .pageZoom(let factor): factor
        case .imagePixelsPerCSSPixel(let ratio): ratio / pixelsPerPoint
        }
    }

    var pixelsPerCSSPixel: CGFloat {
        switch webScale {
        case .pageZoom(let factor): pixelsPerPoint * factor
        case .imagePixelsPerCSSPixel(let ratio): ratio
        }
    }

    var webScaleLabel: String {
        switch webScale {
        case .pageZoom(let factor): Readout.number(factor * 100, digits: 2) + "%"
        case .imagePixelsPerCSSPixel(let ratio): Readout.number(ratio, digits: 4) + " px/CSS px"
        }
    }

    var isValid: Bool {
        Self.pointScaleRange.contains(pixelsPerPoint) && (0.01...100).contains(browserZoom)
            && (0.01...10_000).contains(rootFont)
            && (pixelsPerInch.map { (0.001...1_000_000).contains($0) } ?? true)
    }

    func pixelsPerUnit(_ unit: RulerUnit) -> CGFloat? {
        let value: CGFloat?
        switch unit {
        case .pixel: value = 1
        case .point: value = pixelsPerPoint
        case .css: value = pixelsPerCSSPixel
        case .rem: value = pixelsPerCSSPixel * rootFont
        case .pica: value = pixelsPerCSSPixel * 16
        case .millimeter, .centimeter, .inch:
            guard let ppi = pixelsPerInch, let perInch = unit.perInch else { return nil }
            value = ppi / perInch
        }
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    func convert(_ pixels: CGFloat, to unit: RulerUnit) -> CGFloat? {
        guard let factor = pixelsPerUnit(unit) else { return nil }
        return pixels / factor
    }

    /// Subtract before dividing. At 125% on a 2× display, even 33/2.5 − 32/2.5
    /// can look rounded when the exact difference is one pixel, or 0.4 CSS px.
    func difference(_ pixels: CGFloat, from reference: CGFloat, scale other: Calibration,
                    in unit: RulerUnit) -> CGFloat? {
        guard let divisor = pixelsPerUnit(unit), let otherDivisor = other.pixelsPerUnit(unit) else { return nil }
        if divisor == otherDivisor { return Readout.delta(pixels, reference) / divisor }

        // Put both lengths over a common denominator. Keep the rounding error
        // of the second product when the two scaled lengths are almost equal.
        let right = reference * divisor
        guard Readout.delta(pixels * otherDivisor, right) != 0 else { return 0 }
        let error = right.addingProduct(-reference, divisor)
        return ((-right).addingProduct(pixels, otherDivisor) + error) / (divisor * otherDivisor)
    }

    /// Calibrate from a known distance in the same image.
    mutating func calibrate(pixels: CGFloat, length: CGFloat, unit: RulerUnit) -> Bool {
        let ratio = pixels / length
        guard length > 0, ratio.isFinite, ratio > 0 else { return false }
        if let perInch = unit.perInch {
            let ppi = ratio * perInch
            guard (0.001...1_000_000).contains(ppi) else { return false }
            pixelsPerInch = ppi
        } else if unit == .css {
            guard (0.01...100).contains(ratio / pixelsPerPoint) else { return false }
            webScale = .imagePixelsPerCSSPixel(ratio)
        } else if unit == .point {
            guard Self.pointScaleRange.contains(ratio) else { return false }
            if case .imagePixelsPerCSSPixel(let web) = webScale,
               !(0.01...100).contains(web / ratio) { return false }
            pixelsPerPoint = ratio
        } else {
            return false
        }
        return true
    }
}

/// Movement is in the source image, regardless of canvas zoom or display unit.
/// These steps can be represented exactly as binary fractions.
enum ArrowStep: Double, CaseIterable, Identifiable {
    case quarter = 0.25, half = 0.5, pixel = 1, ten = 10

    var id: Double { rawValue }
    var pixels: CGFloat { CGFloat(rawValue) }
    var label: String {
        switch self {
        case .quarter: "¼ px"
        case .half: "½ px"
        case .pixel: "1 px"
        case .ten: "10 px"
        }
    }
}

enum Readout {
    /// A round-trip through a real-number scale can carry a few bits of floating-point noise.
    /// Suppress only machine rounding error, never a fraction of a screen pixel or a display digit.
    static func delta(_ measured: CGFloat, _ reference: CGFloat) -> CGFloat {
        let difference = measured - reference
        return abs(difference) <= 4 * max(measured.ulp, reference.ulp) ? 0 : difference
    }

    /// Round only for display. Keep sub-threshold differences visible, including their sign.
    static func number(_ raw: CGFloat?, digits: Int = 3, signed: Bool = false, padded: Bool = false) -> String {
        guard let raw, raw.isFinite else { return "—" }
        let magnitude = abs(raw)
        let minimum = pow(10.0, -Double(digits))
        let sign = raw < 0 ? "−" : (signed && raw > 0 ? "+" : "")
        if magnitude > 0 && magnitude <= minimum / 2 {
            return sign + String(format: "%.3g", Double(magnitude))
        }
        var string = String(format: "%.*f", digits, Double(magnitude))
        if !padded && string.contains(".") {
            while string.hasSuffix("0") { string.removeLast() }
            if string.hasSuffix(".") { string.removeLast() }
        }
        return sign + string
    }

    static func length(_ value: CGFloat?, unit: RulerUnit, digits: Int = 3, signed: Bool = false,
                       padded: Bool = false) -> String {
        guard let value else { return "—" }
        return number(value, digits: digits, signed: signed, padded: padded) + " " + unit.rawValue
    }

    static func isRounded(_ raw: CGFloat?, digits: Int) -> Bool {
        guard let raw, raw.isFinite else { return false }
        let value = number(abs(raw), digits: digits)
        guard let displayed = Double(value) else { return false }
        return delta(CGFloat(displayed), abs(raw)) != 0
    }

    static func tag(_ index: Int) -> String {
        var value = index
        var tag = ""
        while value > 0 {
            let letter = (value - 1) % 26
            tag = String(UnicodeScalar(65 + letter)!) + tag
            value = (value - 1) / 26
        }
        return tag
    }
}
