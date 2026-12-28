import AppKit
import XCTest
@testable import Pica

@MainActor
final class LibraryTests: XCTestCase {
    func testOpeningLibraryFromTheBackgroundMeterPutsItAboveTheHitSurfaceUntilFocusChanges() async throws {
        let model = RulerModel()
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        let window = NSPanel(contentRect: CGRect(x: 60, y: 60, width: 90, height: 75),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.orderBack(nil)
        defer { model.liveControl.finish(); window.close() }
        model.library.window = window
        model.showLibrary()
        XCTAssertGreaterThan(window.level.rawValue, LivePanel.meterLevel.rawValue)
        XCTAssertFalse(live.passesClicks)
        model.library.leaveForeground()
        XCTAssertEqual(window.level, .normal)
        XCTAssertFalse(model.library.isKey)
    }

    func testAnUnwritableLibraryDoesNotLoseLinesOrClaimToHaveSaved() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let libraryURL = folder.appending(path: "Library")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = RulerModel(preferredLanguages: ["zh-Hans"], libraryURL: libraryURL)
        let current = try shot(on: model)
        let journal = model.board.journal
        let obstacle = Data("unrelated file".utf8)
        try obstacle.write(to: libraryURL)
        model.writeScreen(current)
        let failed = await model.pendingSave?.value
        XCTAssertEqual(failed, false)
        XCTAssertEqual(model.toastSymbol, "exclamationmark.triangle")
        XCTAssertFalse(model.isSaving)
        XCTAssertTrue(model.library.items.isEmpty)
        XCTAssertEqual(model.board.journal, journal)
        XCTAssertEqual(try Data(contentsOf: libraryURL), obstacle)
        try FileManager.default.removeItem(at: libraryURL)
        model.writeScreen(current)
        let retried = await model.pendingSave?.value
        XCTAssertEqual(retried, true)
        XCTAssertEqual(try model.library.store.list().count, 1)
        let reopened = try model.library.store.load(XCTUnwrap(model.library.selectedItem))
        XCTAssertEqual(try reopened.png(), try current.png())
    }

