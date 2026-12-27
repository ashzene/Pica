import AppKit
import SwiftUI
import XCTest
@testable import Pica

@MainActor
final class LiveTests: XCTestCase {
    func testZoomUnderstandsEqualsShiftedPlusAndKeypadWithoutChangingTheAnswer() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let original = model.board.journal
        let view = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false, compact: true)
        let fullscreen = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: true)
        func key(_ symbol: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags = .command) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: symbol,
                charactersIgnoringModifiers: symbol, isARepeat: false, keyCode: code))
        }
        let keys = try [key("=", 24), key("+", 24, [.command, .shift]), key("+", 69, [.command, .numericPad])]
        for event in keys {
            model.meter.power = 4
            XCTAssertTrue(view.handleKey(event))
            XCTAssertEqual(model.meter.power, 6)
            XCTAssertTrue(try view.handleKey(key("-", 27)))
            XCTAssertEqual(model.meter.power, 4)
            model.lensPower = 12
            XCTAssertTrue(fullscreen.handleKey(event))
            XCTAssertEqual(model.lensPower, 16)
            XCTAssertTrue(try fullscreen.handleKey(key("-", 78, [.command, .numericPad])))
            XCTAssertEqual(model.lensPower, 12)
        }
        XCTAssertFalse(try view.handleKey(key("=", 24, [.command, .option])))
        XCTAssertEqual(model.board.journal, original)
    }

    func testEscapeReattachesKeyboardEditingToTheVisibleCanvas() async throws {
        let model = RulerModel()
        model.snap = false
        let window = NSWindow(contentRect: CGRect(x: 90, y: 100, width: 452, height: 188),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.contentView = NSHostingView(rootView: Workbench(model: model))
        window.orderBack(nil)
        defer { window.orderOut(nil); window.close() }
        for _ in 0..<100 {
            if model.workCanvas?.window === window { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        let original = try XCTUnwrap(model.workCanvas)
        XCTAssertTrue(original.window === window)
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        for _ in 0..<100 {
            if original.window == nil, model.canvas == nil { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        XCTAssertNil(original.window)
        XCTAssertNil(model.canvas)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 90, height: 90), scale: 2)
        let raster = try Raster(width: 180, height: 180) { _ in }
        try session.press(at: CGPoint(x: 25, y: 20), on: screen, raster: raster)
        session.release(at: CGPoint(x: 51, y: 20))
        model.liveControl.finish()
        for _ in 0..<100 {
            if let canvas = model.canvas, canvas.window === window, window.firstResponder === canvas { break }
            try await Task.sleep(for: .milliseconds(15))
        }
        let current = try XCTUnwrap(model.canvas)
        XCTAssertTrue(current.window === window)
        XCTAssertTrue(current === window.firstResponder)
        let arrow = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{F703}", charactersIgnoringModifiers: "\u{F703}", isARepeat: false, keyCode: 124))
        window.sendEvent(arrow)
        XCTAssertEqual(model.personal?.selected?.line.length, 53)
        XCTAssertNil(original.window)
        let store = model.library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        func saveKey(_ flags: NSEvent.ModifierFlags, repeatKey: Bool = false) throws -> NSEvent {
            try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: "s", charactersIgnoringModifiers: "s", isARepeat: repeatKey, keyCode: 1))
        }
        XCTAssertFalse(try current.performKeyEquivalent(with: saveKey([.command, .shift])))
        XCTAssertFalse(try current.performKeyEquivalent(with: saveKey([.command, .option])))
        XCTAssertTrue(try current.performKeyEquivalent(with: saveKey(.command, repeatKey: true)))
        XCTAssertNil(model.pendingSave)
        XCTAssertTrue(try window.performKeyEquivalent(with: saveKey(.command)))
        let result = await model.pendingSave?.value
        XCTAssertEqual(result, true)
        let item = try XCTUnwrap(store.list().first)
        XCTAssertEqual(try store.load(item).set.journal.readings.first?.line.length, 53)
    }

    func testCancelWhileWaitingForFirstFrameCannotReopenOrStopANewerSession() async throws {
        // Let the XCTest host finish its initial window and display notifications.
        try await Task.sleep(for: .milliseconds(300))
        let model = RulerModel()
        model.unit = .millimeter
        var continuation: CheckedContinuation<[LiveFeed], Never>?
        model.liveControl.start {
            await withCheckedContinuation { continuation = $0 }
        }
        for _ in 0..<50 where continuation == nil { await Task.yield() }
        let reply = try XCTUnwrap(continuation)
        var replied = false
        defer {
            if !replied { reply.resume(returning: []) }
            model.liveControl.finish()
        }
        let original = try XCTUnwrap(model.live)
        XCTAssertTrue(original.isStarting)
        XCTAssertEqual(model.unit, .point)
        model.liveControl.finish()
        XCTAssertEqual(model.unit, .millimeter)
        XCTAssertTrue(model.ready)
        model.liveControl.start {
            try await Task.sleep(for: .seconds(10))
            return []
        }
        let next = try XCTUnwrap(model.live)
        XCTAssertFalse(next === original)
        reply.resume(returning: [])
        replied = true
        try await Task.sleep(for: .milliseconds(20))
        XCTAssertTrue(next === model.live)
        XCTAssertNil(model.notice)
        model.liveControl.finish()
        model.liveControl.finish()
        XCTAssertTrue(model.ready)
        XCTAssertNil(model.live)
        XCTAssertTrue(model.sets.isEmpty)
        XCTAssertFalse(NSApp.windows.contains { $0 is LivePanel && $0.isVisible })
    }

    func testOneAndTwoTimesDisplaysCompareTheSamePointLengthWithIndependentGrids() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        model.live = session
        let left = try LiveScreen(id: 10, frame: CGRect(x: -200, y: 30, width: 200, height: 140), scale: 1)
        let right = try LiveScreen(id: 11, frame: CGRect(x: 0, y: 0, width: 240, height: 150), scale: 2)
        let one = try Raster(width: 200, height: 140) { _ in }
        let two = try Raster(width: 480, height: 300) { _ in }
        try session.press(at: CGPoint(x: -148, y: 42), on: left, raster: one)
        session.release(at: CGPoint(x: -122, y: 42))
        try session.press(at: CGPoint(x: 38, y: 90), on: right, raster: two, flags: .shift)
        session.drag(to: CGPoint(x: 64, y: 90))
        XCTAssertEqual(session.readout?.comparison?.difference, 0)
        session.release(at: CGPoint(x: 64.5, y: 90))
        XCTAssertEqual(session.ink(on: left).first?.line.length, 26)
        XCTAssertEqual(session.ink(on: right).first?.line.length, 53)
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        model.selectUnit(.pixel)
        XCTAssertEqual(session.readout?.comparison?.difference, 27)
        model.selectUnit(.point)
        model.precision = 0
        model.language = .simplifiedChinese
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        XCTAssertEqual(session.readout?.comparison?.reference, "A")
        let nearBorder = CGPoint(x: -16, y: 90)
        try session.press(at: nearBorder, on: left, raster: one, flags: .shift)
        session.release(at: CGPoint(x: 48, y: 90))
        XCTAssertEqual(model.personal?.journal.readings.count, 2)
        XCTAssertEqual(session.ink(on: right).count, 1)
        XCTAssertEqual(session.ink(on: left).count, 1)
        model.liveControl.finish()
        XCTAssertNil(model.live)
        XCTAssertEqual(model.personal?.pictures.count, 2)
    }

    func testAQueryClickCanDriftOnAThinLineWithoutErasingOtherMeasurements() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 5, frame: CGRect(x: 0, y: 0, width: 200, height: 120), scale: 2)
        let raster = try Raster(width: 400, height: 240) { _ in }
        for y in [30.0, 60.0] {
            try session.press(at: CGPoint(x: 30, y: y), on: screen, raster: raster, flags: .shift)
            session.release(at: CGPoint(x: 72, y: y))
        }
        let press = CGPoint(x: 50, y: 30)
        let release = CGPoint(x: 51, y: 31)
        try session.press(at: press, on: screen, raster: raster)
        session.drag(to: release)
        XCTAssertNil(session.draft)
        session.release(at: release)
        XCTAssertEqual(model.personal?.journal.fixedID, 1)
        XCTAssertEqual(session.ink(on: screen).count, 2)
        // Deliberate tiny measurements must still work on, and very close to, the line.
        try session.press(at: press, on: screen, raster: raster, flags: .shift)
        session.release(at: CGPoint(x: 50.5, y: 30))
        XCTAssertEqual(session.readout?.length, 0.5)
        try session.press(at: CGPoint(x: 50, y: 33), on: screen, raster: raster)
        session.release(at: CGPoint(x: 50.5, y: 33))
        XCTAssertEqual(session.readout?.length, 0.5)
        XCTAssertEqual(model.personal?.journal.readings.count, 4)
        XCTAssertEqual(session.ink(on: screen).count, 4)
    }

    func testLiveFaintEdgesMatchTheSavedRasterOnPaddedRowsInBothDirections() async throws {
        let width = 136, height = 104
        let bounds = CGRect(x: 0, y: -52, width: 68, height: 52)
        let screen = try LiveScreen(id: 1, frame: bounds, scale: 2)
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        for vertical in [true, false] {
            var storage: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                [kCVPixelBufferBytesPerRowAlignmentKey: 256] as CFDictionary, &storage), kCVReturnSuccess)
            let buffer = try XCTUnwrap(storage)
            let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
            XCTAssertGreaterThan(rowBytes, width * 4)
            CVPixelBufferLockBaseAddress(buffer, [])
            let data = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width {
                    let i = y * rowBytes + x * 4
                    data[i] = (vertical ? x >= 68 : y >= 52) ? 218 : 224
                    data[i + 1] = 224
                    data[i + 2] = 224
                    data[i + 3] = 255
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let frame = try LiveFrame(buffer, on: screen)
            let position = vertical ? CGPoint(x: 35.5, y: -26) : CGPoint(x: 34, y: -27.5)
            let saved = try frame.snapshot()
            let reference = session.resolve(screen.source(position), raster: saved, on: screen)
            XCTAssertEqual(reference.point, CGPoint(x: 68, y: 52))
            try session.hover(at: position, frame: frame)
            XCTAssertEqual(session.lens?.source, reference)
        }
    }

    func testHelpExplainsContinuousDrawingAndBothSaveCommandsInBothLanguages() async throws {
        let shortcuts = Dictionary(uniqueKeysWithValues: QuickGuide.keys)
        for key in ["⌥L", "⌥F", "⇧⌘L", "⇧⌘S", "⌘S", "Shift-drag", "Hold Z", "⌘+ / ⌘−", "Shift", "Space", "Esc"] {
            let description = try XCTUnwrap(shortcuts[key], key)
            XCTAssertNotEqual(AppText.chinese(description), AppText.english(description), key)
        }
        let temporary = "Hold Z for a closer look. Release to restore the zoom."
        XCTAssertNotEqual(AppText.chinese(temporary), AppText.english(temporary))
    }

    func testOpeningFromTheMenuBarAndAdjustingSettingsKeepsTheLiveGroupReachable() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        let screen = try LiveScreen(id: 2, frame: CGRect(x: 0, y: 0, width: 140, height: 100), scale: 2)
        let raster = try Raster(width: 280, height: 200) { _ in }
        try session.press(at: CGPoint(x: 16, y: 20), on: screen, raster: raster)
        session.release(at: CGPoint(x: 42, y: 20))
        func window<V: View>(_ content: V, size: CGSize) -> NSWindow {
            let result = NSWindow(contentRect: CGRect(origin: .zero, size: size),
                                  styleMask: .titled, backing: .buffered, defer: false)
            result.isReleasedWhenClosed = false
            result.contentView = NSHostingView(rootView: content)
            result.layoutIfNeeded()
            return result
        }
        let main = window(LiveMeter(model: model, live: session), size: MeterState.desktopSize)
        let settings = window(Preferences(model: model), size: CGSize(width: 470, height: 600))
        defer { settings.close(); main.close() }
        XCTAssertTrue(model.mainWindow === main)
        XCTAssertGreaterThan(settings.level.rawValue, LivePanel.meterLevel.rawValue)
        model.lensPower = 24
        XCTAssertEqual(model.live?.power, 24)
        XCTAssertEqual(model.live?.readout?.length, 26)
        model.liveControl.finish()
        XCTAssertEqual(settings.level, .normal)
        XCTAssertEqual(main.level, .floating)
    }

    func testChosenMagnificationAndFloatingPreferenceSurviveRelaunchWithoutCaptures() async throws {
        let suite = "LiveMeasureTests." + UUID().uuidString
        let preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let first = RulerModel(languageDefaults: preferences)
        first.start()
        let source = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let raster = try Raster(width: 240, height: 180) { _ in }
        let live = LiveMeasurement(model: first)
        first.live = live
        try live.press(at: CGPoint(x: 10, y: 15), on: source, raster: raster)
        live.release(at: CGPoint(x: 30, y: 15))
        first.meter.onTop = false
        XCTAssertFalse(first.liveLoupe)
        first.liveLoupe = true
        first.lensPower = 48
        first.stepMagnification(up: true)
        first.liveControl.finish()
        let second = RulerModel(languageDefaults: preferences)
        second.start()
        XCTAssertFalse(second.meter.onTop)
        XCTAssertEqual(second.lensPower, 64)
        XCTAssertTrue(second.liveLoupe)
        XCTAssertTrue(second.sets.isEmpty)
        XCTAssertNil(second.live)
        let stored = try XCTUnwrap(preferences.persistentDomain(forName: suite))
        XCTAssertEqual(Set(stored.keys), ["RulerPreferences"])
        let options = try XCTUnwrap(stored["RulerPreferences"] as? [String: Any])
        XCTAssertTrue(options.values.allSatisfy { $0 is NSNumber })
    }

    func testPointingToAnyLineShowsItsDifferenceAndClickingItsLabelToleratesHandTremor() async throws {
        let model = RulerModel()
        let screen = try LiveScreen(id: 4, frame: CGRect(x: 0, y: 0, width: 270, height: 180), scale: 2)
        let raster = try Raster(width: 540, height: 360) { _ in }
        let session = LiveMeasurement(model: model)
        for y in [40, 80, 120] {
            let h = CGFloat(y)
            try session.press(at: CGPoint(x: 24, y: h), on: screen, raster: raster, flags: .shift)
            session.release(at: CGPoint(x: 48 + h / 40, y: h))
        }
        // The user presses the large numeric tag instead of a narrow stroke.
        try session.press(at: CGPoint(x: 178, y: 40), on: screen, raster: raster, label: 1)
        session.release(at: CGPoint(x: 179, y: 41))
        XCTAssertEqual(model.personal?.journal.fixedID, 1)
        XCTAssertEqual(model.personal?.journal.readings.count, 3)
        session.highlighted = 2
        XCTAssertEqual(session.readout?.length, 26)
        XCTAssertEqual(session.readout?.comparison?.difference, 1)
        XCTAssertEqual(model.personal?.selected?.id, 3)
        session.highlighted = nil
        XCTAssertEqual(session.readout?.comparison?.difference, 2)
        let last = CGPoint(x: 32, y: 120)
        try session.press(at: last, on: screen, raster: raster)
        session.release(at: last)
        XCTAssertEqual(session.readout?.comparison?.reference, "C")
        XCTAssertEqual(session.readout?.comparison?.difference, -1)
        // A deliberate Shift-drag can still make a one-pixel line on a stroke.
        try session.press(at: last, on: screen, raster: raster, flags: [.option, .shift])
        session.release(at: CGPoint(x: 32.5, y: 120), flags: .option)
        XCTAssertEqual(model.personal?.selected?.line.length, 1)
    }

    func testFloatingMeterCanFollowAnotherAppAndRestoresTheOriginalWorkspace() async throws {
        let meter = MeterState()
        let window = NSWindow(contentRect: CGRect(x: 80, y: 140, width: 452, height: 188),
                              styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let original: NSWindow.CollectionBehavior = [.primary, .moveToActiveSpace, .fullScreenPrimary]
        window.collectionBehavior = original
        meter.present(in: window, restore: false)
        XCTAssertEqual(window.level, .floating)
        XCTAssertTrue(window.collectionBehavior.contains([.canJoinAllApplications, .canJoinAllSpaces, .fullScreenAuxiliary]))
        meter.onTop = false
        meter.present(in: window, restore: false)
        XCTAssertEqual(window.level, .normal)
        XCTAssertEqual(window.collectionBehavior, original)
        meter.onTop = true
        meter.present(in: window, restore: false)
        meter.compact = false
        meter.present(in: window, restore: false)
        XCTAssertEqual(window.level, .normal)
        XCTAssertEqual(window.collectionBehavior, original)
    }

    func testEditableSetIncludesAllLinesAndOnlyLatestDesktopImage() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        model.live = session
        session.isStarting = false
        XCTAssertFalse(model.canRequestSave)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        for index in 0...1 {
            let image = try Raster(width: 240, height: 180) { ctx in
                ctx.setFillColor(CGColor(gray: CGFloat(index), alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            try session.press(at: CGPoint(x: 20, y: 20), on: screen, raster: image, flags: .shift)
            XCTAssertFalse(model.canRequestSave)
            XCTAssertNil(model.prepareSaveSelection())
            session.release(at: CGPoint(x: 46 + CGFloat(index) / 2, y: 20))
        }
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        XCTAssertTrue(model.canRequestSave)
        let selection = try XCTUnwrap(model.prepareSaveSelection())
        XCTAssertNil(model.live)
        XCTAssertEqual(selection.board.pictures.count, 1)
        XCTAssertEqual(selection.selectedLines, [1, 2])
        XCTAssertEqual(selection.included.count, 1)
        XCTAssertNil(model.pendingSave)
        XCTAssertTrue(model.ready)
    }

    func testGapKeyUsesTheEdgesAndShiftStillAddsToTheGroup() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let image = try Raster(width: 240, height: 180) { ctx in
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 20, y: 0, width: 52, height: 180))
        }
        try session.press(at: CGPoint(x: 10, y: 20), on: screen, raster: image)
        session.release(at: CGPoint(x: 36, y: 20))
        session.gapHeld = true
        let middle = CGPoint(x: 23, y: 48)
        try session.press(at: middle, on: screen, raster: image, flags: .shift)
        XCTAssertEqual(session.readout?.length, 26)
        session.release(at: middle)
        session.gapHeld = false
        XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B"])
        XCTAssertEqual(session.readout?.comparison?.difference, 0)
        session.clearInk()
        XCTAssertTrue(session.ink(on: screen).isEmpty)
        XCTAssertEqual(model.personal?.journal.readings.count, 2)
    }

    func testMagnifierButtonsAndManualPowerStayInSyncWhileDragging() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 2, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let image = try Raster(width: 240, height: 180) { _ in }
        try session.press(at: CGPoint(x: 10, y: 14), on: screen, raster: image)
        session.drag(to: CGPoint(x: 37.5, y: 14))
        model.lensPower = 32
        model.stepMagnification(up: true)
        XCTAssertEqual(model.lensPower, 48)
        for _ in 1...8 { model.stepMagnification(up: true) }
        XCTAssertEqual(model.lensPower, 64)
        XCTAssertEqual(session.lens?.source.point, CGPoint(x: 75, y: 152))
        for _ in 1...12 { model.stepMagnification(up: false) }
        XCTAssertEqual(model.lensPower, 4)
        XCTAssertTrue(model.meter.onTop)
        XCTAssertEqual(session.readout?.length, 27.5)
        session.release(at: CGPoint(x: 37.5, y: 14))
        XCTAssertEqual(model.personal?.selected?.line.length, 55)
    }

    func testMovingPointerPreviewsActualBGRAIncludingPaddedRowsWithoutCreatingAPicture() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: -80, width: 180, height: 80), scale: 2)
        var target: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 360, 160, kCVPixelFormatType_32BGRA,
            [kCVPixelBufferBytesPerRowAlignmentKey: 128] as CFDictionary, &target)
        XCTAssertEqual(status, kCVReturnSuccess)
        let buffer = try XCTUnwrap(target)
        CVPixelBufferLockBaseAddress(buffer, [])
        let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
        let pitch = CVPixelBufferGetBytesPerRow(buffer)
        for y in 0..<160 {
            for x in 0..<360 {
                let i = y * pitch + x * 4
                bytes[i] = 0x36
                bytes[i + 1] = UInt8(y)
                bytes[i + 2] = x < 280 ? 0xFF : 0x00
                bytes[i + 3] = 255
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        let frame = try LiveFrame(buffer, on: screen)
        try session.hover(at: CGPoint(x: 10, y: -1.5), frame: frame)
        XCTAssertEqual(session.lens?.color, "#FF0336")
        try session.hover(at: CGPoint(x: 178, y: -74), frame: frame)
        XCTAssertEqual(session.lens?.color, "#009436")
        XCTAssertEqual(session.lens?.source.point, CGPoint(x: 356, y: 148))
        model.snap = true
        try session.hover(at: CGPoint(x: 141, y: -60), frame: frame)
        XCTAssertEqual(session.lens?.source.point, CGPoint(x: 280, y: 120))
        XCTAssertEqual(session.lens?.source.verticalEdge, true)
        XCTAssertTrue(model.sets.isEmpty)
        XCTAssertNil(session.readout)
        let original = try frame.snapshot()
        XCTAssertEqual(original.hex(at: CGPoint(x: 280, y: 120)), "#007836")
        XCTAssertEqual(original.hex(at: CGPoint(x: 279, y: 120)), "#FF7836")
        session.end()
        XCTAssertNil(session.lens)
    }

    func testALiveDragShowsTheSamePixelsAsItsLoupeUntilRelease() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        let screen = try LiveScreen(id: 3, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let second = try LiveScreen(id: 4, frame: CGRect(x: 120, y: 0, width: 120, height: 90), scale: 2)
        let image = try Raster(width: 240, height: 180) { _ in }
        XCTAssertNil(live.stillImage(on: screen))
        try live.press(at: CGPoint(x: 30, y: 42), on: screen, raster: image)
        live.drag(to: CGPoint(x: 60, y: 42))
        XCTAssertTrue(live.stillImage(on: screen) === image)
        XCTAssertTrue(live.stillImage(on: screen) === live.lens?.raster)
        XCTAssertNil(live.stillImage(on: second))
        XCTAssertFalse(live.canHoldImage)
        live.release(at: CGPoint(x: 60, y: 42))
        XCTAssertNil(live.stillImage(on: screen))
        XCTAssertTrue(model.personal?.current.raster === image)
        XCTAssertTrue(live.canHoldImage)
    }

    func testHoldingAChangingSourceFreezesOnlyItsDisplayAndKeepsOneImage() async throws {
        for isWindow in [true, false] {
            let model = RulerModel()
            let live = LiveMeasurement(model: model)
            live.isStarting = false
            model.live = live
            live.windowOnly = isWindow
            let screen = try LiveScreen(id: 6, frame: CGRect(x: 0, y: 0, width: 120, height: 90),
                                        scale: 2, isWindow: isWindow)
            let black = try Raster(width: 240, height: 180) { context in
                context.setFillColor(gray: 0, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
            }
            let white = try Raster(width: 240, height: 180) { context in
                context.setFillColor(gray: 1, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 240, height: 180))
            }
            live.hold(black, on: screen)
            XCTAssertTrue(live.isHoldingImage)
            XCTAssertTrue(live.stillImage(on: screen) === black)
            XCTAssertTrue(model.sets.isEmpty)
            var storage: CVPixelBuffer?
            XCTAssertEqual(CVPixelBufferCreate(nil, 240, 180, kCVPixelFormatType_32BGRA, nil, &storage), kCVReturnSuccess)
            let buffer = try XCTUnwrap(storage)
            CVPixelBufferLockBaseAddress(buffer, [])
            memset(CVPixelBufferGetBaseAddress(buffer), 255, CVPixelBufferGetBytesPerRow(buffer) * 180)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let changed = try LiveFrame(buffer, on: screen)
            try live.hover(at: CGPoint(x: 30, y: 20), frame: changed)
            XCTAssertEqual(live.lens?.color, "#000000")
            for n in 0..<4 {
                let y = CGFloat(20 + n * 13)
                try live.press(at: CGPoint(x: 30, y: y), on: screen, raster: white, flags: .shift)
                live.resumeImage()
                XCTAssertTrue(live.isHoldingImage)
                live.release(at: CGPoint(x: 55, y: y))
                XCTAssertTrue(model.personal?.current.raster === black)
            }
            XCTAssertEqual(model.personal?.pictures.count, 1)
            XCTAssertEqual(live.ink(on: screen).count, 4)
            live.resumeImage()
            XCTAssertFalse(live.isHoldingImage)
            try live.hover(at: CGPoint(x: 30, y: 20), frame: changed)
            XCTAssertEqual(live.lens?.color, "#FFFFFF")
            try live.press(at: CGPoint(x: 30, y: 80), on: screen, raster: white, flags: .shift)
            live.release(at: CGPoint(x: 56, y: 80))
            XCTAssertEqual(live.readout?.comparison?.difference, 1)
            XCTAssertEqual(model.personal?.pictures.count, isWindow ? 2 : 1)
            XCTAssertTrue(model.personal?.current.raster === white)
            live.hold(white, on: screen)
            live.end()
            XCTAssertNil(live.stillImage(on: screen))
            XCTAssertNil(live.lens)
        }
    }

    func testInvalidOrInterruptedDragNeverCreatesAClampedOrLateMeasurement() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 3, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let a = CGPoint(x: 30, y: 42)
        let b = CGPoint(x: 45, y: 42)
        let image = try Raster(width: 240, height: 180) { _ in }
        let other = try Raster(width: 120, height: 90) { _ in }
        XCTAssertThrowsError(try session.press(at: a, on: screen, raster: other))
        try session.press(at: a, on: screen, raster: image)
        session.release(at: CGPoint(x: -8, y: 40))
        XCTAssertTrue(model.sets.isEmpty)
        try session.press(at: a, on: screen, raster: image)
        session.release(at: b)
        try session.press(at: b, on: screen, raster: image, flags: .shift)
        session.drag(to: CGPoint(x: 45, y: 0))
        session.end()
        session.release(at: a)
        XCTAssertTrue(session.ink(on: screen).isEmpty)
        XCTAssertNil(session.readout)
        XCTAssertEqual(model.personal?.journal.readings.map(\.tag), ["A"])
        XCTAssertEqual(model.personal?.selected?.line.length, 30)
    }

    func testZoomAndShiftDoNotChangeTheSourceOrForceTheSecondLineOntoAnAxis() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 120, height: 90), scale: 2)
        let image = try Raster(width: 240, height: 180) { ctx in
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 20, y: 0, width: 53, height: 180))
        }
        let original = CGPoint(x: 11, y: 35)
        let tip = CGPoint(x: 35, y: 35)
        try session.press(at: original, on: screen, raster: image)
        session.drag(to: tip)
        XCTAssertEqual(session.readout?.length, 26.5)
        model.lensPower = 32
        session.release(at: tip)
        XCTAssertEqual(model.personal?.selected?.line.length, 53)
        let opposite = CGPoint(x: 35, y: 17)
        try session.press(at: original, on: screen, raster: image, flags: [.shift, .option])
        session.release(at: opposite, flags: .option)
        XCTAssertEqual(session.readout?.length, 30)
        XCTAssertEqual(session.readout?.comparison?.difference, 3.5)
        let last = CGPoint(x: 90, y: 80)
        try session.press(at: original, on: screen, raster: image)
        session.release(at: original)
        XCTAssertEqual(model.personal?.journal.readings.count, 2, "A click is never a zero or spurious snapped line")
        try session.press(at: last, on: screen, raster: image)
        session.release(at: CGPoint(x: 90, y: 62))
        XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B", "C"])
        XCTAssertEqual(model.personal?.journal.readings.count, 3)
    }

    func testShiftAddsLinesAndClickingAnyLineRecomputesAllDeltas() async throws {
        let model = RulerModel()
        model.snap = false
        let session = LiveMeasurement(model: model)
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 160, height: 100), scale: 2)
        let raster = try Raster(width: 320, height: 200) { _ in }
        for (row, length) in [26.0, 26.5, 25.0].enumerated() {
            let y = 80 - CGFloat(row * 20)
            try session.press(at: CGPoint(x: 20, y: y), on: screen, raster: raster, flags: row == 0 ? [] : .shift)
            let tip = CGPoint(x: 20 + length, y: y)
            session.drag(to: tip)
            let previous = session.readout?.comparison?.difference
            XCTAssertEqual(previous, [nil, 0.5, -1.5][row])
            session.release(at: tip)
            XCTAssertEqual(session.readout?.comparison?.difference, previous)
        }
        XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A", "B", "C"])
        XCTAssertEqual(model.personal?.pictures.count, 1)
        let a = CGPoint(x: 30, y: 80)
        try session.press(at: a, on: screen, raster: raster)
        session.release(at: a)
        XCTAssertEqual(model.personal?.journal.fixedID, 1)
        XCTAssertEqual(session.ink(on: screen).map { session.value(for: $0).comparison?.difference }, [nil, 0.5, -1])
        let b = CGPoint(x: 43, y: 60)
        try session.press(at: b, on: screen, raster: raster)
        session.release(at: b)
        XCTAssertEqual(session.ink(on: screen).map { session.value(for: $0).comparison?.difference }, [-0.5, nil, -1.5])
        try session.press(at: b, on: screen, raster: raster)
        session.release(at: b)
        XCTAssertNil(model.personal?.journal.fixedID)
        XCTAssertEqual(model.personal?.journal.readings.count, 3)
        XCTAssertEqual(session.readout?.comparison?.difference, -1.5)
    }

    func testDragOnLeftHandDisplayUsesTheActualPixelGridAndRecordsOnlyOnRelease() async throws {
        for scale: CGFloat in [1, 2] {
            let model = RulerModel()
            model.snap = false
            let session = LiveMeasurement(model: model)
            let screen = try LiveScreen(id: 17, frame: CGRect(x: -220, y: 80, width: 220, height: 160), scale: scale)
            let raster = try Raster(width: Int(220 * scale), height: Int(160 * scale)) { _ in }
            let start = CGPoint(x: -210, y: 215)
            let end = CGPoint(x: -184, y: 215)
            try session.press(at: start, on: screen, raster: raster)
            session.drag(to: end)
            XCTAssertEqual(session.readout?.length, 26)
            XCTAssertTrue(model.sets.isEmpty)
            session.release(at: end)
            session.release(at: end)
            XCTAssertEqual(model.personal?.journal.readings.count, 1)
            XCTAssertEqual(model.personal?.selected?.line.start, CGPoint(x: 10 * scale, y: 25 * scale))
            XCTAssertEqual(model.personal?.selected?.line.length, 26 * scale)
            XCTAssertEqual(session.ink(on: screen).map(\.tag), ["A"])
            XCTAssertEqual(session.readout?.length, 26)
        }
    }
}
