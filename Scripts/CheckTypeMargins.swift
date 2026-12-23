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
        // More fonts, sizes and shapes. The mixed set includes symbols whose
        // typographic center can fall on a completely blank row.
        guard CommandLine.arguments.contains("--extended") else { return }
        for (name, weight) in [("regular", NSFont.Weight.regular), ("semibold", .semibold), ("light", .light)] {
            try run("Labels " + name, weight: weight,
                    sizes: [10, 11, 12, 13, 14, 15, 16, 17, 18, 20, 22, 26, 30, 32], words: [
                "测量", "比较", "显示", "仅此窗口", "文件", "实时测量", "编辑", "透明", "字体", "重做",
                "新建", "照相", "测色计", "语言", "亮色", "全选", "撤销", "还原", "下载", "保持",
                "这是", "答复", "备忘录", "重叠", "默认", "样本", "网站", "整个桌面", "表格", "视觉",
                "间距", "退出", "保存", "文稿", "尺寸", "偏好", "继续", "Apple", "Save", "Add",
                "Reset", "Retina", "Text", "Hello", "Update", "Key", "Opt", "cm", "in", "px",
                "|", "L", "Link", "List", "Min", "O", "I", "J", "x", "0",
                "1", "9", "6", "3", "f", "e", "t", "¼", "√", "M",
                "•", "All", "Off", "On"
            ])
        }
        for (name, weight) in [("regular", NSFont.Weight.regular), ("medium", .medium), ("bold", .bold)] {
            try run("Mixed " + name, weight: weight,
                    sizes: [10, 12, 13, 15, 17, 19, 21, 25, 27, 31], words: [
                "好用", "阅读模式", "空间", "测试", "重命名", "锁定", "收藏夹", "账户安全", "自动吸附", "左边",
                "关闭", "浏览器", "工具栏", "右上角", "版权", "辅助功能", "打开方式", "对齐", "共享", "关于本机",
                "撤回", "访达", "网络", "标准", "预览", "隐私", "文件夹", "开发者", "帮助", "我是",
                "交通", "上下文", "欢迎", "鼠标", "已保存", "描边", "图像", "剪贴板", "快速查看", "字号",
                "设置…", "学生", "深色", "歌曲", "媒体", "学习", "Albums", "Settings", "OK", "Timeline",
                "Develop", "Compass", "Pica", "Toss", "Display", "Apple TV", "Ethernet", "Window", "Style", "About",
                "Goodbye", "Zoom Out", "Books", "h", "g", "i", "j", "k", "v", "Y",
                "W", "X", "Z", "B", "E", "D", "P", "S", "U", "Q",
                "K", "?", ":", "(", "*", "9", "ー", "まるい", "パス", "테스트",
                "文", "项目", "測定する"
            ])
        }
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
        var repositioned = 0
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
                        let zoom = 1 / CGFloat(scale)
                        var found = GapFinder.resolve(midpoint, raster: raster, zoom: zoom)
                        if found == nil {
                            // In the space between the dots of a colon there can
                            // be no stroke within the normal 2.5 pt reach. Check
                            // the nominal reach before trying the nearest ink.
                            let distance = rows.map { abs(CGFloat($0.y) + 0.5 - midpoint.y) }.min()!
                            guard distance > 2.5 * CGFloat(scale) + 0.5 else { throw Failure.missingGap }
                            let nearest = rows.first(where: { abs(CGFloat($0.y) + 0.5 - midpoint.y) == distance })!
                            let aim = CGPoint(x: midpoint.x, y: CGFloat(nearest.y))
                            found = GapFinder.resolve(aim, raster: raster, zoom: zoom)
                            repositioned += 1
                        }
                        guard let gap = found, gap.horizontal, gap.line.start.x == 0 else { throw Failure.missingGap }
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
              errors.filter { abs($0) <= 1 }.count, "within one source pixel,", changed, "changed when repeated,",
              repositioned, "needed a nearer row of ink")
        guard changed == 0 else { throw Failure.inconsistentLine }
        guard errors.allSatisfy({ abs($0) <= 1 }) else { throw Failure.outsideTolerance }
    }
}
