import AppKit
import XCTest
@testable import Pica

@MainActor
final class DesktopGroupTests: XCTestCase {
    private func start(_ model: RulerModel) -> LiveMeasurement {
        model.meter.screen = .stopped
        model.snap = false
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        return live
    }

    private func sample(_ screen: LiveScreen, index: Int) throws -> Raster {
        try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { c in
            c.setFillColor(gray: 0.35, alpha: 1)
            c.fill(CGRect(origin: .zero, size: screen.pixels))
            c.setFillColor(gray: 1, alpha: 1)
            c.fill(CGRect(x: 20 + index, y: 33, width: 1, height: 13))
        }
    }

    private func line(_ live: LiveMeasurement, _ screen: LiveScreen, _ frame: Raster,
                      row: CGFloat, width: CGFloat) throws {
        try live.press(at: CGPoint(x: 30, y: row), on: screen, raster: frame)
        live.release(at: CGPoint(x: 30 + width, y: row))
    }

    func testEscapeStartsTheNextGroupAtAOnlyAfterACompleteNewLine() async throws {
        let model = RulerModel()
        let display = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 360, height: 250), scale: 2)
        let original = try sample(display, index: 0)
        let live = start(model)
        try line(live, display, original, row: 48, width: 26)
        try line(live, display, original, row: 130, width: 26.5)
        model.board.setReference(1)
        let id = model.board.id
        let first = model.board.journal
        model.liveControl.finish()
        XCTAssertEqual(model.board.lastLiveGroup, [1, 2])
        XCTAssertEqual(model.sets.count, 1)
        let canceled = start(model)
        let p = CGPoint(x: 80, y: 140)
        try canceled.press(at: p, on: display, raster: original)
        canceled.release(at: p)
        canceled.drag(to: CGPoint(x: 106, y: 142))
        XCTAssertEqual(canceled.readout?.reading.tag, "A")
        XCTAssertNil(canceled.readout?.comparison)
        model.liveControl.finish()
        XCTAssertEqual(model.sets.count, 1)
        XCTAssertEqual(model.board.id, id)
        XCTAssertEqual(model.board.journal, first)
        let next = start(model)
        try line(next, display, sample(display, index: 1), row: 85, width: 20)
        XCTAssertEqual(next.ink(on: display).map(\.tag), ["A"])
        XCTAssertNil(next.readout?.comparison)
        XCTAssertEqual(model.sets.count, 2)
        XCTAssertNotEqual(id, model.board.id)
        model.liveControl.finish()
        let saved = try XCTUnwrap(model.sets.first)
        model.language = .english
        XCTAssertEqual(model.sets.map(model.setSummary), ["Group 1 · 2 lines", "Group 2 · 1 line"])
        XCTAssertNil(saved.active, "Listing archived groups should not decompress their screens.")
        model.language = .simplifiedChinese
        XCTAssertEqual(model.sets.map(model.setSummary), ["第 1 组 · 2 条线", "第 2 组 · 1 条线"])
        XCTAssertEqual(model.reviewTitle, "回看 2 组测量")
        model.activate(saved)
        XCTAssertEqual(model.board.id, id)
        XCTAssertEqual(model.board.journal, first)
        XCTAssertTrue(model.board.current.raster.matches(original))
        XCTAssertEqual(model.board.lastLiveGroup, [1, 2])
        XCTAssertEqual(model.setSummary(.open(model.board)), "第 1 组 · 2 条线")
        model.board.undo()
        XCTAssertNil(model.board.journal.fixedID)
        model.board.redo()
        XCTAssertEqual(model.board.journal, first)
        XCTAssertTrue(try model.library.store.list().isEmpty)
    }

    func testDormantGroupsReleaseTheirRawFramesWithoutSavingAndRetainEveryEdit() async throws {
        let model = RulerModel(preferredLanguages: ["zh-Hans"])
        let display = try LiveScreen(id: 42, frame: CGRect(x: 0, y: 0, width: 480, height: 320), scale: 2)
        let size = 960 * 640 * 4
        var ids: [UUID] = []
        weak var firstRaster: Raster?
        for i in 0..<32 {
            let group = start(model)
            let pixels = try sample(display, index: i)
            if i == 0 { firstRaster = pixels }
            try line(group, display, pixels, row: 77, width: 26)
            try line(group, display, pixels, row: 124, width: 26 + CGFloat(i) / 2)
            model.selectUnit(i.isMultiple(of: 2) ? .point : .pixel)
            group.setPageZoom(percent: 125)
            model.board.select(2, end: .start)
            model.liveControl.finish()
            XCTAssertNil(model.notice)
            ids.append(model.board.id)
        }
        XCTAssertNil(firstRaster)
        XCTAssertEqual(model.usedBytes, size)
        XCTAssertEqual(Set(ids).count, 32)
        XCTAssertEqual(model.sets.count, 32)
        XCTAssertEqual(model.setName(model.board), "第 32 组")
        XCTAssertEqual(model.sets.map(model.setSummary), (1...32).map { "第 \($0) 组 · 2 条线" })
        XCTAssertEqual(model.sets.compactMap(\.active).count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: model.library.store.directory.path))
        for i in [0, 22, 11, 1, 31, 13] {
            let entry = try XCTUnwrap(model.sets.first { $0.id == ids[i] })
            model.activate(entry)
            let board = model.board
            XCTAssertEqual(board.id, ids[i])
            XCTAssertEqual(model.setName(board), "第 \(i + 1) 组")
            XCTAssertEqual(model.unit, i.isMultiple(of: 2) ? .point : .pixel)
            XCTAssertEqual(board.current.calibration.webScaleLabel, "125%")
            XCTAssertEqual(board.activeEnd, .start)
            XCTAssertEqual(board.selected?.line.length, CGFloat(52 + i))
            XCTAssertEqual(board.lastLiveGroup, [1, 2])
            XCTAssertTrue(try board.current.raster.matches(sample(display, index: i)))
            XCTAssertEqual(model.usedBytes, size)
            board.undo()
            XCTAssertEqual(board.current.calibration.webScaleLabel, "100%")
            board.redo()
            XCTAssertEqual(board.current.calibration.webScaleLabel, "125%")
        }
        model.board.nudge(dx: 1, dy: 0)
        let changed = model.board.journal
        model.activate(try XCTUnwrap(model.sets.first))
        model.closeSet()
        XCTAssertEqual(model.sets.count, 31)
        XCTAssertEqual(model.board.id, ids[13])
        XCTAssertEqual(model.board.journal, changed)
        XCTAssertEqual(model.usedBytes, size)
        model.forgetPersonal()
        XCTAssertTrue(model.sets.isEmpty)
        XCTAssertEqual(model.usedBytes, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: model.library.store.directory.path))
    }

    func testPackedPixelsAreLosslessOnOddWidthsTranslucentInkAndIncompressibleContent() async throws {
        for (width, height) in [(1, 1), (3, 5), (521, 515), (1201, 971)] {
            let source = try Raster(width: width, height: height) { context in
                guard let base = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
                var counter: UInt64 = 1099
                for i in stride(from: 0, to: width * height * 4, by: 4) {
                    counter = counter &* 6364136223846793005 &+ 1442695040888963407
                    let a = UInt8(truncatingIfNeeded: counter >> 32)
                    base[i] = min(a, UInt8(truncatingIfNeeded: counter >> 56))
                    base[i + 1] = min(a, UInt8(truncatingIfNeeded: counter >> 48))
                    base[i + 2] = min(a, UInt8(truncatingIfNeeded: counter >> 40))
                    base[i + 3] = a
                }
            }
            let packed = try Raster.Packed(source)
            XCTAssertLessThanOrEqual(packed.data.count, source.byteCount)
            let restored = try packed.unpack()
            XCTAssertTrue(restored.matches(source))
            let detached = try autoreleasepool { try Raster.Packed(restored).unpack().image }
            XCTAssertEqual(detached.width, width)
            XCTAssertEqual(detached.height, height)
            XCTAssertEqual(detached.dataProvider?.data as Data?, source.image.dataProvider?.data as Data?)
        }
    }
}
