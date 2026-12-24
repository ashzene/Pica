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
        if CommandLine.arguments.contains("--interface") {
            try interface()
            return
        }
        if CommandLine.arguments.contains("--stress") {
            try stress()
            return
        }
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

    enum Failure: Error { case missingFont, missingInk, missingGap, inconsistentLine, outsideTolerance }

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

    /// Exercise familiar Mac labels at actual UI sizes. Every case must
    /// resolve on the first attempt and stay within one source pixel.
    private static func interface() throws {
        let labels = [
            "Toss", "Pin", "Pica", "Open", "Open File", "Network", "Desktop", "Copy", "Open App", "Zoom",
            "Preferences", "Save", "Quit", "Check", "Measure", "Time", "File", "Browse", "Connect", "AirDrop",
            "A", "B", "C", "D", "5 pt", "8.5 pt", "12 px", "26.5", "28", "200%",
            "允许录屏", "点击终点", "设置", "检查连接", "上一张截图", "导出日志", "就绪", "上次活动", "测试数据", "显示器",
            "已连接", "屏幕", "手动调整", "诊断信息", "测量", "操作其他 App", "缩小", "总长度", "确认", "关闭窗口",
            "⌘", "⇧", "⌥", "⇧⌘Z", "↗", "✓", "…", "→", "⌃", "∅"
        ]
        let weights: [NSFont.Weight] = [.regular, .medium, .semibold, .bold]
        try scanLabels("Interface", labels: labels, faces: weights.map { ("system", $0) },
                       sizes: [10, 11, 12, 13, 14, 15, 16, 17, 20, 24, 28, 32], requireAll: true)
    }

    /// Deliberately overrepresent detached accents, fractional sizes and thin
    /// strokes. No retries. Report unsupported rows separately from distances.
    private static func stress() throws {
        let labels = [
            "icon", "iCloud", "identity", "input", "info", "iPad", "iOS", "it", "î", "í",
            "İ", "ill", "ì", "ï", "jazz", "j", "ni", "动", "量", "off",
            "ok", "测试", "次", "M", "L", "T", "⋮", ";", ":", "This",
            "Fi", "îlot", "11", "あ", "각", "新", "流", "α", "·", "1px",
            "≡", "?", "!", "!→", "1", "&", "÷", "£", "ìndex", "中"
        ]
        let faces: [(String, NSFont.Weight)] = [
            ("Helvetica Neue", .regular), ("Avenir Next", .regular),
            ("system", .medium), ("system", .thin), ("system", .bold)
        ]
        try scanLabels("Stress", labels: labels, faces: faces,
                       sizes: [11.5, 13.5, 14.5, 16, 18.5, 20.5, 23.5, 28, 29.5, 31.5], requireAll: false)
    }

    private static func scanLabels(_ group: String, labels: [String], faces: [(String, NSFont.Weight)],
                                   sizes: [CGFloat], requireAll: Bool) throws {
        let themes: [(NSColor, NSColor)] = [
            (.init(white: 0.96, alpha: 1), .init(white: 0.26, alpha: 1)),
            (.init(white: 0.10, alpha: 1), .init(srgbRed: 0.61, green: 0.87, blue: 0.82, alpha: 1)),
            (.init(srgbRed: 0.97, green: 0.97, blue: 0.94, alpha: 1), .init(srgbRed: 0.13, green: 0.26, blue: 0.81, alpha: 1))
        ]
        var exact = 0, withinOne = 0, measured = 0, changed = 0, noInk = 0, noGap = 0
        for (face, weight) in faces {
            for scale in [1, 2] {
                for size in sizes {
                    let font = face == "system" ? NSFont.systemFont(ofSize: size, weight: weight) : NSFont(name: face, size: size)
                    guard let font else { throw Failure.missingFont }
                    for theme in themes {
                        for text in labels {
                            let raster = try labelPicture(text, font: font, theme: theme, scale: scale)
                            let rows = raster.withPixels { plane in
                                let full = plane.contrast(0, (plane.width - 1) * 4)
                                return (8 * scale..<(plane.height - 1)).compactMap { y -> (x: Int, y: Int)? in
                                    let offset = y * plane.bytesPerRow
                                    guard let x = (0..<plane.width).first(where: {
                                        plane.contrast(0, offset + 4 * $0) * 2 >= full
                                    }) else { return nil }
                                    return (x, y)
                                }
                            }
                            guard let expected = rows.map(\.x).min(), let top = rows.first?.y, let bottom = rows.last?.y
                            else { noInk += 1; continue }
                            let cursor = CGPoint(x: 10 * scale, y: (top + bottom) / 2)
                            let zoom = 1 / CGFloat(scale)
                            guard let gap = GapFinder.resolve(cursor, raster: raster, zoom: zoom),
                                  gap.horizontal, gap.line.start.x == 0
                            else { noGap += 1; continue }
                            let error = abs(Int(gap.line.length) - expected)
                            measured += 1
                            if error == 0 { exact += 1 }
                            if error <= 1 { withinOne += 1 }
                            if requireAll && error > 1 {
                                print("Inspect", font.fontName, size, scale, text, "expected", expected,
                                      "measured", gap.line.length)
                            }
                            if GapFinder.resolve(gap.line.midpoint, raster: raster, zoom: zoom) != gap {
                                print("Changed", font.fontName, size, scale, text)
                                changed += 1
                            }
                        }
                    }
                }
            }
        }
        print(group, measured + noInk + noGap, "cases,", noInk, "without half-contrast pixels,",
              noGap, "without a horizontal gap,", measured, "measured,", exact, "exact,", withinOne,
              "within one source pixel,", changed, "changed when repeated")
        guard changed == 0 else { throw Failure.inconsistentLine }
        if requireAll {
            guard noInk == 0 else { throw Failure.missingInk }
            guard noGap == 0, measured > 0 else { throw Failure.missingGap }
            guard withinOne == measured else { throw Failure.outsideTolerance }
        }
    }

    private static func labelPicture(_ text: String, font: NSFont, theme: (NSColor, NSColor), scale: Int) throws -> Raster {
        try Raster(width: 145 * scale, height: 85 * scale) { context in
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            context.translateBy(x: 0, y: CGFloat(85 * scale))
            context.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
            theme.0.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 145, height: 85))
            // A separate color swatch gives the reference scan the actual
            // rendered foreground. It is outside the scan area and gap.
            theme.1.setFill()
            context.fill(CGRect(x: 133, y: 0, width: 12, height: 4))
            (text as NSString).draw(at: CGPoint(x: 24.5, y: 17), withAttributes: [.font: font, .foregroundColor: theme.1])
        }
    }
}