    func testFullDiskMessageSuggestsRetryAndDoesNotMentionTheWorkspaceBudget() {
        let disk = POSIXError(.ENOSPC)
        let wrapped = NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileWriteUnknown.rawValue,
                              userInfo: [NSUnderlyingErrorKey: disk])
        for error in [disk as Error, wrapped as Error, CocoaError(.fileWriteOutOfSpace)] {
            let message = AppText.chinese.libraryError(error)
            XCTAssertTrue(message.contains("磁盘空间不足"))
            XCTAssertTrue(message.contains("⌘S"))
            XCTAssertFalse(message.contains("384"))
            XCTAssertTrue(AppText.english.libraryError(error).contains("disk space"))
        }
    }

    private func shot(on model: RulerModel, offset: CGFloat = 0) throws -> MarkedScreen {
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        model.snap = false
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 318, height: 204), scale: 2)
        let frame = try Raster(width: 636, height: 408) { context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 636, height: 408))
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 7, height: 5))
        }
        for (x, y) in [(65.5, 158.0), (86, 106), (88.5, 28)] {
            try live.press(at: CGPoint(x: 40, y: y), on: screen, raster: frame)
            live.release(at: CGPoint(x: x + offset, y: y))
        }
        model.board.setReference(model.board.visible[0].id)
        let result = try MarkedScreen(live, screen: screen, frame: frame)
        model.liveControl.finish()
        return result
    }

    func testReopenCopyAndExportUseTheFullAnnotatedImageOnlyAfterExplicitSave() async throws {
        let first = RulerModel()
        let store = first.library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let shot = try shot(on: first)
        XCTAssertTrue(try store.list().isEmpty)
        first.writeScreen(shot)
        let success = await first.pendingSave?.value
        XCTAssertTrue(success == true)
        XCTAssertNil(first.library.preview, "A successful save must not open or decode the library.")
        let second = RulerModel(libraryURL: store.directory)
        let library = second.library
        XCTAssertTrue(library.items.isEmpty)
        try await library.reload()
        let item = try XCTUnwrap(library.selectedItem)
        XCTAssertEqual(item.lineCount, 3)
        XCTAssertEqual(item.dimensions, "636 × 408 px")
        XCTAssertNil(library.preview)
        try await library.loadSelection()
        let preview = try XCTUnwrap(library.preview)
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        try await preview.copy(to: clipboard)
        let bytes = try XCTUnwrap(clipboard.data(forType: .png))
        XCTAssertEqual(bytes, try shot.png())
        let copied = try XCTUnwrap(NSImage(pasteboard: clipboard))
        XCTAssertEqual(copied.representations.first?.pixelsWide, 636)
        XCTAssertEqual(copied.representations.first?.pixelsHigh, 408)
        let destination = store.directory.appending(path: "Export.png")
        try await preview.export(to: destination)
        XCTAssertEqual(try Data(contentsOf: destination), bytes)
        XCTAssertEqual(try store.list().count, 1)
        library.releasePreview()
        XCTAssertNil(library.preview)
        XCTAssertEqual(library.selection, item.id)
        XCTAssertNil(second.loadedStudy)
    }

    func testChangingSelectionCannotCopyTheOldScreenAndDeletingLeavesOtherItemsIntact() async throws {
        let model = RulerModel()
        let library = model.library
        let store = library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let a = try store.insert(shot(on: model), now: Date(timeIntervalSince1970: 1234))
        let b = try store.insert(shot(on: RulerModel(), offset: 8), now: Date(timeIntervalSince1970: 1235))
        try await library.reload()
        XCTAssertEqual(library.items, [b, a])
        XCTAssertEqual(library.selection, b.id)
        try await library.loadSelection()
        XCTAssertEqual(library.preview?.item, b)
        library.selection = a.id
        XCTAssertNil(library.preview)
        try await library.loadSelection()
        XCTAssertEqual(library.preview?.item, a)
        try await library.remove(a)
        XCTAssertNil(library.preview)
        XCTAssertEqual(library.selection, b.id)
        XCTAssertEqual(try store.list(), [b])
        XCTAssertEqual(try store.load(b).set.journal.readings.count, 3)
        try await library.remove(b)
        XCTAssertNil(library.selection)
        XCTAssertTrue(library.items.isEmpty)
        XCTAssertTrue(try store.list().isEmpty)
        XCTAssertEqual(model.board.journal.readings.count, 3)
    }

    func testAnEditableCopyHasItsOwnGeometryAndPinnedReference() async throws {
        let model = RulerModel()
        let library = model.library
        let store = library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let saved = try shot(on: model)
        let item = try store.insert(saved)
        try await library.reload()
        let before = model.board
        try await model.editLibraryItem(item)
        XCTAssertFalse(model.meter.compact)
        XCTAssertFalse(model.board === before)
        XCTAssertEqual(model.board.journal.fixedID, 1)
        XCTAssertEqual(model.board.visible.map(\.line.length), [51, 92, 97])
        XCTAssertEqual(model.board.current.calibration.pixelsPerPoint, 2)
        XCTAssertEqual(model.board.current.raster.hex(at: CGPoint(x: 96, y: 92)), "#FFFFFF")
        model.board.setReference(2)
        XCTAssertEqual(try store.load(item).set.journal.fixedID, 1)
        XCTAssertEqual(before.journal.fixedID, 1)
        XCTAssertEqual(try store.list(), [item])
    }

    func testLibraryCanSaveAndReopenACustomScaleAcceptedByTheEditor() async throws {
        let model = RulerModel()
        let store = model.library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let original = try shot(on: model)
        for density in ["0.01", "2", "20", "100"] {
            var editor = ScaleEntry(model.board.current.calibration, unit: .point)
            editor.density = density
            let scale = try XCTUnwrap(editor.base)
            model.applyCalibration(scale, confirmingPoints: true)
            XCTAssertTrue(model.canSaveReviewedScreen)
            let marked = try MarkedScreen(reviewing: model)
            let item = try store.insert(marked)
            XCTAssertTrue(try store.list().contains(item))
            let copy = try store.load(item)
            XCTAssertEqual(copy.scale, scale.pixelsPerPoint)
            XCTAssertEqual(copy.set.pictures.first?.calibration, scale)
            XCTAssertTrue(copy.source.matches(original.source))
            XCTAssertEqual(copy.set.journal.readings.map(\.line), original.set.journal.readings.map(\.line))
        }
    }

    func testSaveAfterEscapeAndEditingACopyKeepsBothOriginalsAndNeverRecaptures() async throws {
        let model = RulerModel()
        let library = model.library
        let store = library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        XCTAssertFalse(model.prefersLibrarySave)
        let original = try shot(on: model)
        XCTAssertTrue(model.prefersLibrarySave)
        XCTAssertTrue(try store.list().isEmpty)
        model.saveReviewedScreen()
        let saved = await model.pendingSave?.value
        XCTAssertEqual(saved, true)
        let first = try XCTUnwrap(library.selectedItem)
        XCTAssertEqual(try store.load(first).png(), try original.png())

        try await model.editLibraryItem(first)
        XCTAssertTrue(model.prefersLibrarySave)
        model.board.select(3, end: .end)
        model.board.nudge(dx: 0.5, dy: 0)
        model.board.setReference(2)
        model.saveReviewedScreen()
        let savedAgain = await model.pendingSave?.value
        XCTAssertEqual(savedAgain, true)
        let second = try XCTUnwrap(library.selectedItem)
        XCTAssertNotEqual(first.id, second.id)
        XCTAssertEqual(try store.list().count, 2)
        let changed = try store.load(second)
        XCTAssertEqual(changed.scale, 2)
        XCTAssertEqual(changed.set.journal.readings.map(\.line.length), [51, 92, 97.5])
        XCTAssertEqual(changed.set.journal.fixedID, 2)
        XCTAssertTrue(changed.source.matches(original.source))
        XCTAssertNotEqual(try changed.png(), try original.png())
        XCTAssertEqual(try store.load(first).png(), try original.png())
        model.restore(changed.set, title: "External")
        XCTAssertFalse(model.prefersLibrarySave, "Imported documents retain their file-based save command.")
        model.saveReviewedScreen()
        XCTAssertNil(model.pendingSave)
        XCTAssertEqual(try store.list().count, 2)
    }

    func testFinderOpenDuringLibraryDecodeIsDrainedAfterTheCopy() async throws {
        let model = RulerModel()
        let store = model.library.store
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let captured = try shot(on: model)
        let item = try store.insert(captured)
        try await model.library.reload()
        let file = store.directory.appending(path: "From Finder.picaset")
        try captured.set.encode().write(to: file)
        let request = Task { @MainActor in
            XCTAssertTrue(model.isReading)
            model.load(files: [file])
        }
        try await model.editLibraryItem(item)
        await request.value
        for _ in 0..<150 where model.isReading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.isReading)
        XCTAssertTrue(model.incoming.isEmpty)
        XCTAssertEqual(model.sets.count, 3)
        XCTAssertEqual(model.board.title, "From Finder")
        XCTAssertEqual(model.board.journal.readings.count, 3)
        XCTAssertNil(model.notice)
    }
}
