// Offline QA. Compile with the same Pica/Core sources as CheckWebUnits.swift.
// The reference scans every pixel in the label. G only sees a local gap.
import AppKit

@main @MainActor
enum CheckTypeMargins {
    static func main() {
        do { try check() }
        catch {
            print("Type margin check failed", error)
            exit(EXIT_FAILURE)
        }
    }

    private static func check() throws {
        _ = NSApplication.shared
        try run("Initial", weight: .medium, sizes: [12, 14, 18, 23, 32], words: [
            "Iris", "Toss", "Pica", "文字", "分享", "固定", "从", "强迫症", "Pin", "Open", "8", "Settings", "工具", "一个"
        ])
        try run("Additional", weight: .regular, sizes: [11, 13, 15, 17, 21, 26, 30], words: [
            "苹果", "AirDrop", "一行文字", "尺寸", "小窗", "88", "保存", "App Store", "Waves", "Measure",
            "时间", "比对", "取消", "疑问", "布局", "退出", "打开", "拖放", "英文", "上下", "同步", "中点",
            "账户", "摄影", "关于", "时钟", "窗口", "移动", "设置", "间距", "笑", "Ti", "Tone", "X", "Xcode",
            "Project", "Meter", "Apple", "Zoom", "Chat", "New"
        ])
    }

    static func picture(_ text: String, weight: NSFont.Weight, size: CGFloat, density: Int, dark: Bool) throws -> Raster {
        let width = 160 * density, height = 92 * density
        return try Raster(width: width, height: height) { context in
            context.setFillColor(gray: dark ? 0.02 : 0.98, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.translateBy(x: 0, y: CGFloat(height))
            context.scaleBy(x: CGFloat(density), y: -CGFloat(density))
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            (text as NSString).draw(at: CGPoint(x: 20, y: 24), withAttributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: NSColor(white: dark ? 0.98 : 0.02, alpha: 1)
            ])
        }
    }

    enum Failure: Error { case missingInk, missingGap, inconsistentLine, outsideTolerance }

    static func run(_ group: String, weight: NSFont.Weight, sizes: [CGFloat], words: [String]) throws {
        var errors = [Int]()
        var changed = 0
        for scale in [1, 2] {
            for size in sizes {
                for dark in [false, true] {
                    for text in words {
                        let raster = try picture(text, weight: weight, size: size, density: scale, dark: dark)
                        // The rendered foreground and background are 0.96 apart.
                        // Count pixels exceeding half that difference (122.4/255).
                        let rows = raster.withPixels { p in
                            (0..<p.height).compactMap { y -> (x: Int, y: Int)? in
                                let row = y * p.bytesPerRow
                                let color = Int(p.bytes[0])
                                guard let x = (0..<p.width).first(where: {
                                    abs(Int(p.bytes[row + 4 * $0]) - color) > 122
                                }) else { return nil }
                                return (x, y)
                            }
                        }
                        guard let expected = rows.map(\.x).min(), let top = rows.first?.y, let bottom = rows.last?.y
                        else { throw Failure.missingInk }
                        let midpoint = CGPoint(x: 10 * scale, y: (top + bottom) / 2)
                        guard let gap = GapFinder.resolve(midpoint, raster: raster, zoom: 1 / CGFloat(scale)),
                              gap.horizontal, gap.line.start.x == 0 else { throw Failure.missingGap }
                        let delta = Int(gap.line.length) - expected
                        errors.append(delta)
                        if abs(delta) > 1 {
                            print("Inspect", text, size, scale, dark ? "dark" : "light", "expected", expected,
                                  "measured", gap.line.length, "row", gap.line.start.y)
                        }
                        let line = GapFinder.resolve(gap.line.midpoint, raster: raster, zoom: 1 / CGFloat(scale))?.line
                        if line != gap.line {
                            changed += 1
                            print("Changed", text, size, scale, dark ? "dark" : "light", "target", expected,
                                  "before", gap.line.end, "after", line?.end ?? .zero)
                        }
                    }
                }
            }
        }
        print(group, errors.count, "margins,", errors.filter { $0 == 0 }.count, "exact,",
              errors.filter { abs($0) <= 1 }.count, "within one source pixel,", changed, "changed when repeated")
        guard changed == 0 else { throw Failure.inconsistentLine }
        guard errors.allSatisfy({ abs($0) <= 1 }) else { throw Failure.outsideTolerance }
    }
}
