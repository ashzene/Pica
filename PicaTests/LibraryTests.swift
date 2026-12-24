import AppKit
import XCTest
@testable import Pica

@MainActor
final class LibraryTests: XCTestCase {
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
}
