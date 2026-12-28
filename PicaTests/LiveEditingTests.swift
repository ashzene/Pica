import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Pica

@MainActor
final class LiveEditingTests: XCTestCase {
    func testSingleDiagonalShowsAcuteInclinationDuringDragAndAfterReleaseInEveryDirection() throws {
        let model = RulerModel()
        model.precision = 2
        model.trailingZeros = false
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        var ruler: LiveRuler { LiveRuler(session: set.session, screen: set.screen) }
        for x in [40, 120] {
            for y in [20, 80] {
                set.session.clearInk()
                let end = CGPoint(x: x, y: y)
                try set.session.press(at: CGPoint(x: 80, y: 50), on: set.screen, raster: set.raster)
                XCTAssertNil(ruler.angleMark)
                set.session.drag(to: end)
                let preview = try XCTUnwrap(ruler.angleMark)
                XCTAssertEqual(preview.vertex, CGPoint(x: 160, y: 100))
                XCTAssertEqual(model.angleText(preview), "≈36.87°")
                set.session.release(at: end)
                XCTAssertEqual(ruler.angleMark, preview)
                XCTAssertEqual(set.session.readout?.reading.line.length, 100)
            }
        }
    }

    func testContinuingAnOlderLineMarksItsActualCornerAndLeavesTheLengthReferenceAlone() throws {
        let model = RulerModel()
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        try set.drag(row: 0, width: 60)
        try set.drag(row: 2, width: 35)
        XCTAssertTrue(try set.session.continueLine(at: .end, of: 1) { _ in set.raster })
        let end = CGPoint(x: 80, y: 20)
        try set.session.press(at: end, on: set.screen, raster: set.raster)
        set.session.release(at: end)
        var angle: AngleMark? { LiveRuler(session: set.session, screen: set.screen).angleMark }
        XCTAssertEqual(angle?.degrees, 90)
        XCTAssertEqual(angle?.vertex, CGPoint(x: 160, y: 40))
        XCTAssertEqual(set.session.readout?.comparison?.reference, "B")
        model.board.setReference(2)
        XCTAssertNil(angle, "An explicit reference must not silently switch to a different line")
        model.board.setReference(1)
        XCTAssertEqual(angle?.degrees, 90)
    }

    func testCommandJUsesTheEndAndShowsInclinationUntilTheOtherLineIsPinned() throws {
        let model = RulerModel()
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        model.precision = 2
        model.trailingZeros = false
        var ruler: LiveRuler { LiveRuler(session: set.session, screen: set.screen) }
        try set.drag(row: 0, width: 60)
        XCTAssertNil(ruler.angleMark)
        XCTAssertTrue(try set.key(38, "j", .command, repeatKey: true))
        XCTAssertFalse(set.session.choosingEnd)
        XCTAssertTrue(try set.key(38, "j", .command))
        XCTAssertTrue(set.session.choosingEnd)
        // A second shortcut must leave the pending endpoint in place.
        XCTAssertTrue(try set.key(46, "m", .command))
        XCTAssertEqual(set.session.draft?.line.start, CGPoint(x: 160, y: 40))
        XCTAssertNil(ruler.angleMark, "A point has no direction yet")
        let end = CGPoint(x: 120, y: 50)
        set.session.drag(to: end, flags: .option)
        let preview = try XCTUnwrap(ruler.angleMark)
        XCTAssertEqual(preview.vertex, CGPoint(x: 160, y: 40))
        XCTAssertEqual(preview.degrees, 36.869897645844, accuracy: 1e-10)
        XCTAssertEqual(model.angleText(preview), "≈36.87°")
        XCTAssertEqual(set.tags, ["A"])
        try set.session.press(at: end, on: set.screen, raster: set.raster, flags: .option)
        set.session.release(at: end, flags: .option)
        XCTAssertEqual(ruler.angleMark, preview)
        XCTAssertEqual(set.session.readout?.comparison?.difference, -10)
        model.precision = 6
        model.selectUnit(.pixel)
        XCTAssertEqual(model.angleText(try XCTUnwrap(ruler.angleMark)), "≈36.869898°")
        model.board.undo()
        XCTAssertNil(ruler.angleMark)
        model.board.redo()
        XCTAssertEqual(ruler.angleMark, preview)
        model.board.setReference(1)
        XCTAssertEqual(model.angleText(try XCTUnwrap(ruler.angleMark)), "≈143.130102°")
        model.board.setReference(nil)
        XCTAssertEqual(ruler.angleMark, preview)
        set.session.clearInk()
        XCTAssertNil(ruler.angleMark)
    }

