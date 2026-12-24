import AppKit
@preconcurrency import ScreenCaptureKit
import XCTest
@testable import Pica

@MainActor
final class DesktopMeterTests: XCTestCase {
    func testTwoClicksProjectToNearestAxisAndRetainFirstFrame() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 7, frame: CGRect(x: -150, y: 75, width: 150, height: 110), scale: 2)
        let original = try Raster(width: 300, height: 220) { c in
            // Quartz draws upwards. The two horizontal bars occupy source rows
            // 80..<110 and 35..<55. The second click is over the shorter bar.
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 300, height: 220))
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 40, y: 110, width: 53, height: 30))
            c.fill(CGRect(x: 40, y: 165, width: 45, height: 20))
        }
        let changed = try Raster(width: 300, height: 220) { _ in }
        let a = CGPoint(x: -129, y: 137.5)
        let b = CGPoint(x: -104, y: 162.5)
        try session.press(at: a, on: screen, raster: original)
        session.release(at: a)
        XCTAssertNil(model.personal)
        session.drag(to: b)
        XCTAssertEqual(session.readout?.length, 26.5)
        XCTAssertEqual(session.lens?.source.alignment, .horizontal)
        XCTAssertNil(model.personal)
        try session.press(at: b, on: screen, raster: changed)
        session.release(at: b)
        let line = try XCTUnwrap(model.personal?.selected?.line)
        XCTAssertEqual(line.start.x, 40)
        XCTAssertEqual(line.end, CGPoint(x: 93, y: line.start.y))
        XCTAssertTrue(model.personal?.current.raster === original)
        XCTAssertEqual(session.ink(on: screen).count, 1)
    }

    // Feed only our own test window to a transparent measurement panel.
    // The tests never request access to another application's screen.
    private func withDisplay(_ exercise: @MainActor (RulerModel, LivePanel, NSWindow) async throws -> Void) async throws {
        let area = try XCTUnwrap(NSScreen.main).visibleFrame
        let bounds = CGRect(x: area.minX + 16, y: area.minY + 32, width: 240, height: 156)
        let source = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        source.backgroundColor = .white
        source.hasShadow = false
        source.isReleasedWhenClosed = false
        source.animationBehavior = .none
        source.orderBack(nil)
        source.setFrame(bounds, display: true)
        source.display()
        let model = RulerModel()
        let meter = NSWindow(contentRect: bounds.offsetBy(dx: 270, dy: 0), styleMask: .titled,
                             backing: .buffered, defer: false)
        meter.isReleasedWhenClosed = false
        meter.orderBack(nil)
        model.mainWindow = meter
        defer {
            model.liveControl.finish()
            meter.close()
            source.close()
        }
        try await Task.sleep(for: .milliseconds(100))
        let content = try await SCShareableContent.currentProcess
        let target = try XCTUnwrap(content.windows.first { $0.windowID == CGWindowID(source.windowNumber) })
        let screen = try LiveScreen(id: 7, frame: bounds, scale: source.backingScaleFactor)
        let feed = try LiveFeed(filter: SCContentFilter(desktopIndependentWindow: target), screen: screen)
        model.liveControl.start { [feed] }
        for _ in 0..<160 {
            if let panel = NSApp.windows.compactMap({ $0 as? LivePanel }).first(where: { $0.isVisible && $0.feed === feed }) {
                try await exercise(model, panel, source)
                return
            }
            if model.notice != nil { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail(model.notice?.message ?? "No live panel")
    }

    private func click(_ panel: LivePanel, x: CGFloat, y: CGFloat, shift: Bool = false) throws {
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            panel.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: kind, location: CGPoint(x: x, y: y),
                modifierFlags: shift ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 4, clickCount: 1, pressure: 1)))
        }
    }

    func testPanelAcceptsTwoSeparateClicksThenShiftClicksAndALineClick() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            try click(panel, x: 26, y: 123)
            XCTAssertTrue(session.choosingEnd)
            XCTAssertNil(model.prepareSaveSelection())
            try click(panel, x: 30, y: 70)
            XCTAssertEqual(session.readout?.length, 53)
            XCTAssertFalse(session.choosingEnd)
            try click(panel, x: 79, y: 100, shift: true)
            try click(panel, x: 125, y: 83)
            XCTAssertEqual(session.ink(on: panel.source).map(\.tag), ["A", "B"])
            XCTAssertEqual(session.readout?.comparison?.difference, -7)
            try click(panel, x: 26, y: 90)
            XCTAssertEqual(model.board.journal.fixedID, 1)
            XCTAssertFalse(session.choosingEnd)
        }
    }
}
