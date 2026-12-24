import AppKit
import ImageIO
import XCTest
@testable import Pica

@MainActor
final class DesktopImageTests: XCTestCase {
    private func image(_ gray: CGFloat, on screen: LiveScreen) throws -> Raster {
        try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { c in
            c.setFillColor(gray: gray, alpha: 1)
            c.fill(CGRect(origin: .zero, size: screen.pixels))
            c.setFillColor(gray: 0, alpha: 1)
            c.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
    }

    func testExportUsesFreshPixelsAllCommittedLinesAndNativeDensityWithoutEndingMeasurement() async throws {
        for scale in [1.0, 2.0] {
            let model = RulerModel()
            model.snap = false
            let live = LiveMeasurement(model: model)
            live.isStarting = false
            model.live = live
            let screen = try LiveScreen(id: 42, frame: CGRect(x: -500, y: 50, width: 450, height: 300), scale: scale)
            let earlier = try image(0.1, on: screen)
            let now = try image(1, on: screen)
            XCTAssertFalse(model.canSaveScreen)
            for y in [80, 170, 260] {
                try live.press(at: CGPoint(x: -480, y: y), on: screen, raster: earlier)
                live.release(at: CGPoint(x: -370, y: y))
            }
            model.board.setReference(2)
            let before = model.board.journal
            let shot = try MarkedScreen(live, screen: screen, frame: now)
            XCTAssertTrue(model.canSaveScreen)
            let png = try shot.png()
            let src = try XCTUnwrap(CGImageSourceCreateWithData(png as CFData, nil))
            XCTAssertEqual(CGImageSourceGetType(src) as String?, "public.png")
            let decoded = try Raster(XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil)))
            XCTAssertEqual(decoded.size, screen.pixels)
            XCTAssertEqual(decoded.hex(at: CGPoint(x: 0, y: 300 * scale - 1)), "#000000")
            XCTAssertEqual(decoded.hex(at: CGPoint(x: 0, y: 0)), "#FFFFFF")
            XCTAssertEqual(decoded.hex(at: CGPoint(x: 449 * scale, y: 299 * scale)), "#FFFFFF")
            for y in [90.0, 180, 270] {
                let changes = (-2...2).filter {
                    decoded.hex(at: CGPoint(x: 50 * scale, y: y * scale + CGFloat($0))) != "#FFFFFF"
                }
                XCTAssertFalse(changes.isEmpty, "All three lines must be drawn in the correct row.")
            }
            XCTAssertTrue(model.live === live)
            XCTAssertEqual(model.board.journal, before)
            XCTAssertTrue(model.board.current.raster === earlier)
            let p = CGPoint(x: -220, y: 230)
            try live.press(at: p, on: screen, raster: earlier)
            live.release(at: p)
            XCTAssertFalse(model.canSaveScreen)
            XCTAssertThrowsError(try MarkedScreen(live, screen: screen, frame: now))
            XCTAssertTrue(live.cancelStartPoint())
            live.clearInk()
            XCTAssertFalse(model.canSaveScreen)
            XCTAssertThrowsError(try MarkedScreen(live, screen: screen, frame: earlier))
        }
    }

    func testHeldFrameWinsAndPointerOnAnUnmarkedScreenDoesNotExportItsPixels() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        model.snap = false
        let first = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 350, height: 245), scale: 2)
        let second = try LiveScreen(id: 2, frame: CGRect(x: -350, y: 0, width: 350, height: 245), scale: 1)
        let empty = CGPoint(x: -90, y: 60)
        XCTAssertNil(live.screenToSave(at: empty))
        let white = try image(1, on: first)
        let black = try image(0, on: first)
        try live.press(at: CGPoint(x: 50, y: 40), on: first, raster: white)
        live.release(at: CGPoint(x: 76, y: 40))
        XCTAssertEqual(live.screenToSave(at: empty), first)
        live.hold(black, on: first)
        let snapshot = try MarkedScreen(live, screen: first, frame: white)
        let src = try XCTUnwrap(CGImageSourceCreateWithData(snapshot.png() as CFData, nil))
        let decoded = try Raster(XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil)))
        XCTAssertEqual(decoded.hex(at: CGPoint(x: 100, y: 100)), "#000000")
        live.resumeImage()
        let other = try image(0.75, on: second)
        try live.press(at: empty, on: second, raster: other)
        live.release(at: CGPoint(x: -50, y: 60))
        XCTAssertEqual(live.screenToSave(at: empty), second)
        XCTAssertEqual(live.screenToSave(at: CGPoint(x: 100, y: 50)), first)
        XCTAssertEqual(live.screenToSave(at: CGPoint(x: -2000, y: 50)), second)
        XCTAssertThrowsError(try MarkedScreen(live, screen: first, frame: other))
    }

    func testSameSecondSavesNeverOverwriteAndFailureLeavesEveryLineAvailable() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        let screen = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 320, height: 150), scale: 2)
        let backdrop = try image(1, on: screen)
        try live.press(at: CGPoint(x: 50, y: 30), on: screen, raster: backdrop)
        live.release(at: CGPoint(x: 76, y: 30))
        let shot = try MarkedScreen(live, screen: screen, frame: backdrop)
        let store = model.library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(try store.list().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.directory.path))
        let first = try store.insert(shot, now: now)
        let second = try store.insert(shot, now: now)
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(try store.list().count, 2)
        let saved = try store.load(first)
        XCTAssertEqual(try saved.png(), try shot.png())
        XCTAssertEqual(saved.set.journal.readings.map(\.tag), ["A"])
        XCTAssertEqual(saved.set.pictures.count, 1)
        XCTAssertEqual(saved.set.pictures[0].raster.hex(at: .zero), "#FFFFFF")
        let thumbnail = try store.thumbnail(first)
        XCTAssertLessThanOrEqual(thumbnail.width, 420)
        XCTAssertGreaterThan(thumbnail.height, 0)
        try store.remove(first)
        XCTAssertEqual(try store.list(), [second])
        XCTAssertThrowsError(try store.load(first))
        let failure = RulerModel(libraryURL: store.directory.appendingPathComponent("file"))
        try Data([42]).write(to: failure.library.store.directory)
        failure.writeScreen(shot)
        let failed = await failure.pendingSave?.value
        XCTAssertEqual(failed, false)
        XCTAssertNil(failure.pendingSave)
        XCTAssertTrue(failure.library.items.isEmpty)
        XCTAssertEqual(try Data(contentsOf: failure.library.store.directory), Data([42]))
        XCTAssertTrue(model.canSaveScreen)
        XCTAssertTrue(model.live === live)
        model.writeScreen(shot)
        let success = await model.pendingSave?.value
        XCTAssertEqual(success, true)
        XCTAssertTrue(model.canSaveScreen)
        XCTAssertEqual(live.ink(on: screen).map(\.tag), ["A"])
        let savedItems = try store.list()
        XCTAssertEqual(savedItems.count, 2)
        XCTAssertEqual(Set(savedItems.map(\.id)).count, 2)
        let urls = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
        XCTAssertEqual(urls.count, 3)
        XCTAssertFalse(urls.contains { $0.lastPathComponent.hasPrefix(".") })
    }
}