    func testCommandMStartsAtTheNewestVisibleMidpointEvenWhenHoveringTheReference() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        try set.drag(row: 0, width: 26)
        model.board.setReference(1)
        try set.drag(row: 1, width: 26.5)
        XCTAssertTrue(set.session.adjust(by: CGPoint(x: 0.25, y: -0.5), at: .zero))
        // At 2× the two measured points are (40, 80) and (93.25, 79.5).
        let midpoint = CGPoint(x: 66.625, y: 79.75)
        set.session.highlighted = 1
        model.snap = true
        XCTAssertTrue(try set.key(46, "m", .command))
        XCTAssertTrue(set.session.choosingEnd)
        XCTAssertEqual(set.session.draft?.line.start, midpoint)
        XCTAssertEqual(set.session.lens?.source.point, midpoint)
        XCTAssertEqual(set.tags, ["A", "B"])
        let point = CGPoint(x: 90, y: 20)
        set.session.drag(to: point, flags: .option)
        let preview = try XCTUnwrap(set.session.draft?.line)
        try set.session.press(at: point, on: set.screen, raster: set.raster, flags: .option)
        set.session.release(at: point, flags: .option)
        XCTAssertEqual(preview, Segment(start: midpoint, end: set.screen.source(point)))
        XCTAssertEqual(model.board.selected?.line, preview)
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        XCTAssertEqual(model.board.journal.fixedID, 1)
    }

    func testContinuingFollowsTheOriginalDisplayAndLeavesAnUncommittedFrameOutOfHistory() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        let other = try LiveScreen(id: 9, frame: CGRect(x: -320, y: -50, width: 320, height: 200), scale: 1)
        try set.drag(row: 0, width: 26)
        let start = CGPoint(x: -270, y: 60)
        let end = CGPoint(x: -310, y: 105)
        try set.session.press(at: start, on: other, raster: set.raster)
        set.session.release(at: end)
        let second = try XCTUnwrap(model.board.selected)
        let changed = try Raster(width: 320, height: 200) { $0.fill(CGRect(x: 1, y: 1, width: 10, height: 10)) }
        XCTAssertTrue(try set.session.continueLine(at: .end) { screen in
            XCTAssertEqual(screen, other)
            return changed
        })
        XCTAssertEqual(set.session.activeScreen, other)
        XCTAssertEqual(set.session.draft?.line.start, other.source(end))
        XCTAssertTrue(set.session.stillImage(on: other) === changed)
        XCTAssertTrue(try set.key(51, "\u{7f}"))
        XCTAssertTrue(model.board.picture(second.source)?.raster === set.raster)
        XCTAssertEqual(model.board.journal.readings.count, 2)
        set.session.hold(changed, on: other)
        XCTAssertTrue(try set.session.continueLine(at: .end) { _ in XCTFail("A held image must not be replaced"); return nil })
        try set.session.press(at: start, on: other, raster: set.raster)
        set.session.release(at: start)
        XCTAssertEqual(model.board.selected?.line, Segment(start: other.source(end), end: other.source(start)))
        XCTAssertTrue(model.board.picture(second.source)?.raster === changed)
        set.session.allowClicksThrough(true)
        XCTAssertFalse(try set.key(46, "m", .command))
        set.session.allowClicksThrough(false)
        for flags: NSEvent.ModifierFlags in [[.command, .shift], [.control, .option], [.command, .option]] {
            XCTAssertFalse(try set.key(46, "m", flags))
        }
        set.session.clearInk()
        XCTAssertTrue(try set.key(46, "m", .command))
        XCTAssertFalse(set.session.choosingEnd)
    }

    func testSaveOnlyThisGroupAfterEscapeOmitsOtherLinesAndDoesNotReviveHiddenReferences() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        model.board.setReference(1)
        set.session.clearInk()
        try set.drag(row: 1, width: 26.5)
        try set.drag(row: 2, width: 20, adding: true)
        model.liveControl.finish()
        let before = model.board.journal
        let selection = try XCTUnwrap(model.prepareSaveSelection())
        XCTAssertEqual(selection.selectedLines, [1, 2, 3])
        XCTAssertTrue(selection.canChooseGroup)
        selection.chooseGroup()
        XCTAssertEqual(selection.selectedLines, [2, 3])
        XCTAssertEqual(selection.included.count, 1)
        XCTAssertTrue(selection.message.contains(model.resolvedLanguage == .simplifiedChinese ? "未包含" : "excluded"))
        let snapshot = try MeasurementSet(model.board, unit: .point, including: selection.included,
                                          lines: selection.selectedLines)
        let reopened = try MeasurementSet(data: snapshot.encode())
        XCTAssertEqual(reopened.journal.readings.map(\.id), [2, 3])
        XCTAssertNil(reopened.journal.fixed)
        XCTAssertEqual(model.board.journal, before)
        XCTAssertFalse(SaveSelection(Board(reopened, title: "Copy")).canChooseGroup)
        // An unrelated new line can reuse the same ID after Undo.
        model.board.undo()
        model.board.add(Segment(start: .zero, end: CGPoint(x: 3, y: 3)))
        XCTAssertFalse(SaveSelection(model.board).canChooseGroup)
    }

    func testWindowOnlyGroupSaveAddsChangedScreenshotsAfterAnExplicitChoice() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        set.session.windowOnly = true
        try set.drag(row: 0, width: 26)
        set.session.clearInk()
        for (i, distance) in [26.5, 20.0].enumerated() {
            let frame = try Raster(width: 320, height: 200) { context in
                context.setFillColor(CGColor(gray: CGFloat(i), alpha: 1))
                context.fill(CGRect(x: 1, y: 1, width: 2, height: 2))
            }
            try set.session.press(at: CGPoint(x: 20, y: 30), on: set.screen, raster: frame, flags: i == 0 ? [] : .shift)
            set.session.release(at: CGPoint(x: 20 + distance, y: 30))
        }
        model.board.setReference(2)
        let selection = try XCTUnwrap(model.prepareSaveSelection())
        let pictures = selection.board.pictures
        XCTAssertEqual(pictures.count, 3)
        XCTAssertEqual(selection.included, [pictures[2].id])
        XCTAssertEqual(selection.selectedLines, [3])
        XCTAssertTrue(selection.canChooseGroup)
        selection.chooseGroup()
        XCTAssertEqual(selection.included, [pictures[1].id, pictures[2].id])
        XCTAssertEqual(selection.selectedLines, [2, 3])
        let snapshot = try MeasurementSet(model.board, unit: .point, including: selection.included,
                                          lines: selection.selectedLines)
        let reopened = try MeasurementSet(data: snapshot.encode())
        XCTAssertEqual(reopened.pictures.count, 2)
        XCTAssertEqual(reopened.journal.readings.map(\.id), [2, 3])
        XCTAssertEqual(reopened.journal.fixedID, 2)
        XCTAssertEqual(reopened.journal.readings.map { $0.line.length }, [53, 40])
        XCTAssertNil(model.pendingSave)
    }

    func testPracticeOffersRealLiveGesturesWithoutDesktopAccess() async throws {
        let action = "Try Live Measure on the Sample"
        XCTAssertNotEqual(AppText.chinese(action), AppText.english(action))
        let help = "Drag from the left edge to the lower divider."
        XCTAssertNotEqual(AppText.chinese(help), AppText.english(help))
    }

    func testGlobalCommandsLeaveNativeDialogsAndTheirUnderlyingSessionAlone() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        let dialog = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 8, height: 8),
                             styleMask: .titled, backing: .buffered, defer: false)
        dialog.isReleasedWhenClosed = false
        dialog.ignoresMouseEvents = true
        dialog.alphaValue = 0
        defer { dialog.close(); model.liveControl.finish() }
        let modal = NSApp.beginModalSession(for: dialog)
        defer { NSApp.endModalSession(modal) }
        XCTAssertTrue(NSApp.modalWindow === dialog)
        model.performShortcut(.live)
        if model.live != nil { model.performShortcut(.freeze) }
        XCTAssertTrue(model.live === set.session)
        XCTAssertEqual(set.tags, ["A"])
    }

    func testGlobalShortcutsHonorVoiceOverAndNeverBeginASecondSession() async throws {
        typealias Command = ScreenShortcut.Command
        XCTAssertEqual(Command.enabled(live: true, freeze: true, voiceOver: true), [])
        XCTAssertEqual(Command.enabled(live: false, freeze: false, voiceOver: false), [])
        XCTAssertEqual(Command.enabled(live: true, freeze: false, voiceOver: false), [.live])
        XCTAssertEqual(Command.enabled(live: false, freeze: true, voiceOver: false), [.freeze])
        XCTAssertEqual(Command.live.keyCode, UInt32(kVK_ANSI_L))
        XCTAssertEqual(Command.freeze.keyCode, UInt32(kVK_ANSI_F))

        let model = RulerModel()
        model.sheet = .newMeasurement
        model.performShortcut(.live)
        XCTAssertNil(model.live)
        XCTAssertEqual(model.sheet, .newMeasurement)
        model.sheet = nil
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        model.performShortcut(.live)
        XCTAssertTrue(model.live === set.session)
        XCTAssertTrue(set.session.passesClicks)
        model.performShortcut(.live)
        XCTAssertFalse(set.session.passesClicks)
        model.liveControl.finish()
        XCTAssertNil(model.live)
        XCTAssertEqual(model.board.selected?.line.length, 52)
        XCTAssertFalse(model.isCapturing)
        XCTAssertTrue(model.ready)
    }

    func testDisabledOptionShortcutsNeverFallThroughToPlainLoupeOrHold() async throws {
        let model = RulerModel()
        model.globalLiveShortcut = false
        model.globalShortcut = false
        let set = try Measurements(model)
        defer { model.liveControl.finish() }
        let original = model.liveLoupe
        XCTAssertFalse(try set.key(37, "l", .option))
        XCTAssertFalse(try set.key(3, "f", .option))
        XCTAssertEqual(model.liveLoupe, original)
        XCTAssertFalse(set.session.isHoldingImage)
        XCTAssertTrue(try set.key(37, "l", []))
        XCTAssertNotEqual(model.liveLoupe, original)
    }

    func testLiveShortcutMigratesThePreviousChoiceAndCanBeSetIndependently() async throws {
        let suite = "Pica.shortcuts." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        for (settings, expected) in [
            (["hotKey": false], false),
            (["hotKey": true], true),
            (["hotKey": false, "liveHotKey": true], true),
            (["hotKey": true, "liveHotKey": false], false)
        ] {
            defaults.set(settings, forKey: "RulerPreferences")
            let model = RulerModel(languageDefaults: defaults)
            model.start()
            model.lensPower = 24
            let saved = try XCTUnwrap(defaults.dictionary(forKey: "RulerPreferences"))
            XCTAssertEqual(saved["liveHotKey"] as? Bool, expected)
            XCTAssertEqual(saved["hotKey"] as? Bool, settings["hotKey"])
            XCTAssertFalse(model.shortcutRegistered)
            XCTAssertFalse(model.liveShortcutRegistered)
            XCTAssertEqual(model.globalLiveShortcut, expected)
            model.globalLiveShortcut.toggle()
            let reopened = RulerModel(languageDefaults: defaults)
            reopened.start()
            XCTAssertEqual(reopened.globalLiveShortcut, !expected)
            XCTAssertEqual(reopened.globalShortcut, settings["hotKey"])
        }
        let shortcuts = Dictionary(uniqueKeysWithValues: QuickGuide.keys)
        for key in ["⌥L", "⌥F"] {
            let description = try XCTUnwrap(shortcuts[key])
            XCTAssertNotEqual(AppText.chinese(description), AppText.english(description))
        }
        XCTAssertNil(shortcuts["⌃⌥L"])
        XCTAssertNil(shortcuts["⌃⌥M"])
    }

    func testNudgingOverAPinnedStrokeMovesThatStrokeWithoutMovingTheComparison() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        model.board.setReference(1)
        set.session.highlighted = 1
        XCTAssertEqual(set.session.readout?.comparison?.difference, 0.5)
        try set.key(124, "\u{F703}")
        XCTAssertEqual(set.session.adjustedLine?.tag, "A")
        XCTAssertEqual(model.board.journal.readings.map { $0.line.length }, [53, 53])
        XCTAssertEqual(model.board.journal.fixedID, 1)
        let b = model.board.journal.readings[1]
        XCTAssertEqual(set.session.value(for: b).comparison?.difference, 0)
        XCTAssertEqual(set.session.lens?.source.point, CGPoint(x: 93, y: 40))
        XCTAssertTrue(set.session.lens?.raster === set.raster)
        try set.drag(row: 2, width: 20, adding: true)
        XCTAssertNil(set.session.adjustedLine)
        XCTAssertEqual(set.session.readout?.comparison?.difference, -6.5)
    }

    func testLiveUnitReferenceAndDeleteCommandsRespectTheVisibleLines() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        try set.drag(row: 2, width: 20, adding: true)
        XCTAssertTrue(try set.key(32, "u"))
        XCTAssertEqual(set.session.readout?.length, 40)
        XCTAssertEqual(set.session.readout?.comparison?.difference, -13)
        set.session.highlighted = 1
        XCTAssertTrue(try set.key(15, "r"))
        XCTAssertEqual(set.session.readout?.comparison?.difference, -12)
        XCTAssertEqual(model.board.journal.fixed?.tag, "A")
        XCTAssertTrue(try set.key(15, "r"))
        XCTAssertNil(model.board.journal.fixed)
        XCTAssertTrue(try set.key(4, "h"))
        XCTAssertFalse(model.showLabels)
        set.session.highlighted = 2
        XCTAssertTrue(try set.key(51, "\u{7f}"))
        XCTAssertEqual(set.tags, ["A", "C"])
        XCTAssertEqual(set.session.readout?.comparison?.difference, -12)
        _ = try set.key(51, "\u{7f}", repeatKey: true)
        XCTAssertEqual(set.tags, ["A", "C"])
        model.board.undo()
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        XCTAssertTrue(try set.key(32, "u"))
        XCTAssertEqual(model.unit, .css)
        XCTAssertTrue(try set.key(32, "u"))
        XCTAssertEqual(model.unit, .point)
        set.session.clearInk()
        _ = try set.key(117, "\u{F728}")
        XCTAssertEqual(model.board.journal.readings.count, 3)
    }

    func testLiveArrowsEditTheShownLineOnItsOriginalPixelGridAndTabSwitchesEnds() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        let first = model.board.journal.readings[0]
        XCTAssertTrue(try set.key(123, "\u{F702}"))
        XCTAssertEqual(set.session.readout?.length, 26)
        XCTAssertEqual(set.session.readout?.comparison?.difference, 0)
        XCTAssertEqual(set.session.lens?.source.point, CGPoint(x: 92, y: 80))
        XCTAssertEqual(set.session.lens?.source.hasSnap, false)
        model.board.undo()
        XCTAssertEqual(set.session.readout?.length, 26.5)
        XCTAssertEqual(set.session.lens?.source.point, CGPoint(x: 93, y: 80))
        model.board.redo()
        XCTAssertTrue(try set.key(48, "\t"))
        XCTAssertEqual(set.session.lens?.source.point, CGPoint(x: 40, y: 80))
        model.arrowStep = .quarter
        XCTAssertTrue(try set.key(124, "\u{F703}", repeatKey: true))
        XCTAssertEqual(set.session.readout?.length, 25.875)
        XCTAssertEqual(set.session.lens?.source.point, CGPoint(x: 40.25, y: 80))
        XCTAssertTrue(try set.key(124, "\u{F703}", .option))
        XCTAssertEqual(set.session.readout?.length, 25.625)
        XCTAssertTrue(try set.key(123, "\u{F702}", .shift))
        XCTAssertEqual(set.session.readout?.length, 30.625)
        XCTAssertEqual(model.board.journal.readings[0], first)
        XCTAssertEqual(set.tags, ["A", "B"])
        set.session.clearInk()
        XCTAssertFalse(try set.key(123, "\u{F702}"))
        XCTAssertEqual(model.board.selected?.line.length, 61.25)
    }

    func testASnappedReleaseBesideAnOlderLineKeepsTheNewResultUntilThePointerMoves() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 28)
        model.snap = true
        let source = try Raster(width: 320, height: 200) { context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 320, height: 200))
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 40, y: 0, width: 53, height: 200))
        }
        let end = CGPoint(x: 48, y: 80)
        try set.session.press(at: CGPoint(x: 20, y: 80), on: set.screen, raster: source, flags: .shift)
        set.session.release(at: end)
        XCTAssertEqual(set.session.readout?.length, 26.5)
        XCTAssertEqual(set.session.line(at: end, on: set.screen)?.tag, "A")
        set.session.updateHighlight(at: end, on: set.screen)
        XCTAssertEqual(set.session.readout?.reading.tag, "B")
        XCTAssertEqual(set.session.readout?.comparison?.difference, -1.5)
        set.session.updateHighlight(at: CGPoint(x: 48, y: 81), on: set.screen, label: 1)
        XCTAssertEqual(set.session.actionLine?.tag, "B")
        set.session.updateHighlight(at: CGPoint(x: 70, y: 80), on: set.screen, label: 1)
        XCTAssertEqual(set.session.actionLine?.tag, "A")
        set.session.updateHighlight(at: end, on: set.screen)
        XCTAssertEqual(set.session.readout?.reading.tag, "A")
        try set.session.press(at: end, on: set.screen, raster: source)
        set.session.release(at: end)
        XCTAssertEqual(model.board.journal.fixed?.tag, "A")
    }

    func testUndoAfterReusingLineALeavesEachLineOnItsOriginalDisplay() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        XCTAssertTrue(set.session.removeVisibleLine(1))
        XCTAssertTrue(set.tags.isEmpty)

        let left = try LiveScreen(id: 8, frame: CGRect(x: -160, y: 0, width: 160, height: 100), scale: 1)
        let source = try Raster(width: 160, height: 100) { _ in }
        try set.session.press(at: CGPoint(x: -90, y: 50), on: left, raster: source)
        set.session.release(at: CGPoint(x: -70, y: 50))
        XCTAssertEqual(set.session.ink(on: left).first?.tag, "A")
        XCTAssertTrue(set.tags.isEmpty)
        model.board.undo()
        model.board.undo()
        XCTAssertEqual(set.tags, ["A"])
        XCTAssertTrue(set.session.ink(on: left).isEmpty)
        XCTAssertEqual(set.session.readout?.length, 26)
        model.board.redo()
        model.board.redo()
        XCTAssertTrue(set.tags.isEmpty)
        XCTAssertEqual(set.session.ink(on: left).first?.line.length, 20)
    }

    func testUndoAfterDeletingAllAndDrawingNewABPreservesBothSequences() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        XCTAssertEqual(set.tags, ["A", "B"])
        XCTAssertTrue(set.session.removeVisibleLine(2))
        XCTAssertTrue(set.session.removeVisibleLine(1))
        try set.drag(row: 2, width: 20)
        try set.drag(row: 3, width: 10)
        XCTAssertEqual(set.tags, ["A", "B"])
        for _ in 0..<4 { model.board.undo() }
        XCTAssertEqual(set.tags, ["A", "B"])
        XCTAssertEqual(set.session.readout?.comparison?.difference, 0.5)
        for _ in 0..<4 { model.board.redo() }
        XCTAssertEqual(set.tags, ["A", "B"])
        XCTAssertEqual(set.session.readout?.length, 10)
    }

    func testUndoAndRedoKeepAllUnmodifiedDragsAndReferenceVisible() async throws {
        let model = RulerModel()
        let set = try Measurements(model)
        try set.drag(row: 0, width: 26)
        try set.drag(row: 1, width: 26.5, adding: true)
        let a = CGPoint(x: 31, y: 80)
        try set.session.press(at: a, on: set.screen, raster: set.raster)
        set.session.release(at: a)
        try set.drag(row: 2, width: 20)
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        model.board.undo()
        XCTAssertEqual(set.tags, ["A", "B"])
        XCTAssertEqual(set.session.readout?.reading.tag, "B")
        XCTAssertEqual(set.session.readout?.comparison?.reference, "A")
        XCTAssertEqual(set.session.readout?.comparison?.difference, 0.5)
        model.board.redo()
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        model.board.undo()
        try set.drag(row: 3, width: 41, adding: true)
        XCTAssertEqual(set.tags, ["A", "B", "C"])
        XCTAssertEqual(set.session.readout?.comparison?.difference, 15)
        XCTAssertFalse(model.board.canRedo)
        set.session.clearInk()
        model.board.undo()
        XCTAssertTrue(set.tags.isEmpty)
        XCTAssertNil(set.session.readout)
    }
}

@MainActor
private struct Measurements {
    let session: LiveMeasurement
    let screen: LiveScreen
    let raster: Raster

    init(_ model: RulerModel) throws {
        model.snap = false
        session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        screen = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 160, height: 100), scale: 2)
        raster = try Raster(width: 320, height: 200) { _ in }
    }

    @discardableResult
    func key(_ code: UInt16, _ characters: String, _ flags: NSEvent.ModifierFlags = [], repeatKey: Bool = false) throws -> Bool {
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: characters,
            charactersIgnoringModifiers: characters, isARepeat: repeatKey, keyCode: code))
        return session.model.liveControl.handle(event)
    }

    var tags: [String] { session.ink(on: screen).map(\.tag) }

    func drag(row: Int, width: CGFloat, adding: Bool = false) throws {
        let y = CGFloat(80 - row * 20)
        try session.press(at: CGPoint(x: 20, y: y), on: screen, raster: raster, flags: adding ? .shift : [])
        let tip = CGPoint(x: 20 + width, y: y)
        session.drag(to: tip)
        session.release(at: tip)
    }
}
