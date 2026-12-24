import AppKit
import XCTest
@testable import Pica

@MainActor
final class LiveSampleTests: XCTestCase {
    func testTheStudyUsesItsOwnPixelsAndLeavesOpenPicturesOutOfTheComparison() async throws {
        let model = RulerModel()
        let other = Picture(name: "Untouched", raster: try Raster(width: 100, height: 40) { _ in },
                            kind: .file, calibration: Calibration(pixelsPerPoint: 1), scaleHint: "1×")
        XCTAssertTrue(model.accept(other))
        model.board.add(Segment(start: .zero, end: CGPoint(x: 12, y: 0)))
        model.board.setReference(1)
        let previous = model.board
        let journal = previous.journal
        let sample = model.practice.current
        let area = CGRect(origin: CGPoint(x: -888, y: -75), size: SpacingStudy.size)
        let grid = try LiveScreen(id: 77, frame: area, scale: 2)
        let live = LiveMeasurement(model: model)
        model.live = live
        live.useStudy(on: grid)
        live.isStarting = false
        XCTAssertTrue(model.isPractice)
        XCTAssertEqual(live.ink(on: grid).map(\.tag), ["A"])
        XCTAssertEqual(live.readout?.length, 16)
        XCTAssertNil(live.readout?.comparison)
        let y = area.maxY - 240
        let left = CGPoint(x: area.minX + 147, y: y)
        let right = CGPoint(x: area.minX + 164, y: y)
        live.hoverStudy(at: right, flags: [])
        XCTAssertTrue(live.lens?.raster === sample.raster)
        XCTAssertEqual(live.lens?.source.point.x, 329)
        try live.press(at: left, on: grid, raster: sample.raster, flags: .shift)
        live.release(at: right)
        XCTAssertEqual(live.ink(on: grid).map(\.tag), ["A", "B"])
        XCTAssertEqual(live.readout?.comparison?.difference, 0.5)
        XCTAssertEqual(live.readout?.length, 16.5)
        XCTAssertEqual(model.practice.pictures.count, 1)
        XCTAssertEqual(model.practice.current.id, sample.id)
        XCTAssertTrue(model.personal === previous)
        XCTAssertEqual(previous.journal, journal)
        model.language = .simplifiedChinese
        live.hoverStudy(at: right, flags: [])
        XCTAssertTrue(live.lens?.raster === model.practice.current.raster)
        XCTAssertEqual(live.readout?.length, 16.5)
        let options = try XCTUnwrap(model.prepareSaveSelection())
        XCTAssertNil(model.live)
        XCTAssertEqual(options.included, [sample.id])
        XCTAssertEqual(options.selectedLines, [1, 2])
        XCTAssertEqual(model.sets.map(\.id), [previous.id])
        XCTAssertEqual(previous.journal, journal)
    }

    func testPracticeHintsReflectOnlyTheCurrentGroup() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let live = LiveMeasurement(model: model)
        model.live = live
        let grid = try LiveScreen(id: 1, frame: CGRect(origin: .zero, size: SpacingStudy.size), scale: 2)
        live.useStudy(on: grid)
        live.isStarting = false
        XCTAssertTrue(live.studyHint.contains("lower divider"))
        XCTAssertFalse(live.studyHint.contains("Shift"))
        try live.press(at: CGPoint(x: 147, y: 140), on: grid, raster: model.practice.current.raster, flags: .shift)
        live.release(at: CGPoint(x: 164, y: 140))
        XCTAssertTrue(live.studyHint.contains("One pixel apart"))
        try live.press(at: CGPoint(x: 113, y: 190), on: grid, raster: model.practice.current.raster)
        live.release(at: CGPoint(x: 195, y: 190))
        XCTAssertTrue(live.studyHint.contains("One pixel apart"))
        model.board.undo()
        XCTAssertTrue(live.studyHint.contains("One pixel apart"))
        live.clearInk()
        XCTAssertFalse(live.studyHint.contains("One pixel apart"))
    }

    func testStudyAndMeterFitSmallLargeAndOffsetDisplays() async throws {
        for size in [CGSize(width: 1680, height: 1000), CGSize(width: 1100, height: 640),
                     CGSize(width: 1024, height: 690), CGSize(width: 800, height: 660)] {
            for scale: CGFloat in [1, 2] {
                let area = CGRect(origin: CGPoint(x: -size.width, y: 235), size: size)
                let pair = try StudyPlacement(in: area, meter: CGSize(width: 452, height: 240), backingScale: scale)
                XCTAssertTrue(area.contains(pair.meter))
                XCTAssertTrue(area.contains(pair.study))
                XCTAssertFalse(pair.meter.intersects(pair.study))
                XCTAssertEqual(pair.study.size.width * pair.scale, 1240)
                XCTAssertEqual(pair.study.size.height * pair.scale, 760)
                XCTAssertEqual(pair.study.origin.x.rounded(), pair.study.origin.x)
            }
        }
    }

    func testRealWindowCoversOnlyTheStudyAndReleasesClicksWhenFinished() async throws {
        guard let display = NSScreen.main else { throw XCTSkip("No window server") }
        let model = RulerModel()
        let meter = NSWindow(contentRect: CGRect(x: display.visibleFrame.minX + 44, y: display.visibleFrame.midY,
                                                 width: 452, height: 188),
                             styleMask: .titled, backing: .buffered, defer: false)
        meter.isReleasedWhenClosed = false
        model.mainWindow = meter
        meter.orderBack(nil)
        let origin = meter.frame
        defer { model.liveControl.finish(); meter.orderOut(nil); meter.close() }
        model.liveControl.tryStudy()
        for _ in 0..<100 {
            if model.live?.isStarting == false || model.notice != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let session = try XCTUnwrap(model.live, model.notice?.message ?? "")
        let screen = try XCTUnwrap(session.studyScreen)
        let panels = NSApp.windows.compactMap { $0 as? LivePanel }.filter(\.isVisible)
        XCTAssertEqual(panels.count, 1)
        let overlay = try XCTUnwrap(panels.first)
        XCTAssertEqual(overlay.frame, screen.frame)
        XCTAssertFalse(overlay.frame.intersects(meter.frame))
        XCTAssertNotEqual(overlay.frame, display.frame)
        XCTAssertTrue(model.sets.isEmpty)
        let zoom = 2 / screen.scale
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, flags: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.mouseEvent(with: type,
                location: CGPoint(x: x * zoom, y: (SpacingStudy.size.height - y) * zoom), modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1))
            overlay.sendEvent(event)
        }
        try mouse(.leftMouseDown, 147, 240, flags: .shift)
        try mouse(.leftMouseDragged, 164, 240)
        try mouse(.leftMouseUp, 164, 240)
        XCTAssertEqual(session.readout?.length, 16.5)
        XCTAssertEqual(session.readout?.comparison?.difference, 0.5)
        try mouse(.leftMouseDown, 152, 170)
        try mouse(.leftMouseUp, 152, 170)
        XCTAssertEqual(model.practice.journal.fixedID, 1)
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: overlay.windowNumber,
            context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53))
        NSApp.sendEvent(escape)
        XCTAssertNil(model.live)
        XCTAssertFalse(overlay.isVisible)
        XCTAssertTrue(overlay.ignoresMouseEvents)
        XCTAssertEqual(model.practice.visible.map { $0.line.length }, [32, 33])
        XCTAssertTrue(model.sets.isEmpty)
        XCTAssertEqual(meter.frame, origin)
    }
}
