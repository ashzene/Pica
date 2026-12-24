import AppKit
import XCTest
@testable import Pica

@MainActor final class PopupMeterTests: XCTestCase {
    func testExpandingFromAnInactivePanelRestoresTheWorkspaceBeforeReturning() async throws {
        let model = RulerModel()
        XCTAssertTrue(model.accept(model.practice.current))
        model.meter.screen = .stopped
        let window = NSWindow(contentRect: CGRect(x: 40, y: 140, width: 376, height: 170),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        model.mainWindow = window
        window.orderBack(nil)
        defer { model.backgroundMeter.dismiss(); window.close() }
        model.backgroundMeter.sync(active: false)
        XCTAssertEqual(window.alphaValue, 0)
        XCTAssertNotNil(model.backgroundMeter.panel)
        model.showMeter(false)
        XCTAssertNil(model.backgroundMeter.panel)
        XCTAssertEqual(window.alphaValue, 1)
        XCTAssertFalse(window.ignoresMouseEvents)
        XCTAssertFalse(model.meter.compact)
        XCTAssertEqual(model.meter.screen, .workspace)
    }

    func testStatusItemDetectionUsesTheCorrectDisplayAndIgnoresRegularWindows() throws {
        let main = try LiveScreen(id: 10, frame: CGRect(x: 0, y: 0, width: 1728, height: 1117), scale: 2)
        let left = try LiveScreen(id: 11, frame: CGRect(x: -1440, y: 400, width: 1440, height: 900), scale: 1)
        func row(_ level: NSWindow.Level, _ x: CGFloat, _ y: CGFloat,
                 w: CGFloat = 320, h: CGFloat = 178, pid: Int = 20, opacity: Double = 1) -> [String: Any] {
            [kCGWindowOwnerPID as String: NSNumber(value: pid), kCGWindowLayer as String: level.rawValue,
             kCGWindowAlpha as String: NSNumber(value: opacity),
             kCGWindowBounds as String: CGRect(x: x, y: y, width: w, height: h).dictionaryRepresentation]
        }
        func popup(_ windows: [[String: Any]]) -> StatusPopover? {
            StatusPopover.locate(in: [main, left], top: main.frame.maxY, windows: windows, excluding: 10)
        }
        let ignored = [
            row(.statusBar, 0, 0, w: 1728, h: 33), row(.statusBar, 980, 0, w: 22, h: 33),
            row(.statusBar, 1280, 33, pid: 10), row(.normal, 970, 33), row(.floating, 1200, 33),
            row(.popUpMenu, 145, 602), row(.popUpMenu, 980, 33, opacity: 0),
            row(.mainMenu, 0, 0, w: 1728, h: 1117)
        ]
        XCTAssertNil(popup(ignored))
        let status = try XCTUnwrap(popup(ignored + [row(.statusBar, 980, 33)]))
        XCTAssertEqual(status.screen, main)
        XCTAssertEqual(status.pixels, CGRect(x: 1960, y: 66, width: 640, height: 356))
        let menu = try XCTUnwrap(popup(ignored + [row(.popUpMenu, -455, -159)]))
        XCTAssertEqual(menu.screen, left)
        XCTAssertEqual(menu.pixels, CGRect(x: 985, y: 24, width: 320, height: 178))
        XCTAssertEqual(popup([row(.mainMenu, 100, 33), row(.statusBar, -588, -160)])?.screen, main)
        XCTAssertEqual(popup([row(.statusBar, 1510, 33)])?.pixels.width, 436)
    }

    func testUsingTheMeterWhileAnotherAppIsFrontDoesNotTakeItsKeyWindow() async throws {
        let model = RulerModel()
        model.meter.screen = .stopped
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        let rect = CGRect(x: 112, y: 265, width: 376, height: 209)
        let original = NSWindow(contentRect: rect, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        original.isReleasedWhenClosed = false
        original.setFrame(rect, display: false)
        original.orderBack(nil)
        model.mainWindow = original
        let presenter = model.backgroundMeter
        defer {
            presenter.dismiss()
            model.liveControl.finish()
            original.close()
        }
        presenter.sync(active: true)
        XCTAssertNil(presenter.panel)
        live.allowClicksThrough(true)
        presenter.sync(active: true)
        let panel = try XCTUnwrap(presenter.panel)
        defer { panel.orderOut(nil) }
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertTrue(panel.isVisible)
        XCTAssertEqual(panel.frame, rect)
        XCTAssertFalse(panel.canBecomeMain)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
        XCTAssertTrue(panel.becomesKeyOnlyIfNeeded)
        XCTAssertTrue(original.ignoresMouseEvents)
        XCTAssertEqual(original.alphaValue, 0)
        XCTAssertTrue(model.mainWindow === original)
        presenter.sync(active: false)
        XCTAssertTrue(presenter.panel === panel)
        let next = CGPoint(x: 172, y: 180)
        panel.setFrameOrigin(next)
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(original.frame.origin, next)
        live.allowClicksThrough(false)
        presenter.sync(active: false)
        XCTAssertTrue(presenter.panel === panel)
        presenter.sync(active: true)
        XCTAssertNil(presenter.panel)
        XCTAssertFalse(panel.isVisible)
        XCTAssertEqual(original.alphaValue, 1)
        XCTAssertFalse(original.ignoresMouseEvents)
        XCTAssertEqual(original.frame.origin, next)
        XCTAssertTrue(model.live === live)
        model.liveControl.finish()
        presenter.sync(active: false)
        XCTAssertNotNil(presenter.panel, "Start Measuring must also respect an already open status popover.")
        model.meter.compact = false
        presenter.sync(active: false)
        XCTAssertNil(presenter.panel)
        XCTAssertFalse(original.ignoresMouseEvents)
    }
}
