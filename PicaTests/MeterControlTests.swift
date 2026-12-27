import AppKit
import SwiftUI
import XCTest
@testable import Pica

@MainActor
final class MeterControlTests: XCTestCase {
    func testSettingsExplainTheOptionSymbolAndWhatEachButtonDoes() async {
        let mouse = ScreenShortcut.Command.live
        let freeze = ScreenShortcut.Command.freeze
        for (command, key, action) in [(mouse, "L", MeterAction.switchMouse), (freeze, "F", .freeze)] {
            XCTAssertEqual(command.keyLabel, "⌥" + key)
            XCTAssertEqual(command.settingsKey, "⌥ Option + " + key)
            for text in [AppText.english, .chinese] {
                XCTAssertEqual(command.settingsTitle(text), action.title(through: false, text: text))
                XCTAssertFalse(command.explanation(text).contains("⌃"))
            }
        }
        XCTAssertTrue(mouse.explanation(.chinese).contains("保留测量线"))
        XCTAssertTrue(mouse.explanation(.chinese).contains("继续测量"))
        XCTAssertTrue(freeze.explanation(.chinese).contains("弹窗"))
        XCTAssertTrue(freeze.explanation(.chinese).contains("恢复实时"))
        XCTAssertTrue(mouse.explanation(.english).contains("click"))
        XCTAssertTrue(freeze.explanation(.english).contains("menu"))
    }

    func testAlwaysVisibleControlsIncludeTheirKeysAndDescribeTheNextAction() async throws {
        for text in [AppText.chinese, .english] {
            let controls = MeterAction.allCases
            XCTAssertEqual(controls, [.save, .switchMouse, .freeze, .end])
            XCTAssertEqual(controls.map { $0.key(registered: true) }, ["⌘S", "⌥L", "⌥F", "Esc"])
            XCTAssertNotEqual(MeterAction.switchMouse.title(through: false, text: text),
                              MeterAction.switchMouse.title(through: true, text: text))
            XCTAssertEqual(MeterAction.switchMouse.key(registered: false), "⇧⌘L")
            for action in controls {
                let name = action.title(through: false, text: text)
                XCTAssertFalse(name.contains("Shift"))
                XCTAssertLessThan((name as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width,
                                  action == .switchMouse ? 146 : 106)
                XCTAssertNotEqual(action.title(through: false, text: .chinese), action.title(through: false, text: .english))
            }
        }
        let names = MeterAction.allCases.map { $0.title(through: false, text: .chinese) }
        XCTAssertEqual(names, ["存到图库", "操作其他 App", "定格屏幕", "清屏退出"])
        XCTAssertEqual(MeterAction.switchMouse.title(through: true, text: .chinese), "继续测量")
        XCTAssertEqual(MeterAction.switchMouse.title(through: true, popup: true, text: .chinese), "测量弹窗")
        XCTAssertEqual(MeterAction.switchMouse.title(through: false, popup: true, text: .chinese), "操作其他 App")
        XCTAssertEqual(MeterAction.switchMouse.title(through: true, popup: true, text: .english), "Measure Popup")
        XCTAssertEqual(MeterAction.freeze.title(through: false, held: true, text: .chinese), "恢复实时")
        XCTAssertEqual(MeterAction.freeze.key(registered: false), "⇧⌘M")
        let shortcuts = Dictionary(uniqueKeysWithValues: QuickGuide.keys)
        let save = try XCTUnwrap(shortcuts["⌘S"])
        XCTAssertTrue(AppText.chinese(save).contains("图库"))
        XCTAssertTrue(AppText.english(save).contains("Library"))
        XCTAssertNotNil(shortcuts["⇧⌘S"])
    }

    func testMenuRulerIsAScalableMonochromeTemplateWithAClearSilhouette() async throws {
        let image = MenuRuler.image
        XCTAssertTrue(image.isTemplate)
        XCTAssertEqual(image.size, CGSize(width: 20, height: 18))
        for density in [1, 2] {
            let raster = try Raster(width: 20 * density, height: 18 * density) { c in
                c.scaleBy(x: CGFloat(density), y: CGFloat(density))
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
                image.draw(in: CGRect(origin: .zero, size: image.size))
            }
            let solid = raster.withPixels { plane in
                (0..<(plane.width * plane.height)).filter { plane.bytes[$0 * 4 + 3] > 127 }.count
            }
            XCTAssertTrue((70...145).contains(solid / (density * density)))
            XCTAssertEqual(raster.hex(at: .zero), "Clear")
        }
    }
}
