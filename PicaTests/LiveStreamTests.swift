import AppKit
@preconcurrency import ScreenCaptureKit
import XCTest
@testable import Pica

/// AppKit changes ignoresMouseEvents immediately. WindowServer commits the
/// actual hit-test region asynchronously. Check each transition before the next.
@MainActor
func assertMouseTarget(_ number: Int, at points: [CGPoint], receivesClicks: Bool = true,
                       file: StaticString = #filePath, line: UInt = #line) async throws {
    func matches(_ point: CGPoint) -> Bool {
        (NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == number) == receivesClicks
    }
    for _ in 0..<60 {
        if points.allSatisfy({ matches($0) }) { return }
        try await Task.sleep(for: .milliseconds(12))
    }
    for point in points {
        XCTAssertTrue(matches(point), "Window \(number) at \(point) expected receivesClicks=\(receivesClicks)",
                      file: file, line: line)
    }
}

@MainActor
final class LiveStreamTests: XCTestCase {
    /// A disconnected capture service can drop the reply entirely. In that
    /// case the meter must remain usable without a screen-wide input panel.
    func testLostStartReplyReleasesTheMeterAndAllowsAnotherAttempt() async throws {
        let model = RulerModel()
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 80, height: 80), scale: 1)
        var stops = 0
        var attempts = 0
        func makeFeed() throws -> LiveFeed {
            try LiveFeed(screen: screen, startTimeout: .milliseconds(20)) { _ in
                LiveFeed.Channel(begin: { _ in attempts += 1 }, stop: { stops += 1 })
            }
        }
        defer { model.liveControl.finish() }
        for expected in 1...2 {
            let feed = try makeFeed()
            model.liveControl.start { [feed] }
            XCTAssertTrue(model.live?.isStarting == true)
            for _ in 0..<100 where model.live != nil { try await Task.sleep(for: .milliseconds(10)) }
            XCTAssertNil(model.live)
            XCTAssertEqual(model.notice?.message, model.text.errorMessage(CaptureError.startTimedOut))
            XCTAssertFalse(NSApp.windows.contains { $0 is LivePanel && $0.isVisible })
            XCTAssertEqual(attempts, expected)
            XCTAssertEqual(stops, expected)
            XCTAssertNil(try feed.latest())
            model.notice = nil
            XCTAssertTrue(model.ready)
        }
    }

    func testCancelledStartStopsEvenIfTheServiceRepliesAfterEscape() async throws {
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 80, height: 80), scale: 1)
        var stops = 0
        var completion: (@Sendable (Error?) -> Void)?
        let feed = try LiveFeed(screen: screen) { _ in
            LiveFeed.Channel(begin: { completion = $0 }, stop: { stops += 1 })
        }
        let task = Task { try await feed.start() }
        for _ in 0..<100 where completion == nil { try await Task.sleep(for: .milliseconds(5)) }
        let reply = try XCTUnwrap(completion)
        task.cancel()
        do { try await task.value; XCTFail("Cancelled feed started") }
        catch is CancellationError {}
        XCTAssertEqual(stops, 1)
        reply(nil)
        for _ in 0..<100 where stops == 1 { try await Task.sleep(for: .milliseconds(5)) }
        feed.stop()
        XCTAssertEqual(stops, 2, "A late success must be stopped without completing the request again")
        XCTAssertNil(try feed.latest())
    }

    func testExplicitStartFailureIsPreservedAndDeliveredOnlyOnce() async throws {
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 80, height: 80), scale: 1)
        let feed = try LiveFeed(screen: screen) { _ in
            LiveFeed.Channel(begin: { reply in
                reply(CaptureError.windowUnavailable)
                reply(CaptureError.displayUnavailable)
            }, stop: { XCTFail("No stream was opened") })
        }
        do { try await feed.start(); XCTFail("Expected the system error") }
        catch CaptureError.windowUnavailable {}
        feed.stop()
        XCTAssertNil(try feed.latest())
    }

    func testNativeDragShiftDragReferenceAndEscapeThroughAppKit() async throws {
        guard let display = NSScreen.main else { throw XCTSkip("No window server") }
        let frame = CGRect(x: display.frame.minX + 44, y: floor(display.frame.midY), width: 210, height: 120)
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.animationBehavior = .none
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.backgroundColor = .white
        window.orderBack(nil)
        window.setFrame(frame, display: true)
        window.display()
        defer { window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(100))
        let content = try await SCShareableContent.currentProcess
        let own = try XCTUnwrap(content.windows.first { $0.windowID == CGWindowID(window.windowNumber) })
        let screen = try LiveScreen(id: 7, frame: frame, scale: window.backingScaleFactor)
        let feed = try LiveFeed(filter: SCContentFilter(desktopIndependentWindow: own), screen: screen)
        let model = RulerModel()
        model.snap = false
        let meter = NSWindow(contentRect: frame.offsetBy(dx: 0, dy: -136), styleMask: .titled, backing: .buffered, defer: false)
        meter.isReleasedWhenClosed = false
        model.mainWindow = meter
        meter.orderBack(nil)
        defer { model.liveControl.finish(); meter.orderOut(nil); meter.close() }
        model.liveControl.start { [feed] }
        for _ in 0..<140 {
            if NSApp.windows.contains(where: { $0 is LivePanel && $0.isVisible }) || model.notice != nil { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        let overlay = try XCTUnwrap(NSApp.windows.first { $0 is LivePanel && $0.isVisible }, model.notice?.message ?? "")
        XCTAssertEqual(overlay.frame, frame)
        XCTAssertFalse(overlay.isOpaque)
        XCTAssertFalse(overlay.ignoresMouseEvents)
        overlay.displayIfNeeded()
        let number = overlay.windowNumber
        let empty = CGPoint(x: frame.minX + 92, y: frame.minY + 71)
        try await assertMouseTarget(number, at: [empty])
        func leftBorder() throws -> String {
            let view = try XCTUnwrap(overlay.contentView)
            let sample = try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { c in
                c.translateBy(x: 0, y: screen.pixels.height)
                c.scaleBy(x: screen.scale, y: -screen.scale)
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
                view.draw(view.bounds)
            }
            return sample.hex(at: CGPoint(x: 20 * screen.scale, y: 60 * screen.scale))
        }
        XCTAssertEqual(try leftBorder(), "Clear")
        model.liveControl.toggle()
        XCTAssertTrue(overlay.ignoresMouseEvents)
        try await assertMouseTarget(number, at: [empty], receivesClicks: false)
        XCTAssertEqual(try leftBorder(), "Clear")
        model.liveControl.toggle()
        XCTAssertFalse(overlay.ignoresMouseEvents)
        try await assertMouseTarget(number, at: [empty])
        XCTAssertEqual(try leftBorder(), "Clear")
        XCTAssertGreaterThan(meter.level.rawValue, overlay.level.rawValue)
        XCTAssertFalse(model.ready)
        XCTAssertNil(model.prepareSaveSelection(), "Do not offer the practice image while waiting for a live line")
        func command(_ key: String, code: UInt16) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
            NSApp.sendEvent(event)
        }
        func holdZoom(_ held: Bool) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: held ? .keyDown : .keyUp, location: .zero,
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
                context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: 6))
            NSApp.sendEvent(event)
        }
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, flags: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            overlay.sendEvent(event)
        }
        for row in 0...2 {
            let y = CGFloat(95 - row * 32)
            let x = CGFloat(70 + row)
            try mouse(.leftMouseDown, 20, y, flags: row == 0 ? [] : .shift)
            try mouse(.leftMouseDragged, x, y)
            XCTAssertEqual(model.live?.readout?.length, x - 20)
            if row == 1 {
                try command("=", code: 24)
                XCTAssertEqual(model.lensPower, 16)
                try command("-", code: 27)
                XCTAssertEqual(model.lensPower, 12)
                try holdZoom(true)
                XCTAssertEqual(model.live?.power, 24)
                XCTAssertEqual(model.lensPower, 12)
                XCTAssertEqual(model.live?.readout?.length, 51)
                try holdZoom(false)
                XCTAssertEqual(model.live?.power, 12)
                XCTAssertNil(model.prepareSaveSelection())
                XCTAssertNotNil(model.live)
            }
            try mouse(.leftMouseUp, x, y)
        }
        XCTAssertEqual(model.live?.ink(on: screen).count, 3)
        try mouse(.leftMouseDown, 25, 95)
        try mouse(.leftMouseUp, 25, 95)
        XCTAssertEqual(model.live?.readout?.comparison?.difference, 2)

        // Right-click the middle line while C is the latest reading and A is pinned.
        let secondary = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: 31, y: 63),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
            context: nil, eventNumber: 3, clickCount: 1, pressure: 1))
        let menu = try XCTUnwrap(overlay.contentView?.menu(for: secondary))
        try command("m", code: 46)
        XCTAssertEqual(model.live?.draft?.line.start, model.board.journal.reading(3)?.line.midpoint)
        XCTAssertFalse(meter.isMiniaturized)
        try mouse(.leftMouseDown, 108, 79)
        try mouse(.leftMouseUp, 108, 79)
        XCTAssertEqual(model.board.selected?.line.start, model.board.journal.reading(3)?.line.midpoint)
        XCTAssertEqual(model.board.journal.fixedID, 1)
        model.board.undo()
        try command("j", code: 38)
        XCTAssertEqual(model.live?.draft?.line.start, model.board.journal.reading(3)?.line.end)
        XCTAssertFalse(meter.isMiniaturized)
        try mouse(.leftMouseDown, 108, 79)
        try mouse(.leftMouseUp, 108, 79)
        XCTAssertEqual(model.board.selected?.tag, "D")
        XCTAssertEqual(model.board.selected?.line.start, model.board.journal.reading(3)?.line.end)
        model.board.undo()
        let middle = try XCTUnwrap(menu.items.firstIndex { $0.title == model.text("Start at Midpoint") })
        menu.performActionForItem(at: middle)
        XCTAssertEqual(model.live?.draft?.line.start, model.board.journal.reading(2)?.line.midpoint)
        try mouse(.rightMouseDown, 88, 32)
        XCTAssertEqual(model.live?.choosingEnd, false)
        let extend = try XCTUnwrap(menu.items.firstIndex { $0.title == model.text("Continue from End") })
        menu.performActionForItem(at: extend)
        XCTAssertEqual(model.live?.draft?.line.start, model.board.journal.reading(2)?.line.end)
        try mouse(.rightMouseDown, 88, 32)
        XCTAssertEqual(model.live?.choosingEnd, false)
        XCTAssertEqual(model.live?.ink(on: screen).count, 3)
        let adjust = try XCTUnwrap(menu.items.firstIndex { $0.title == model.text("Adjust Start") })
        menu.performActionForItem(at: adjust)
        XCTAssertEqual(model.board.selected?.tag, "B")
        XCTAssertEqual(model.board.activeEnd, .start)
        let right = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber, context: nil,
            characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}", isARepeat: false, keyCode: 124))
        NSApp.sendEvent(right)
        try await Task.sleep(for: .milliseconds(65))
        let changed = 51 - 1 / screen.scale
        XCTAssertEqual(model.live?.readout?.length, changed)
        XCTAssertEqual(model.live?.readout?.comparison?.difference, changed - 50)
        XCTAssertEqual(model.live?.lens?.source.point.x, 20 * screen.scale + 1)
        try holdZoom(true)
        XCTAssertEqual(model.live?.power, 24)
        XCTAssertEqual(model.live?.readout?.length, changed)
        try holdZoom(false)
        model.board.undo()
        XCTAssertEqual(model.live?.readout?.length, 51)
        let remove = try XCTUnwrap(menu.items.firstIndex { $0.title == model.text("Delete Line") })
        menu.performActionForItem(at: remove)
        XCTAssertEqual(model.live?.ink(on: screen).map(\.tag), ["A", "C"])
        model.board.undo()
        XCTAssertEqual(model.live?.ink(on: screen).map(\.tag), ["A", "B", "C"])
        try mouse(.leftMouseDown, 50, 32, flags: .shift)
        try mouse(.leftMouseDragged, 100, 25)
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        overlay.sendEvent(escape)
        XCTAssertNil(model.live)
        XCTAssertTrue(model.ready)
        XCTAssertFalse(overlay.isVisible)
        XCTAssertNil(try feed.latest())
        XCTAssertEqual(meter.level, .floating)
        XCTAssertEqual(model.personal?.journal.readings.count, 3)
        XCTAssertEqual(model.personal?.journal.fixedID, 1)
        XCTAssertTrue(overlay.ignoresMouseEvents)
        try await assertMouseTarget(number, at: [empty], receivesClicks: false)
    }

    /// Use only the test host's own window. The test must never enumerate other
    /// apps or ask for access to the desktop.
    func testStationaryPointerFollowsWindowChangesAndStoppingReleasesTheSample() async throws {
        guard let display = NSScreen.main else { throw XCTSkip("No window server") }
        let frame = CGRect(x: floor(display.frame.midX), y: floor(display.frame.midY), width: 160, height: 100)
        let target = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        target.animationBehavior = .none
        target.hasShadow = false
        target.isReleasedWhenClosed = false
        target.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        target.orderBack(nil)
        target.setFrame(frame, display: true)
        target.display()
        defer { target.orderOut(nil); target.close() }
        try await Task.sleep(for: .milliseconds(100))
        let content = try await SCShareableContent.currentProcess
        let own = try XCTUnwrap(content.windows.first { $0.windowID == CGWindowID(target.windowNumber) })
        let filter = SCContentFilter(desktopIndependentWindow: own)
        let screen = try LiveScreen(id: 0, frame: frame, scale: target.backingScaleFactor)
        let feed = try LiveFeed(filter: filter, screen: screen)
        try await feed.start()
        defer { feed.stop() }
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let pointer = CGPoint(x: frame.midX, y: frame.midY)
        func waitForColor(red: Bool) async throws {
            for _ in 0..<100 {
                if let current = try feed.latest() {
                    try session.hover(at: pointer, frame: current)
                    if let lens = session.lens {
                        let hex = try XCTUnwrap(UInt32(lens.color.dropFirst(), radix: 16))
                        let r = (hex >> 16) & 255, b = hex & 255
                        if red ? (r > 240 && b < 15) : (b > 240 && r < 15) { return }
                    }
                }
                try await Task.sleep(for: .milliseconds(25))
            }
            XCTFail("The loupe did not update. Last color \(session.lens?.color ?? "none")")
        }
        try await waitForColor(red: true)
        target.backgroundColor = NSColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)
        target.display()
        try await waitForColor(red: false)
        XCTAssertTrue(model.sets.isEmpty)
        feed.stop()
        XCTAssertNil(try feed.latest())
    }
}
