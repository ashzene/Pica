import AppKit
@preconcurrency import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import Pica

@MainActor
final class DesktopMeterTests: XCTestCase {
    func testUnchangedScreenNotificationDoesNotSilentlyAbortTheFirstFrame() async throws {
        let model = RulerModel()
        model.liveControl.start {
            try await Task.sleep(for: .seconds(10))
            return []
        }
        defer { model.liveControl.finish() }
        let pending = try XCTUnwrap(model.live)
        XCTAssertTrue(pending.isStarting)
        NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
        XCTAssertTrue(model.live === pending)
        XCTAssertNil(model.notice)
    }

    func testUnchangedScreenNotificationKeepsTheVisibleRulerAndItsFirstPoint() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            try click(panel, x: 50, y: 80)
            XCTAssertTrue(session.choosingEnd)
            NotificationCenter.default.post(name: NSApplication.didChangeScreenParametersNotification, object: NSApp)
            XCTAssertTrue(session === model.live)
            XCTAssertTrue(panel.isVisible)
            guard panel.isVisible else { return }
            try click(panel, x: 76, y: 80)
            XCTAssertEqual(session.readout?.length, 26)
        }
    }

    func testRealChangesToPixelGridCancelStartupEvenWhenThePointSizeIsUnchanged() async throws {
        let original = try LiveCoordinator.currentDisplays()
        let first = try XCTUnwrap(original.first)
        let moved = try LiveScreen(id: first.id, frame: first.frame.offsetBy(dx: -1, dy: 0), scale: first.scale)
        let scaled = try LiveScreen(id: first.id, frame: first.frame, scale: first.scale / 2)
        let other = try LiveScreen(id: first.id &+ 15, frame: first.frame, scale: first.scale)
        for altered in [[], [moved], [scaled], [other]] {
            let model = RulerModel()
            model.liveControl.start {
                try await Task.sleep(for: .seconds(10))
                return []
            }
            let pending = try XCTUnwrap(model.live)
            model.liveControl.checkDisplays(Array(original.reversed()))
            XCTAssertTrue(pending === model.live)
            model.liveControl.checkDisplays(altered + Array(original.dropFirst()))
            XCTAssertNil(model.live)
            XCTAssertTrue(model.sets.isEmpty)
        }
    }

    func testNearAxisClicksProjectBeforeSamplingAndRetainFirstFrame() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 7, frame: CGRect(x: -150, y: 75, width: 150, height: 110), scale: 2)
        let original = try Raster(width: 300, height: 220) { c in
            // Quartz draws upwards. The two horizontal bars occupy source rows
            // 92..<110 and 79..<89. The second click is over the shorter bar.
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 300, height: 220))
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 40, y: 110, width: 53, height: 18))
            c.fill(CGRect(x: 40, y: 131, width: 45, height: 10))
        }
        let changed = try Raster(width: 300, height: 220) { _ in }
        let a = CGPoint(x: -129, y: 137.5)
        let b = CGPoint(x: -104, y: 142.5)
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

    func testDiagonalBetweenCornersSnapsInBothDimensionsUnlessOptionIsHeld() async throws {
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 160, height: 140), scale: 2)
        let image = try Raster(width: 320, height: 280) { c in
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 60, y: 70, width: 120, height: 160))
        }
        let a = CGPoint(x: 31, y: 114)
        let b = CGPoint(x: 89, y: 36)
        let corners = Segment(start: CGPoint(x: 60, y: 50), end: CGPoint(x: 180, y: 210))
        let raw = Segment(start: screen.source(a), end: screen.source(b))
        for flags: NSEvent.ModifierFlags in [[], .option] {
            let model = RulerModel()
            let session = LiveMeasurement(model: model)
            try session.press(at: a, on: screen, raster: image, flags: flags)
            session.release(at: a, flags: flags)
            session.drag(to: b, flags: flags)
            let expected = flags.isEmpty ? corners : raw
            XCTAssertEqual(session.readout?.reading.line, expected)
            XCTAssertEqual(session.lens?.source.point, expected.end)
            try session.press(at: b, on: screen, raster: image, flags: flags)
            session.release(at: b, flags: flags)
            XCTAssertEqual(model.personal?.selected?.line, expected)
        }
    }

    // Feed only our own test window to a transparent measurement panel.
    // The tests never request access to another application's screen.
    private func withDisplay(nearPointer: Bool = false, _ exercise: @MainActor (RulerModel, LivePanel, NSWindow) async throws -> Void) async throws {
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
        if nearPointer {
            let point = NSEvent.mouseLocation
            meter.setFrameOrigin(CGPoint(x: point.x - 60, y: point.y - 100))
        }
        let original = meter.frame
        model.liveControl.start { [feed] }
        for _ in 0..<160 {
            if let panel = NSApp.windows.compactMap({ $0 as? LivePanel }).first(where: { $0.isVisible && $0.feed === feed }) {
                XCTAssertEqual(meter.frame, original, "Only the user moves the meter")
                try await exercise(model, panel, source)
                return
            }
            if model.notice != nil { break }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail(model.notice?.message ?? "No live panel")
    }

    private func send(_ kind: NSEvent.EventType, to panel: LivePanel, at point: CGPoint, shift: Bool = false) throws {
        panel.sendEvent(try XCTUnwrap(NSEvent.mouseEvent(with: kind, location: point,
            modifierFlags: shift ? .shift : [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber, context: nil, eventNumber: 4, clickCount: 1, pressure: 1)))
    }

    private func click(_ panel: LivePanel, x: CGFloat, y: CGFloat, shift: Bool = false) throws {
        let point = CGPoint(x: x, y: y)
        try send(.leftMouseDown, to: panel, at: point, shift: shift)
        try send(.leftMouseUp, to: panel, at: point, shift: shift)
    }

    func testStartingWithThePointerOnTheButtonDoesNotSendTheMeterToACorner() async throws {
        try await withDisplay(nearPointer: true) { model, _, _ in
            XCTAssertTrue(model.live?.isDesktop == true)
        }
    }

    func testTwoClicksShowAndKeepTheSameDiagonalAsAFreeDrag() async throws {
        try await withDisplay { model, panel, _ in
            let live = try XCTUnwrap(model.live)
            try click(panel, x: 40, y: 120)
            let end = panel.convertPoint(toScreen: CGPoint(x: 100, y: 40))
            live.drag(to: end)
            XCTAssertEqual(live.readout?.length, 100)
            try click(panel, x: 100, y: 40)
            let line = try XCTUnwrap(model.personal?.selected?.line)
            XCTAssertEqual(line.end, panel.source.source(end))
            XCTAssertEqual(line.length, 100 * panel.source.scale)
            XCTAssertEqual(live.readout?.length, 100)

            let tip = CGPoint(x: 215, y: 120)
            try send(.leftMouseDown, to: panel, at: CGPoint(x: 155, y: 40))
            try send(.leftMouseDragged, to: panel, at: tip)
            XCTAssertEqual(live.readout?.length, 100)
            try send(.leftMouseUp, to: panel, at: tip)
            XCTAssertEqual(live.ink(on: panel.source).map(\.tag), ["A", "B"])
            XCTAssertEqual(live.readout?.comparison?.difference, 0)
            XCTAssertEqual(model.personal?.selected?.line.length, line.length)
        }
    }

    func testLiveScreenSaveIsExplicitKeepsLinesAndDoesNotOpenPanelForDraft() async throws {
        try await withDisplay { model, panel, _ in
            let live = try XCTUnwrap(model.live)
            let session = model.liveControl
            let store = model.library.store
            defer { try? FileManager.default.removeItem(at: store.directory) }
            session.saveScreen()
            XCTAssertNil(model.pendingSave)
            try click(panel, x: 40, y: 100)
            session.saveScreen()
            XCTAssertNil(model.pendingSave)
            try click(panel, x: 87, y: 104)
            try click(panel, x: 40, y: 52)
            try click(panel, x: 90, y: 52)
            try click(panel, x: 158, y: 120)
            try click(panel, x: 188, y: 80)
            let lines = live.ink(on: panel.source).map(\.line)
            XCTAssertEqual(lines.map(\.length), [47, 50, 50].map { $0 * panel.source.scale })
            XCTAssertEqual(lines.last?.dx, 30 * panel.source.scale)
            XCTAssertEqual(lines.last?.dy, 40 * panel.source.scale)
            XCTAssertTrue(try store.list().isEmpty)
            let save = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                characters: "s", charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1))
            XCTAssertTrue(session.handle(save))
            let success = await model.pendingSave?.value
            XCTAssertEqual(success, true)
            XCTAssertEqual(try store.list(), model.library.items)
            XCTAssertEqual(model.library.items.count, 1)
            XCTAssertEqual(model.toast, model.text("Saved to Library"))
            let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber, context: nil,
                characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
            XCTAssertTrue(model.live === live)
            XCTAssertTrue(panel.isVisible)
            XCTAssertEqual(live.ink(on: panel.source).map(\.line), lines)
            XCTAssertTrue(session.handle(escape))
            XCTAssertFalse(panel.isVisible)
            XCTAssertNil(model.live)
            let item = try XCTUnwrap(model.library.items.first)
            try await model.editLibraryItem(item)
            XCTAssertEqual(model.board.visible.map(\.line), lines)
            XCTAssertEqual(model.board.current.calibration.pixelsPerPoint, panel.source.scale)
        }
    }

    func testLibraryShortcutHandlingLeavesTheUnderlyingGroupUntouched() async throws {
        try await withDisplay { model, panel, _ in
            let library = NSWindow(contentRect: panel.frame, styleMask: .titled, backing: .buffered, defer: false)
            library.isReleasedWhenClosed = false
            defer { library.close() }
            model.library.window = library
            try click(panel, x: 40, y: 100)
            try click(panel, x: 87, y: 104)
            let original = model.board.journal
            for (letter, code) in [("c", UInt16(8)), ("s", 1), ("w", 13), ("z", 6), ("\u{1B}", 53)] {
                let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero,
                    modifierFlags: code == 53 ? [] : .command, timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: library.windowNumber, context: nil, characters: letter,
                    charactersIgnoringModifiers: letter, isARepeat: false, keyCode: code))
                XCTAssertFalse(model.liveControl.handle(key))
            }
            XCTAssertNil(model.pendingSave)
            XCTAssertNotNil(model.live)
            XCTAssertTrue(panel.isVisible)
            XCTAssertEqual(model.board.journal, original)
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
            try click(panel, x: 115, y: 52)
            XCTAssertEqual(session.ink(on: panel.source).map(\.tag), ["A", "B"])
            XCTAssertEqual(session.readout?.comparison?.difference, 7)
            try click(panel, x: 26, y: 90)
            XCTAssertEqual(model.board.journal.fixedID, 1)
            XCTAssertFalse(session.choosingEnd)
        }
    }

    func testFreezingAnOpenPopupKeepsTheOriginalPixelsAndTheGroupUntilResume() async throws {
        try await withDisplay { model, panel, source in
            let live = try XCTUnwrap(model.live)
            try click(panel, x: 42, y: 52)
            try click(panel, x: 68, y: 53)
            model.performShortcut(.live)
            XCTAssertTrue(live.passesClicks)
            model.performShortcut(.freeze)
            XCTAssertTrue(model.live === live)
            XCTAssertFalse(live.passesClicks)
            XCTAssertFalse(panel.ignoresMouseEvents)
            let frozen = try XCTUnwrap(live.stillImage(on: panel.source))
            let inside = CGPoint(x: 70, y: 90)
            XCTAssertEqual(frozen.hex(at: inside), "#FFFFFF")
            source.backgroundColor = .black
            source.display()
            for _ in 0..<60 {
                if try panel.feed?.latest()?.snapshot().hex(at: inside) == "#000000" { break }
                try await Task.sleep(for: .milliseconds(15))
            }
            XCTAssertEqual(try panel.feed?.latest()?.snapshot().hex(at: inside), "#000000")
            try click(panel, x: 42, y: 111)
            try click(panel, x: 69, y: 111)
            XCTAssertEqual(live.readout?.comparison?.difference, 1)
            XCTAssertEqual(live.ink(on: panel.source).map(\.tag), ["A", "B"])
            XCTAssertTrue(model.board.current.raster === frozen)
            let store = model.library.store
            defer { try? FileManager.default.removeItem(at: store.directory) }
            model.liveControl.requestSaveScreen()
            let ok = await model.pendingSave?.value
            XCTAssertEqual(ok, true)
            let saved = try store.load(XCTUnwrap(model.library.selectedItem))
            XCTAssertEqual(saved.source.hex(at: inside), "#FFFFFF")
            XCTAssertEqual(saved.set.journal.readings.map(\.tag), ["A", "B"])
            model.performShortcut(.freeze)
            XCTAssertFalse(live.isHoldingImage)
            XCTAssertTrue(model.live === live)
            XCTAssertEqual(live.ink(on: panel.source).count, 2)
        }
    }

    func testAClosedPopupCanBeHeldWithoutDrawingAFrameAroundIt() async throws {
        try await withDisplay { model, panel, _ in
            let grid = panel.source
            let controller = model.liveControl
            let session = try XCTUnwrap(model.live)
            let row: [String: Any] = [
                kCGWindowLayer as String: NSWindow.Level.statusBar.rawValue, kCGWindowOwnerPID as String: 42,
                kCGWindowBounds as String: CGRect(x: grid.frame.minX + 31, y: 32, width: 119, height: 85)
                    .dictionaryRepresentation
            ]
            model.showEdgeHint = false
            controller.findPopup = { displays in
                StatusPopover.locate(in: displays, top: grid.frame.maxY, windows: [row], excluding: 77)
            }
            controller.toggle()
            controller.trackMeter(true)
            controller.findPopup = { _ in nil }
            controller.toggle()
            XCTAssertTrue(session.isHoldingImage)
            @MainActor func sample() throws -> String {
                let view = try XCTUnwrap(panel.contentView)
                let result = try Raster(width: Int(grid.pixels.width), height: Int(grid.pixels.height)) { c in
                    c.translateBy(x: 0, y: grid.pixels.height)
                    c.scaleBy(x: grid.scale, y: -grid.scale)
                    NSGraphicsContext.saveGraphicsState()
                    defer { NSGraphicsContext.restoreGraphicsState() }
                    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
                    view.draw(view.bounds)
                }
                return result.hex(at: CGPoint(x: 31 * grid.scale, y: 74 * grid.scale))
            }
            XCTAssertEqual(try sample(), "#FFFFFF")
            model.showEdgeHint = true
            XCTAssertEqual(try sample(), "#FFFFFF", "Popup geometry alone must never add a blue border.")
            controller.toggleHold()
            XCTAssertFalse(session.isHoldingImage)
            XCTAssertEqual(try sample(), "Clear", "Resuming live input must drop the old popup border.")
        }
    }

    func testReturningFromAStatusPopupKeepsTheFrameBeforeTheMouseDown() async throws {
        try await withDisplay { model, panel, source in
            let session = try XCTUnwrap(model.live)
            let owner = model.liveControl
            let grid = panel.source
            let status = StatusPopover(screen: grid, frame: CGRect(x: 22, y: 12, width: 120, height: 80))
            var checks = 0
            owner.findPopup = { grids in
                XCTAssertEqual(grids, [grid])
                checks += 1
                return checks == 1 ? status : nil
            }
            owner.toggle()
            XCTAssertTrue(session.passesClicks)
            XCTAssertTrue(panel.ignoresMouseEvents)
            let inside = CGPoint(x: 55, y: 60)
            // Toss closes itself on an outside mouse down. Its next frame
            // can reach us before the Resume button receives mouse up.
            owner.trackMeter(true)
            for _ in 0..<60 { owner.trackMeter(true) }
            XCTAssertEqual(checks, 1, "Do not poll the window list at display rate")
            XCTAssertEqual(session.meterPopup?.preview?.width, Int(120 * grid.scale))
            XCTAssertEqual(session.meterPopup?.preview?.height, Int(80 * grid.scale))
            XCTAssertEqual(owner.popupPreview(on: grid)?.hex(at: inside), "#FFFFFF",
                           "A menu can consume the entire first click. Protect it on entry.")
            source.backgroundColor = .black
            source.display()
            owner.meterMouseDown()
            XCTAssertEqual(owner.popupPreview(on: panel.source)?.hex(at: inside), "#FFFFFF")
            XCTAssertTrue(panel.ignoresMouseEvents)
            owner.toggle()
            for _ in 0..<60 {
                if try panel.feed?.latest()?.snapshot().hex(at: inside) == "#000000" { break }
                try await Task.sleep(for: .milliseconds(20))
            }
            XCTAssertEqual(try panel.feed?.latest()?.snapshot().hex(at: inside), "#000000")
            XCTAssertFalse(session.passesClicks)
            XCTAssertTrue(session.isHoldingImage)
            XCTAssertEqual(session.stillImage(on: panel.source)?.hex(at: inside), "#FFFFFF")
            XCTAssertNil(owner.popupPreview(on: panel.source))
            XCTAssertNil(model.personal, "A popup alone must not create a group.")
            owner.toggle()
            owner.toggle()
            XCTAssertFalse(session.isHoldingImage, "Ordinary apps must stay live.")
            owner.findPopup = { _ in status }
            owner.toggle()
            owner.trackMeter(true)
            XCTAssertNotNil(owner.popupPreview(on: grid))
            owner.trackMeter(false)
            XCTAssertNil(owner.popupPreview(on: grid), "Never show a stale picture over clickable controls.")
            XCTAssertTrue(session.passesClicks)
            owner.toggle()
            XCTAssertTrue(session.isHoldingImage, "Resuming by keyboard should also protect an open status item.")
            XCTAssertEqual(session.stillImage(on: grid)?.hex(at: inside), "#000000")
        }
    }

    func testMenuTimerYieldsMouseThenCapturesAndCanBeCanceledWithoutClearing() async throws {
        try await withDisplay { model, panel, _ in
            let live = try XCTUnwrap(model.live)
            let coordinator = model.liveControl
            try click(panel, x: 48, y: 56)
            try click(panel, x: 100, y: 56)
            coordinator.togglePopupTimer(step: .milliseconds(20))
            XCTAssertEqual(live.popupCountdown, 3)
            XCTAssertTrue(panel.ignoresMouseEvents)
            XCTAssertFalse(model.canSaveScreen)
            coordinator.togglePopupTimer()
            XCTAssertNil(live.popupCountdown)
            XCTAssertFalse(panel.ignoresMouseEvents)
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertFalse(live.isHoldingImage)
            XCTAssertNil(live.popupCountdown)
            coordinator.togglePopupTimer(step: .milliseconds(20))
            for _ in 0..<40 where live.popupCountdown != nil { try await Task.sleep(for: .milliseconds(20)) }
            XCTAssertNil(live.popupCountdown)
            XCTAssertTrue(live.isHoldingImage)
            XCTAssertFalse(panel.ignoresMouseEvents)
            XCTAssertTrue(model.canSaveScreen)
            XCTAssertEqual(live.ink(on: panel.source).count, 1)
            coordinator.toggleHold()
            coordinator.togglePopupTimer(step: .milliseconds(20))
            coordinator.finish()
            try await Task.sleep(for: .milliseconds(100))
            XCTAssertNil(model.live)
            XCTAssertNil(live.popupCountdown)
            XCTAssertFalse(live.isHoldingImage)
            XCTAssertTrue(try model.library.store.list().isEmpty)
        }
    }

    func testLivePanelSitsAboveAStatusPopoverWithoutActivatingItsApplication() async throws {
        try await withDisplay { model, panel, underlying in
            XCTAssertTrue(panel.styleMask.contains(.nonactivatingPanel))
            XCTAssertTrue(panel.becomesKeyOnlyIfNeeded)
            XCTAssertFalse(try XCTUnwrap(panel.contentView).needsPanelToBecomeKey)
            XCTAssertGreaterThan(panel.level.rawValue, NSWindow.Level.statusBar.rawValue)
            XCTAssertGreaterThan(LivePanel.meterLevel.rawValue, panel.level.rawValue)
            XCTAssertLessThan(LivePanel.meterLevel.rawValue, NSWindow.Level.popUpMenu.rawValue)
            let popover = NSPanel(contentRect: underlying.frame, styleMask: [.borderless, .nonactivatingPanel],
                                  backing: .buffered, defer: false)
            popover.level = .statusBar
            popover.hidesOnDeactivate = false
            popover.isReleasedWhenClosed = false
            popover.becomesKeyOnlyIfNeeded = true
            popover.animationBehavior = .none
            popover.orderFrontRegardless()
            defer { popover.close() }
            let point = panel.convertPoint(toScreen: CGPoint(x: 128, y: 83))
            try await assertMouseTarget(panel.windowNumber, at: [point])
            model.performShortcut(.live)
            try await assertMouseTarget(popover.windowNumber, at: [point])
            model.performShortcut(.live)
            try await assertMouseTarget(panel.windowNumber, at: [point])
            try click(panel, x: 44, y: 88)
            try click(panel, x: 70, y: 89)
            XCTAssertEqual(model.live?.readout?.length, 26)
            XCTAssertTrue(popover.isVisible)
        }
    }

    func testMeterButtonsAndKeyboardCommandsShareTheSameLines() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            let meter = try XCTUnwrap(model.mainWindow)
            let host = NSHostingView(rootView: MeterActions(model: model, live: session))
            meter.contentView = host
            meter.setContentSize(CGSize(width: 376, height: 54))
            try click(panel, x: 33, y: 63)
            try click(panel, x: 84, y: 63)
            let lines = session.ink(on: panel.source)
            XCTAssertEqual(lines.count, 1)

            @MainActor func press(_ action: MeterAction) async throws {
                let label = action.title(through: session.passesClicks, held: session.isHoldingImage, text: model.text)
                // SwiftUI sometimes publishes no accessibility tree for an
                // in-process host. Check its buttons whenever available, but
                // always exercise the actual click targets in this window.
                meter.layoutIfNeeded()
                meter.displayIfNeeded()
                let nodes = (host.accessibilityChildren() ?? []).map { $0 as AnyObject }
                if !nodes.isEmpty {
                    let button = try XCTUnwrap(nodes.first { $0.accessibilityLabel?() == label }, label)
                    XCTAssertEqual(button.accessibilityRole?(), .button)
                }

                // The middle button has a fixed width. The other three split
                // the remaining space in the 376 × 54 pt meter footer.
                let x: CGFloat = switch action {
                case .save: 45
                case .switchMouse: 147
                case .freeze: 249
                case .end: 332
                }
                func mouse(_ kind: NSEvent.EventType) throws -> NSEvent {
                    try XCTUnwrap(NSEvent.mouseEvent(with: kind, location: CGPoint(x: x, y: 27),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: meter.windowNumber, context: nil, eventNumber: 4, clickCount: 1,
                        pressure: kind == .leftMouseDown ? 1 : 0))
                }
                let through = session.passesClicks, held = session.isHoldingImage
                let down = try mouse(.leftMouseDown)
                // A button may enter a tracking loop during mouseDown. Queue
                // mouseUp locally first. Neither event goes to the system.
                meter.postEvent(try mouse(.leftMouseUp), atStart: true)
                meter.sendEvent(down)
                for _ in 0..<60 {
                    try await Task.sleep(for: .milliseconds(10))
                    switch action {
                    case .switchMouse: if session.passesClicks != through { return }
                    case .freeze: if session.isHoldingImage != held { return }
                    case .save: if model.showSaveInFooter || model.pendingSave != nil { return }
                    case .end: if model.live == nil { return }
                    }
                }
                XCTFail("No response to a click on " + label)
            }
            let point = panel.convertPoint(toScreen: CGPoint(x: 53, y: 63))
            try await assertMouseTarget(panel.windowNumber, at: [point])
            try await press(.switchMouse)
            XCTAssertTrue(panel.ignoresMouseEvents)
            try await assertMouseTarget(panel.windowNumber, at: [point], receivesClicks: false)
            model.performShortcut(.live)
            XCTAssertFalse(panel.ignoresMouseEvents)
            try await assertMouseTarget(panel.windowNumber, at: [point])
            try await press(.freeze)
            XCTAssertTrue(session.isHoldingImage)
            model.performShortcut(.freeze)
            XCTAssertFalse(session.isHoldingImage)
            model.performShortcut(.live)
            try await assertMouseTarget(panel.windowNumber, at: [point], receivesClicks: false)
            try await press(.switchMouse)
            XCTAssertFalse(panel.ignoresMouseEvents)
            try await assertMouseTarget(panel.windowNumber, at: [point])
            model.performShortcut(.freeze)
            try await press(.freeze)
            XCTAssertFalse(session.isHoldingImage)
            let store = model.library.store
            defer { try? FileManager.default.removeItem(at: store.directory) }
            XCTAssertTrue(try store.list().isEmpty)
            try await press(.save)
            _ = await model.pendingSave?.value
            XCTAssertEqual(try store.list().count, 1)
            XCTAssertEqual(session.ink(on: panel.source), lines)
            try await press(.end)
            XCTAssertNil(model.live)
            XCTAssertFalse(panel.isVisible)
        }
    }

    func testGlobalSwitchLetsMouseThroughEveryPartOfTheVisibleOverlayAndBack() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            try click(panel, x: 33, y: 63)
            try click(panel, x: 84, y: 63)
            try click(panel, x: 33, y: 111, shift: true)
            try click(panel, x: 85, y: 112)
            try click(panel, x: 50, y: 63)
            XCTAssertEqual(model.board.journal.fixedID, 1)
            let old = model.board.journal
            let contents = session.ink(on: panel.source)
            XCTAssertEqual(contents.count, 2)
            let points = [CGPoint(x: 53, y: 63), CGPoint(x: 34, y: 111), CGPoint(x: 140, y: 92)]
                .map { panel.convertPoint(toScreen: $0) }
            panel.display()
            try await assertMouseTarget(panel.windowNumber, at: points)
            model.performShortcut(.live)
            XCTAssertTrue(panel.ignoresMouseEvents)
            XCTAssertTrue(panel.isVisible)
            XCTAssertTrue(model.live === session)
            XCTAssertEqual(session.ink(on: panel.source), contents)
            try await assertMouseTarget(panel.windowNumber, at: points, receivesClicks: false)
            guard model.live != nil else { return }
            model.performShortcut(.live)
            XCTAssertFalse(panel.ignoresMouseEvents)
            try await assertMouseTarget(panel.windowNumber, at: points)
            XCTAssertEqual(model.board.journal, old)
            XCTAssertEqual(session.readout?.comparison?.difference, 1)
        }
    }

    func testAppSwitchKeepsLinesReleasesFrozenDesktopAndDoesNotStealInputBack() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            try click(panel, x: 49, y: 60)
            try click(panel, x: 90, y: 59)
            model.liveControl.toggleHold()
            XCTAssertTrue(session.isHoldingImage)
            try click(panel, x: 32, y: 23, shift: true)
            XCTAssertTrue(session.choosingEnd)
            NotificationCenter.default.post(name: NSApplication.didResignActiveNotification, object: NSApp)
            XCTAssertTrue(model.live === session)
            XCTAssertTrue(panel.ignoresMouseEvents)
            XCTAssertTrue(panel.isVisible)
            XCTAssertFalse(session.isHoldingImage)
            XCTAssertNil(session.stillImage(on: panel.source))
            XCTAssertFalse(session.choosingEnd)
            XCTAssertEqual(session.ink(on: panel.source).map(\.tag), ["A"])
            NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: NSApp)
            XCTAssertTrue(panel.ignoresMouseEvents)
            XCTAssertEqual(model.personal?.journal.readings.count, 1)
        }
    }

    func testOpeningPicaRequestsDesktopAccessOnceAndPicksUpApprovalOnReturn() async throws {
        let model = RulerModel(startOnDesktop: true)
        var approved = false
        var requests = 0
        let permission = DesktopPermission(check: { approved }, request: { requests += 1; return false })
        var starts = 0
        func activate() {
            model.activateMeter(permission: permission) { starts += 1 }
        }
        XCTAssertFalse(model.hasDocument)
        XCTAssertNil(model.prepareSaveSelection())
        activate()
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(starts, 0)
        XCTAssertNil(model.sheet)
        XCTAssertEqual(model.meter.screen, .needsAccess)
        activate()
        XCTAssertEqual(requests, 1)
        approved = true
        activate()
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(model.meter.screen, .stopped)
        activate()
        XCTAssertEqual(starts, 1, "Returning after Esc must not resume sharing")
    }

    func testFinderOpeningFilesWinsOverStartupIncludingAnInvalidFile() async throws {
        let model = RulerModel(startOnDesktop: true)
        let permission = DesktopPermission(check: { XCTFail("File opens must not check the screen"); return false },
                                            request: { XCTFail("File opens must not prompt"); return false })
        model.load(files: [URL(fileURLWithPath: "/missing/" + UUID().uuidString + ".picaset")])
        for _ in 0..<150 where model.isReading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(model.notice)
        model.notice = nil
        model.activateMeter(permission: permission) { XCTFail("No desktop after a file error") }
        XCTAssertFalse(model.hasDocument)
        XCTAssertEqual(model.meter.screen, .stopped)
    }

    func testApprovedLaunchAndEscapeKeepTheSampleOutOfTheCompactMeter() async throws {
        let model = RulerModel(startOnDesktop: true)
        let permission = DesktopPermission(check: { true }, request: { XCTFail("No repeat prompt"); return false })
        var opened = false
        model.activateMeter(permission: permission) { opened = true }
        XCTAssertTrue(opened)
        XCTAssertNil(model.prepareSaveSelection())
        model.showMeter(false)
        XCTAssertTrue(model.meter.compact)
        XCTAssertNil(model.sheet)
        XCTAssertNil(model.notice)
        model.showStudy()
        XCTAssertTrue(model.hasDocument)
        model.showMeter(false)
        XCTAssertFalse(model.meter.compact)
        model.forgetPersonal()
        XCTAssertTrue(model.meter.compact)
        XCTAssertEqual(model.meter.screen, .stopped)
        XCTAssertNil(model.prepareSaveSelection())
    }

    func testSmallMotionOnOneSnappedEdgeStillPlacesTheStartButARealPixelDragIsKept() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 9, frame: CGRect(x: 0, y: 0, width: 180, height: 120), scale: 2)
        let image = try Raster(width: 360, height: 240) { c in
            c.setFillColor(CGColor(gray: 1, alpha: 1))
            c.fill(CGRect(x: 56, y: 0, width: 79, height: 240))
        }
        // A tiny sideways tremor can leave both ends snapped to the same edge.
        try session.press(at: CGPoint(x: 28, y: 60), on: screen, raster: image)
        session.release(at: CGPoint(x: 28.5, y: 60))
        XCTAssertTrue(session.choosingEnd)
        XCTAssertNil(model.personal)
        let tip = CGPoint(x: 67, y: 64)
        try session.press(at: tip, on: screen, raster: image)
        session.release(at: tip)
        XCTAssertEqual(session.readout?.length, 39.5)
        try session.press(at: CGPoint(x: 50, y: 83), on: screen, raster: image, flags: .shift)
        session.release(at: CGPoint(x: 50.5, y: 83))
        XCTAssertFalse(session.choosingEnd)
        XCTAssertEqual(session.readout?.length, 0.5)
        XCTAssertEqual(model.personal?.journal.readings.count, 2)
    }

    func testDeleteAndRightClickCancelOnlyThePendingPointThenEscapeRemovesEverything() async throws {
        try await withDisplay { model, panel, _ in
            let session = try XCTUnwrap(model.live)
            try click(panel, x: 51, y: 103)
            try click(panel, x: 84, y: 105)
            let stored = model.board.journal
            @MainActor func key(_ code: UInt16, _ text: String) throws {
                let e = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
                NSApp.sendEvent(e)
            }
            try click(panel, x: 36, y: 42, shift: true)
            try key(51, "\u{7f}")
            XCTAssertFalse(session.choosingEnd)
            XCTAssertNil(session.stillImage(on: panel.source))
            XCTAssertEqual(model.board.journal, stored)
            try click(panel, x: 34, y: 57)
            XCTAssertTrue(session.choosingEnd)
            guard session.choosingEnd else { return }
            let right = try XCTUnwrap(NSEvent.mouseEvent(with: .rightMouseDown, location: CGPoint(x: 36, y: 57),
                modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 6, clickCount: 1, pressure: 1))
            panel.sendEvent(right)
            XCTAssertFalse(session.choosingEnd)
            XCTAssertEqual(model.board.journal, stored)
            try click(panel, x: 41, y: 56)
            try key(53, "\u{1B}")
            XCTAssertFalse(panel.isVisible)
            XCTAssertNil(model.live)
            XCTAssertNil(session.lens)
            XCTAssertFalse(session.hasInk)
            XCTAssertEqual(model.board.journal, stored)
        }
    }

    func testAcrossDisplaysOrTwoClicksInPlaceNeverCommitOrReuseTheStart() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        let first = try LiveScreen(id: 2, frame: CGRect(x: 0, y: 0, width: 200, height: 150), scale: 1)
        let second = try LiveScreen(id: 4, frame: CGRect(x: 200, y: 0, width: 100, height: 75), scale: 2)
        let image = try Raster(width: 200, height: 150) { _ in }
        let start = CGPoint(x: 44, y: 55), other = CGPoint(x: 250, y: 50)
        for _ in 0..<2 {
            try session.press(at: start, on: first, raster: image)
            session.release(at: start)
        }
        XCTAssertNil(model.personal)
        XCTAssertFalse(session.dragging)
        try session.press(at: start, on: first, raster: image)
        session.release(at: start)
        session.drag(to: other)
        XCTAssertTrue(session.outside)
        try session.press(at: other, on: second, raster: image)
        session.release(at: other)
        XCTAssertFalse(session.dragging)
        XCTAssertNil(session.lens)
        XCTAssertNil(model.personal)
        try session.press(at: other, on: second, raster: image)
        let end = CGPoint(x: 254, y: 53)
        session.release(at: end)
        XCTAssertEqual(session.readout?.length, 5)
        XCTAssertEqual(session.readout?.reading.line.length, 10)
        XCTAssertEqual(session.ink(on: second).map(\.tag), ["A"])
    }

    func testStoppedMeterCanReviewTheLastSetButNeverFallsBackToAPracticeLine() async throws {
        let model = RulerModel(startOnDesktop: true)
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 11, frame: CGRect(x: 0, y: 0, width: 90, height: 60), scale: 2)
        let pixels = try Raster(width: 180, height: 120) { _ in }
        model.activateMeter(permission: .init(check: { true }, request: { false })) {
            session.isStarting = false
            model.live = session
        }
        XCTAssertFalse(model.hasDocument)
        XCTAssertNil(model.prepareSaveSelection())
        let start = CGPoint(x: 12, y: 21)
        let end = CGPoint(x: 44.5, y: 24)
        try session.press(at: start, on: screen, raster: pixels)
        session.release(at: start)
        try session.press(at: end, on: screen, raster: pixels)
        session.release(at: end)
        XCTAssertTrue(model.hasDocument)
        model.liveControl.finish()
        XCTAssertEqual(model.meter.screen, .stopped)
        XCTAssertFalse(session.hasInk)
        XCTAssertEqual(model.personal?.selected?.line.length, 65)
        model.showMeter(false)
        XCTAssertFalse(model.meter.compact)
        XCTAssertEqual(model.meter.screen, .workspace)
        XCTAssertTrue(model.board.current.raster === pixels)
        model.closeSet()
        XCTAssertNil(model.prepareSaveSelection())
        XCTAssertFalse(model.hasDocument)
        model.showStudy()
        XCTAssertEqual(model.board.current.kind, .practice)
        XCTAssertEqual(model.board.selected?.line.length, 32)
        model.resetStudy()
        XCTAssertEqual(model.board.journal.readings.count, 1)
    }

    func testDesktopLaunchAndFirstPersonalLineDoNotBuildThePracticeImage() async throws {
        let model = RulerModel(startOnDesktop: true)
        model.language = .simplifiedChinese
        model.activateMeter(permission: .init(check: { true }, request: { XCTFail(); return false })) {}
        let session = LiveMeasurement(model: model)
        model.live = session
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 110, height: 90), scale: 2)
        let raster = try Raster(width: 220, height: 180) { _ in }
        let a = CGPoint(x: 7, y: 12), b = CGPoint(x: 25.5, y: 13)
        try session.press(at: a, on: screen, raster: raster)
        session.release(at: a)
        session.drag(to: b)
        XCTAssertEqual(session.readout?.length, 18.5)
        try session.press(at: b, on: screen, raster: raster)
        session.release(at: b)
        XCTAssertEqual(model.board.selected?.line.length, 37)
        model.liveControl.finish()
        XCTAssertNil(model.loadedStudy)
        model.showStudy()
        XCTAssertTrue(model.board === model.loadedStudy)
        XCTAssertEqual(model.board.current.kind, .practice)
        XCTAssertEqual(model.personal?.selected?.line.length, 37)
    }

    func testReopeningAClosedMeterStartsCleanlyButActivatingOrOpeningAFileDoesNot() async throws {
        let model = RulerModel(startOnDesktop: true)
        let delegate = SaveLifecycle()
        delegate.model = model
        model.meter.screen = .stopped
        XCTAssertTrue(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: true))
        XCTAssertEqual(model.meter.screen, .stopped)
        XCTAssertTrue(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
        XCTAssertEqual(model.meter.screen, .opening)
        XCTAssertNil(model.loadedStudy)
        model.showStudy()
        XCTAssertTrue(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
        XCTAssertEqual(model.meter.screen, .workspace)
        model.forgetPersonal()
        model.isReading = true
        XCTAssertTrue(delegate.applicationShouldHandleReopen(NSApp, hasVisibleWindows: false))
        XCTAssertEqual(model.meter.screen, .stopped)
    }

    func testShiftAtEitherClickAddsAcrossAxesAndTheFirstRowStaysPinned() async throws {
        for scale: CGFloat in [1, 2] {
            let model = RulerModel(startOnDesktop: true)
            let session = LiveMeasurement(model: model)
            let screen = try LiveScreen(id: 12, frame: CGRect(x: 0, y: 0, width: 320, height: 240), scale: scale)
            let raster = try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { c in
                c.setFillColor(CGColor(gray: 1, alpha: 1))
                c.fill(CGRect(origin: .zero, size: screen.pixels))
                c.setFillColor(CGColor(gray: 0, alpha: 1))
                c.fill(CGRect(x: 40 * scale, y: 70 * scale, width: 26 * scale, height: 100 * scale))
                c.fill(CGRect(x: 120 * scale, y: 70 * scale, width: 100 * scale, height: 26 * scale + 1))
            }
            func click(_ x: CGFloat, _ y: CGFloat, _ flags: NSEvent.ModifierFlags = []) throws {
                let p = CGPoint(x: x, y: y)
                try session.press(at: p, on: screen, raster: raster, flags: flags)
                session.release(at: p, flags: flags)
            }
            try click(41, 125)
            try click(64, 121)
            XCTAssertEqual(session.readout?.length, 26)
            try click(50, 125)
            XCTAssertEqual(model.personal?.journal.fixedID, 1)
            try click(160, 68)
            XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A"])
            try click(155, 97, .shift)
            XCTAssertEqual(session.readout?.length, 26 + 1 / scale)
            XCTAssertEqual(session.readout?.comparison?.difference, 1 / scale)
            XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B"])
            try click(263, 110, .shift)
            try click(265, 78)
            XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B", "C"])
            XCTAssertEqual(session.readout?.comparison?.difference, 6)
            XCTAssertEqual(model.personal?.journal.fixedID, 1)
        }
    }

    func testSwitchingWindowsUpdatesOneBackdropWithoutLosingLinesOrCalibration() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        let screen = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 120, height: 180), scale: 2)
        for index in 0..<30 {
            let alternate = index % 2 != 0
            session.allowClicksThrough(true)
            session.allowClicksThrough(false)
            // Fresh allocation every time. The two views differ only at
            // the far corner, well outside the measurement and loupe.
            let frame = try Raster(width: 240, height: 360) { ctx in
                ctx.setFillColor(gray: 1, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 360))
                if alternate {
                    ctx.setFillColor(gray: 0, alpha: 1)
                    ctx.fill(CGRect(x: 239, y: 0, width: 1, height: 1))
                }
            }
            let start = CGPoint(x: 18, y: 12 + index * 5)
            let end = CGPoint(x: alternate ? 44.5 : 44, y: start.y)
            try session.press(at: start, on: screen, raster: frame, flags: .shift)
            session.release(at: start)
            try session.press(at: end, on: screen, raster: frame)
            session.release(at: end)
            if index == 0 { model.board.setReference(1) }
        }
        let board = model.board
        XCTAssertEqual(session.ink(on: screen).count, 30)
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        XCTAssertEqual(board.pictures.count, 1)
        XCTAssertEqual(model.usedBytes, 240 * 360 * 4)
        XCTAssertEqual(Set(board.journal.readings.map(\.source)), [board.currentID])
        XCTAssertEqual(board.current.raster.hex(at: CGPoint(x: 239, y: 359)), "#000000")
        board.undo()
        XCTAssertEqual(session.readout?.length, 26)
        board.redo()
        XCTAssertEqual(session.readout?.length, 26.5)
        let save = try XCTUnwrap(model.prepareSaveSelection())
        save.chooseGroup()
        let selection = try MeasurementSet(board, unit: .point, including: save.included, lines: save.selectedLines)
        let reopened = try MeasurementSet(data: selection.encode())
        XCTAssertEqual(reopened.pictures.count, 1)
        XCTAssertEqual(reopened.journal.readings.map(\.line.length), (0..<30).map { $0 % 2 == 0 ? 52 : 53 })
        XCTAssertEqual(reopened.journal.fixedID, 1)
    }

    func testUndoAcrossDisplaysRestoresThePreviousPictureEvenWithIdenticalPixels() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        let left = try LiveScreen(id: 10, frame: CGRect(x: -120, y: 0, width: 120, height: 90), scale: 2)
        let right = try LiveScreen(id: 11, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let image = try Raster(width: 240, height: 180) { _ in }
        try session.press(at: CGPoint(x: -90, y: 30), on: left, raster: image)
        session.release(at: CGPoint(x: -66, y: 30))
        let board = try XCTUnwrap(model.personal)
        let first = board.currentID
        try session.press(at: CGPoint(x: 20, y: 30), on: right, raster: image, flags: .shift)
        session.release(at: CGPoint(x: 46, y: 30))
        let second = board.currentID
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(session.readout?.comparison?.difference, 2)
        board.undo()
        XCTAssertEqual(board.currentID, first)
        XCTAssertEqual(board.selected?.source, first)
        XCTAssertEqual(session.ink(on: left).count, 1)
        XCTAssertTrue(session.ink(on: right).isEmpty)
        board.redo()
        XCTAssertEqual(board.currentID, second)
        XCTAssertEqual(board.selected?.source, second)
        XCTAssertEqual(session.readout?.comparison?.difference, 2)
    }
}
