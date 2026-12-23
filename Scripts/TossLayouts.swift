// Local, optional dimension audit for the existing Toss checkout, compiled with TOSS_RENDER.
// Does not construct the production application or write to its preferences.
import AppKit
import CoreText

@MainActor private final class InMemoryPreferences: StartupPreferenceStoring {
    var desiredEnabled = false
    var loginChoiceMade = false
    func clearOwnedPreferences() { fatalError("Unexpected write") }
}

@MainActor private final class NoLogin: StartupLoginManaging {
    var status: StartupLoginStatus { .notRegistered }
    func register() throws { fatalError("Unexpected write") }
    func unregister() async throws { fatalError("Unexpected write") }
}

@MainActor @main enum TossLayouts {
    static func main() throws {
        _ = NSApplication.shared
        let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let manager = FileManager.default
        try manager.createDirectory(at: base, withIntermediateDirectories: true)
        Translations.directory = URL(fileURLWithPath: "Assets/Localization", isDirectory: true)
        for url in try manager.contentsOfDirectory(at: URL(fileURLWithPath: "Assets/Fonts"), includingPropertiesForKeys: nil)
            where url.pathExtension == "ttf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        print("View,Language,Theme,DeviceCount,Phase,Width pt,Height pt,Controls checked,Warnings")
        var windows = ["Language,Theme,Paired,Width pt,Height pt,Visible screen height pt,Resizable,Scrollable,First pill top pt,First pill bottom pt,Last action top pt,Last action bottom pt,Close x pt,Miniaturize x pt,Zoom x pt,Close y pt,Button height pt"]
        for language in AppLanguage.allCases where language != .system {
            AppLanguage.forced = language
            for dark in [false, true] {
                let theme = dark ? "dark" : "light"
                let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)!
                let ready = TossConnectionStatus(state: .ready, reason: "ready", transport: "wifi")
                for count in 0...2 {
                    let paired = count > 0
                    RenderState.paired = paired
                    RenderState.permissions = paired
                    RenderState.pairing = false
                    RenderState.connection = paired ? ready : .notChecked
                    let startup = StartupController(preferences: InMemoryPreferences(), service: NoLogin())
                    let delegate = TossDelegate(startup: startup)
                    let window = delegate.renderSettingsWindow(enabled: paired)
                    window.appearance = appearance
                    let panel = TossStatusPanel()
                    panel.loadViewIfNeeded()
                    panel.view.appearance = appearance
                    func inspect(_ view: NSView, name: String, phase: String) throws {
                        view.layoutSubtreeIfNeeded()
                        let (tested, issues) = validate(view, menu: name == "menu")
                        let width = view.bounds.width
                        let height = view.bounds.height
                        print("\(name),\(language.rawValue),\(theme),\(count),\(phase),\(width),\(height),\(tested),\"\(issues.joined(separator: " | ").replacingOccurrences(of: "\"", with: "'"))\"")
                        if !issues.isEmpty || name == "menu" {
                            let file = "\(name)-\(language.rawValue)-\(theme)-\(count)-\(phase)"
                            for scale in [1, 2] {
                                let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width)*scale, pixelsHigh: Int(height)*scale,
                                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                                rep.size = view.bounds.size
                                view.cacheDisplay(in: view.bounds, to: rep)
                                try rep.representation(using: .png, properties: [:])!.write(to: base.appendingPathComponent("\(file)@\(scale)x.png"))
                            }
                        }
                    }
                    if count < 2, let content = window.contentView {
                        try inspect(content, name: "settings", phase: "idle")
                        func views(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(views) }
                        let all = views(content).filter { !$0.isHiddenOrHasHiddenAncestor }
                        let guide = all.compactMap { $0 as? SettingsPill }.first { $0.title == L("Setup guide", "设置引导") }!
                        let last = all.compactMap { $0 as? SettingsPill }.first { $0.title == UninstallCopy.link }!
                        let guideRect = guide.convert(guide.bounds, to: content), lastRect = last.convert(last.bounds, to: content)
                        let buttons = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].map { type -> CGRect in
                            guard let button = window.standardWindowButton(type) else { return .zero }
                            return button.convert(button.bounds, to: content)
                        }
                        let h = window.frame.height
                        let screenHeight = window.screen?.visibleFrame.height ?? NSScreen.main?.visibleFrame.height ?? 0
                        let fixed = [language.rawValue, theme, String(paired), String(Double(window.frame.width)), String(Double(h)),
                                     String(Double(screenHeight)), String(window.styleMask.contains(.resizable)),
                                     String(all.contains { $0 is NSScrollView })]
                        let positions = [h-guideRect.maxY, h-guideRect.minY, h-lastRect.maxY, h-lastRect.minY,
                                         buttons[0].midX, buttons[1].midX, buttons[2].midX, h-buttons[0].midY, buttons[0].height]
                        windows.append((fixed + positions.map { String(Double($0)) }).joined(separator: ","))
                    }
                    var value = delegate.renderPresentation(enabled: paired, phase: .idle)
                    if count == 2 {
                        value.deviceConnections = [("iPad", .init(state: .ready, reason: "ready", transport: "usb")), ("iPhone", ready)]
                        value.summary = L("Ready · Both connected", "就绪 · 都已连上")
                    }
                    for phase: TossTransferPhase in [.idle, .preparing, .uploading, .slow, .completed, .failed, .cancelled] {
                        guard paired || phase == .idle else { continue }
                        value.phase = phase
                        panel.update(value)
                        panel.view.frame.size = panel.preferredContentSize
                        try inspect(panel.view, name: "menu", phase: "\(phase)")
                    }
                    window.orderOut(nil)
                }
            }
        }
        try (windows.joined(separator: "\n") + "\n").write(to: base.appendingPathComponent("windows.csv"), atomically: true, encoding: .utf8)
    }

    static func validate(_ root: NSView, menu: Bool) -> (Int, [String]) {
        func descendants(_ view: NSView) -> [NSView] {
            view.isHiddenOrHasHiddenAncestor ? [] : [view] + view.subviews.flatMap(descendants)
        }
        let nodes = descendants(root)
        var issues: [String] = []
        let margin: CGFloat = menu ? 20 : 36
        var n = 0
        func check(_ condition: Bool, _ summary: String) {
            if !condition { issues.append(summary) }
        }
        let pills = nodes.compactMap { $0 as? SettingsPill }.filter { $0.kind != .quiet }
        if menu, let last = pills.last {
            let rect = last.convert(last.bounds, to: root)
            check(abs(rect.minY - 26) < 0.01, "Bottom \(rect.minY)")
            if pills.count == 2 {
                let gap = rect.minX - pills[0].convert(pills[0].bounds, to: root).maxX
                check(gap == 8, "Menu button gap \(gap)")
            }
        }
        for control in nodes {
            let rect = control.convert(control.bounds, to: root)
            let type = String(describing: Swift.type(of: control))
            var tag = type
            if let field = control as? NSTextField {
                guard !field.stringValue.isEmpty, let cell = field.cell else { continue }
                tag = field.stringValue.replacingOccurrences(of: "\n", with: " ")
                let size = cell.cellSize(forBounds: NSRect(x: 0, y: 0, width: rect.width, height: 10000))
                check(size.height <= rect.height + 1, "\(tag) needs \(size.height) > \(rect.height) high")
                if !cell.wraps {
                    check(cell.cellSize.width <= rect.width + 1, "\(tag) needs \(cell.cellSize.width) > \(rect.width) wide")
                }
            } else if let button = control as? SettingsPill {
                tag = button.title
                check(rect.width + 0.5 >= button.intrinsicContentSize.width, "\(tag) width \(rect.width) < \(button.intrinsicContentSize.width)")
                if button.kind != .quiet { check([27, 32].contains(rect.height), "\(tag) height \(rect.height)") }
            } else if control is SettingsKeycap {
                check(rect.size == CGSize(width: 28, height: 26), "Keycap \(rect.size)")
            } else if control is SettingsActivityBar {
                check(rect.width == 64, "Progress width \(rect.width)")
            } else if control is NSBox {
                check(rect.height == 1 && rect.minX == margin && root.bounds.maxX - rect.maxX == margin, "Divider \(rect)")
            } else { continue }
            n += 1
            // AppKit text fields extend past the layout column by their cell insets.
            // The alignment rectangle, not the editable frame, is constrained by the stack.
            let aligned = control.superview?.convert(control.alignmentRect(forFrame: control.frame), to: root) ?? rect
            check(aligned.minX >= margin - 0.5 && aligned.maxX <= root.bounds.maxX - margin + 0.5, "\(tag) x-range \(aligned.minX)–\(aligned.maxX)")
            check(rect.minY >= -0.5 && rect.maxY <= root.bounds.maxY + 0.5, "\(tag) y-range \(rect.minY)–\(rect.maxY)")
        }
        return (n, issues)
    }
}
