import AppKit
@preconcurrency import ScreenCaptureKit
import XCTest
@testable import Pica

@MainActor
final class LiveWindowTests: XCTestCase {
    func testSelectedWindowPreservesQuartzPositionAndOnlyUsesAMatchingGrid() async throws {
        let main = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let native = CGRect(x: -1600, y: 65, width: 1600, height: 980)
        let displays = [try LiveScreen(id: 1, frame: main, scale: 2),
                        try LiveScreen(id: 2, frame: native, scale: 1)]
        let rect = CGRect(x: -1202, y: -110, width: 648, height: 320)
        let left = try WindowPlacement.grid(for: rect, scale: 1, displays: displays, primaryTop: main.maxY)
        XCTAssertEqual(left.id, 2)
        XCTAssertTrue(left.isWindow)
        XCTAssertEqual(left.frame, CGRect(x: -1202, y: 690, width: 648, height: 320))
        XCTAssertEqual(left.source(CGPoint(x: -1199, y: 994)), CGPoint(x: 3, y: 16))
        let retina = try WindowPlacement.grid(for: CGRect(x: 75.5, y: 250.5, width: 401, height: 212),
                                              scale: 2, displays: displays, primaryTop: main.maxY)
        XCTAssertEqual(retina.pixels, CGSize(width: 802, height: 424))
        XCTAssertEqual(retina.frame.minX, 75.5)
        XCTAssertEqual(retina.frame.minY, 437.5)
        XCTAssertEqual(retina.source(CGPoint(x: 77, y: 620)), CGPoint(x: 3, y: 59))
        let shifted = try WindowPlacement.grid(for: CGRect(x: 1340, y: 850, width: 410, height: 330),
                                               scale: 2, displays: displays, primaryTop: main.maxY)
        XCTAssertTrue(main.contains(shifted.frame))
        XCTAssertEqual(shifted.pixels, CGSize(width: 820, height: 660))
        XCTAssertThrowsError(try WindowPlacement.grid(for: rect, scale: 1.5, displays: displays, primaryTop: 900))
        XCTAssertThrowsError(try WindowPlacement.grid(for: CGRect(x: 0, y: 0, width: 1600, height: 1000),
                                                      scale: 2, displays: displays, primaryTop: 900))
        XCTAssertThrowsError(try WindowPlacement.grid(for: .null, scale: 2, displays: displays, primaryTop: 900))
    }

    /// Only one application-owned window is given to the live path. Changing
    /// it while the mouse is held must never change an in-progress measurement.
    func testLiveWindowMeasuresTheDisplayedFrameAndUpdatesOnlyAfterMouseUp() async throws {
        guard let display = NSScreen.main else { throw XCTSkip("No window server") }
        let area = display.visibleFrame
        let rect = CGRect(x: floor(area.midX - 120), y: floor(area.midY - 80), width: 240, height: 160)
        let target = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        target.isReleasedWhenClosed = false
        target.animationBehavior = .none
        target.hasShadow = false
        target.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        target.orderBack(nil)
        target.setFrame(rect, display: true)
        target.display()
        let model = RulerModel()
        model.snap = false
        let meter = NSWindow(contentRect: CGRect(x: rect.midX - 226, y: rect.midY - 94, width: 452, height: 188),
                             styleMask: .titled, backing: .buffered, defer: false)
        meter.isReleasedWhenClosed = false
        model.mainWindow = meter
        meter.orderBack(nil)
        let originalPosition = meter.frame
        XCTAssertTrue(originalPosition.contains(rect))
        defer {
            model.liveControl.finish()
            meter.orderOut(nil); meter.close()
            target.orderOut(nil); target.close()
        }
        try await Task.sleep(for: .milliseconds(90))
        let contents = try await SCShareableContent.currentProcess
        let own = try XCTUnwrap(contents.windows.first { $0.windowID == CGWindowID(target.windowNumber) })
        let filter = SCContentFilter(desktopIndependentWindow: own)
        try model.liveControl.beginWindow(filter)
        for _ in 0..<150 {
            if model.live?.isStarting == false || model.notice != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let session = try XCTUnwrap(model.live, model.notice?.message ?? "No live session")
        let panels = NSApp.windows.compactMap { $0 as? LivePanel }.filter(\.isVisible)
        XCTAssertEqual(panels.count, 1)
        let overlay = try XCTUnwrap(panels.first)
        XCTAssertEqual(overlay.frame, rect)
        if area.width >= 1220 || area.height >= 710 {
            XCTAssertFalse(meter.frame.intersects(rect), "The meter must not cover a small selected window")
        }
        XCTAssertTrue(overlay.source.isWindow)
        XCTAssertTrue(session.windowOnly)
        XCTAssertNotEqual(overlay.frame, display.frame)
        let point = CGPoint(x: 31, y: 23)
        func color(_ raster: Raster?) -> String? { raster?.hex(at: point) }
        XCTAssertEqual(color(overlay.windowRaster), "#FF0000")
        XCTAssertTrue(model.sets.isEmpty)
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, adding: Bool = false) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type,
                location: CGPoint(x: x, y: 120), modifierFlags: adding ? .shift : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            overlay.sendEvent(event)
        }
        try mouse(.leftMouseDown, 20)
        XCTAssertTrue(session.dragging)
        target.backgroundColor = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        target.display()
        try await Task.sleep(for: .milliseconds(200))
        try mouse(.leftMouseDragged, 46)
        XCTAssertEqual(color(overlay.windowRaster), "#FF0000")
        XCTAssertEqual(session.lens?.color, "#FF0000")
        try mouse(.leftMouseUp, 46)
        XCTAssertEqual(session.readout?.length, 26)
        XCTAssertEqual(model.board.current.name, "Window")
        XCTAssertEqual(color(model.board.current.raster), "#FF0000")
        for _ in 0..<100 {
            if color(overlay.windowRaster) == "#0000FF" { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(color(overlay.windowRaster), "#0000FF")
        try mouse(.leftMouseDown, 20, adding: true)
        let more: CGFloat = 1 / display.backingScaleFactor
        try mouse(.leftMouseUp, 46 + more)
        XCTAssertEqual(session.readout?.comparison?.difference, more)
        XCTAssertEqual(model.board.pictures.count, 2)
        XCTAssertEqual(model.board.current.raster.size, overlay.source.pixels)
        XCTAssertEqual(color(model.board.current.raster), "#0000FF")
        let feed = try XCTUnwrap(overlay.feed)
        // The window's frame can change while a live preview is visible.
        target.setContentSize(CGSize(width: 200, height: 120))
        target.display()
        for _ in 0..<75 {
            if model.live == nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(model.live, "A resized window must not be read on the old grid")
        XCTAssertNotNil(model.notice)
        model.notice = nil
        model.liveControl.finish()
        XCTAssertFalse(overlay.isVisible)
        XCTAssertEqual(meter.frame, originalPosition)
        XCTAssertNil(overlay.windowRaster)
        XCTAssertNil(try feed.latest())
        let selection = try XCTUnwrap(model.prepareSaveSelection())
        XCTAssertEqual(selection.included.count, 1)
        selection.chooseGroup()
        XCTAssertEqual(selection.included.count, 2)
        XCTAssertEqual(selection.selectedLines, [1,2])
    }
}
