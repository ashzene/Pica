import AppKit
import XCTest
@testable import Pica

@MainActor final class PopupMeterTests: XCTestCase {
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
