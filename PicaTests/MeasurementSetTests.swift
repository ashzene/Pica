import AppKit
import XCTest
@testable import Pica

@MainActor
final class MeasurementSetTests: XCTestCase {
    private func fixture(_ name: String) throws -> Pica.Picture {
        // Every alpha value, including partially covered text-like edges.
        let image = try Raster(width: 256, height: 256) { context in
            let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
            for y in 0..<256 {
                for x in 0..<256 {
                    let start = 4 * (y * 256 + x)
                    bytes[start] = UInt8(min(y, x))
                    bytes[start + 1] = UInt8(abs(x * 3) % (y + 1))
                    bytes[start + 2] = UInt8(max(y - x, 0))
                    bytes[start + 3] = UInt8(y)
                }
            }
        }
        return Picture(name: name, raster: image, kind: .file,
                       calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Filename")
    }

    private func sample() throws -> Board {
        let first = try fixture("First.png")
        let second = try fixture("Second.png")
        let board = Board(first)
        board.add(Segment(start: CGPoint(x: 25, y: 80), end: CGPoint(x: 60.5, y: 44.75)), name: "Baseline")
        board.setReference(board.selected?.id)
        board.append(second)
        var calibration = Calibration(pixelsPerPoint: 1.5, rootFont: 17.5, pixelsPerInch: 201.125)
        calibration.webScale = .imagePixelsPerCSSPixel(2.31)
        board.updateScale(calibration)
        board.add(Segment(start: .zero, end: CGPoint(x: 100, y: 64)), name: "Removed")
        board.remove(2)
        board.add(Segment(start: CGPoint(x: 53.1, y: 33.375), end: CGPoint(x: 234.5, y: 200)), name: "Right")
        board.activeEnd = .start
        return board
    }

    private func all(_ board: Board) throws -> Data {
        try MeasurementSet(board, unit: .css, including: Set(board.pictures.map(\.id))).encode()
    }

    func testPreviewWithMatchingImageSizesNeverSelectsOrExportsOtherFrames() async throws {
        let board = try sample()
        let photos = board.pictures
        let journal = board.journal
        let choice = SaveSelection(board, text: .chinese)
        let selected = choice.selectedLines
        let baseline = try XCTUnwrap(journal.fixed)
        let line = try XCTUnwrap(journal.selection)
        XCTAssertEqual(photos[0].sizeLabel, photos[1].sizeLabel)
        let hidden = try XCTUnwrap(choice.preview(photos[0]))
        XCTAssertTrue(hidden.picture.raster === photos[0].raster)
        XCTAssertFalse(hidden.includesImage)
        XCTAssertEqual(hidden.lineTags, "A")
        XCTAssertTrue(hidden.includedLines.isEmpty)
        XCTAssertEqual(hidden.status(.chinese), "这张图像未选中。")
        let active = try XCTUnwrap(choice.preview(photos[1], focusing: line))
        XCTAssertTrue(active.picture.raster === photos[1].raster)
        XCTAssertEqual(active.lineTags, "C")
        XCTAssertEqual(active.focus?.id, line.id)
        XCTAssertEqual(active.includedLines, [line])
        XCTAssertEqual(active.status(.chinese), "线段 C 已选中，原图将完整保存。")
        XCTAssertNil(choice.preview(photos[1], focusing: baseline))
        XCTAssertNil(choice.preview(try fixture(photos[0].name)))
        XCTAssertEqual(board.journal, journal)
        XCTAssertEqual(choice.included, [photos[1].id])
        XCTAssertEqual(choice.selectedLines, selected)
        choice.chooseAll()
        choice.lines.remove(line.id)
        let deselected = try XCTUnwrap(choice.preview(photos[1], focusing: line))
        XCTAssertTrue(deselected.includesImage)
        XCTAssertEqual(deselected.focus?.id, line.id)
        XCTAssertTrue(deselected.includedLines.isEmpty)
        XCTAssertTrue(deselected.status(.english).contains("Line C is excluded"))
        let snapshot = try MeasurementSet(board, unit: .point, including: choice.included, lines: choice.selectedLines)
        let reopened = try MeasurementSet(data: snapshot.encode())
        XCTAssertEqual(reopened.journal.readings.map(\.id), [baseline.id])
        XCTAssertEqual(reopened.pictures.count, 2)
        XCTAssertEqual(board.journal, journal)
    }

    func testLosslessFilePreservesAlphaCoordinatesUnitAndReference() async throws {
        let original = try sample()
        let bytes = try all(original)
        let copy = try MeasurementSet(data: bytes)
        let board = Board(copy, title: "Reopened")
        XCTAssertEqual(board.pictures.map(\.name), ["First.png", "Second.png"])
        XCTAssertEqual(board.pictureIndex, 1)
        XCTAssertEqual(board.savedUnit, .css)
        XCTAssertEqual(board.activeEnd, .start)
        XCTAssertEqual(board.current.calibration, original.current.calibration)
        XCTAssertEqual(board.pictures.map(\.needsScaleCheck), [true, false])
        XCTAssertNotEqual(board.pictures[0].id, original.pictures[0].id)
        XCTAssertEqual(board.journal.fixedID, 1)
        XCTAssertEqual(board.journal.selectedID, 3)
        XCTAssertEqual(board.journal.nextID, 4)
        XCTAssertEqual(board.journal.readings.map(\.line), original.journal.readings.map(\.line))
        XCTAssertFalse(board.canUndo)
        XCTAssertFalse(board.canRedo)
        let before = try XCTUnwrap(original.selected)
        let after = try XCTUnwrap(board.selected)
        XCTAssertEqual(board.comparison(after, in: .css), original.comparison(before, in: .css))
        for (old, new) in zip(original.pictures, board.pictures) {
            let equal = old.raster.withPixels { a in
                new.raster.withPixels { b in
                    old.raster.size == new.raster.size && memcmp(a.bytes, b.bytes, old.raster.byteCount) == 0
                }
            }
            XCTAssertTrue(equal, "A saved pixel was altered.")
        }
    }

    func testSubsetLeavesOutPersonalImagesReferenceAndUndoHistory() async throws {
        let board = try sample()
        let selected = board.currentID
        let saved = try MeasurementSet(board, unit: .point, including: [selected]).encode()
        let document = try XCTUnwrap(PropertyListSerialization.propertyList(from: saved, format: nil) as? [String: Any])
        let files = try XCTUnwrap(document["images"] as? [[String: Any]])
        XCTAssertEqual(files.count, 1)
        XCTAssertEqual(files.first?["name"] as? String, "Second.png")
        XCTAssertNil(document["reference"])
        XCTAssertNil(document["history"])
        let copy = try MeasurementSet(data: saved)
        XCTAssertEqual(copy.journal.readings.map(\.name), ["Right"])
        XCTAssertEqual(copy.journal.selectedID, 3)
        XCTAssertNil(copy.journal.fixedID)
        XCTAssertEqual(board.journal.fixedID, 1)
        XCTAssertEqual(board.currentID, selected)
        XCTAssertThrowsError(try MeasurementSet(board, unit: .point, including: []))
        let other = try MeasurementSet(board, unit: .pixel, including: [board.pictures[0].id])
        XCTAssertEqual(other.journal.selectedID, 1)
        XCTAssertEqual(other.journal.fixedID, 1)
    }

    func testPrecisePairedTargetsAndSampleRoundTrip() async throws {
        let board = SpacingStudy.make()
        let goal = try XCTUnwrap(TargetLength(16.0000001, unit: .point, vertical: 21.9999999))
        board.setTarget(goal)
        let set = try MeasurementSet(data: all(board))
        XCTAssertEqual(set.journal.target, goal)
        let copy = Board(set, title: "Study")
        XCTAssertEqual(copy.current.raster.size, board.current.raster.size)
        XCTAssertEqual(copy.current.kind, .file)
        XCTAssertFalse(copy.current.needsScaleCheck)
        XCTAssertEqual(SpacingStudy.measure(1, on: copy.current.raster).length, 33)
    }

    func testExplicitImageAndLineSelectionsRoundTripIndependently() async throws {
        let source = try sample()
        source.show(source.pictures[0].id)
        source.add(Segment(start: .zero, end: CGPoint(x: 7, y: 9)), name: "Confidential draft")
        source.select(3, end: .start)
        let before = source.journal
        for imageMask in 1...3 {
            for mask in 0...7 {
                let ids = Set(source.pictures.enumerated().compactMap { i, picture in
                    imageMask & (1 << i) != 0 ? picture.id : nil
                })
                let kept = Set(before.readings.enumerated().compactMap { i, row in mask & (1 << i) != 0 ? row.id : nil })
                let candidate = try MeasurementSet(source, unit: .point, including: ids, lines: kept)
                let bytes = try candidate.encode()
                let file = try MeasurementSet(data: bytes)
                let expected = before.readings.filter { ids.contains($0.source) && kept.contains($0.id) }
                XCTAssertEqual(file.pictures.map(\.name), source.pictures.filter { ids.contains($0.id) }.map(\.name))
                XCTAssertEqual(file.journal.readings.map(\.id), expected.map(\.id))
                XCTAssertEqual(file.journal.readings.map(\.line), expected.map(\.line))
                XCTAssertEqual(file.journal.readings.map(\.name), expected.map(\.name))
                XCTAssertEqual(file.journal.fixedID, expected.first { $0.id == 1 }?.id)
                if expected.allSatisfy({ $0.id != 4 }) {
                    XCTAssertNil(bytes.range(of: Data("Confidential draft".utf8)))
                }
                if let item = file.journal.selection { XCTAssertEqual(item.source, file.currentID) }
                if file.journal.selection?.id == 3 { XCTAssertEqual(file.activeEnd, .start) }
                else { XCTAssertEqual(file.activeEnd, .end) }
                XCTAssertEqual(source.journal, before)
            }
        }
    }

    func testSavePanelSelectsOnlyTheCurrentImageUntilChanged() async throws {
        let board = try sample()
        board.add(Segment(start: .zero, end: CGPoint(x: 127.125, y: 207.5)), name: "Last")
        let selection = SaveSelection(board)
        XCTAssertFalse(selection.choosingLines)
        XCTAssertEqual(selection.selectedLines, [3,4])
        selection.choosingLines = true
        selection.chooseCurrent()
        XCTAssertEqual(selection.selectedLines, [4])
        selection.choosingLines = false
        selection.chooseAll()
        XCTAssertEqual(selection.selectedLines, [1,4])
        selection.choosingLines = true
        selection.chooseAll()
        XCTAssertEqual(selection.selectedLines, [1,3,4])
        selection.lines.remove(1)
        XCTAssertTrue(selection.message.contains("Reference A is excluded"))
        selection.included = [board.pictures[0].id]
        XCTAssertTrue(selection.selectedLines.isEmpty)
        XCTAssertFalse(selection.canChooseCurrent)
        selection.chooseCurrent()
        XCTAssertTrue(selection.selectedLines.isEmpty)
        selection.chooseAll()
        XCTAssertEqual(selection.selectedLines, [1])
        XCTAssertEqual(board.journal.readings.map(\.id), [1,3,4])
        let single = SaveSelection(SpacingStudy.make())
        XCTAssertTrue(single.choosingLines)
        XCTAssertEqual(single.selectedLines, [1])
    }

    func testMalformedFilesAndInsufficientBudgetLeaveOriginalUntouched() async throws {
        let board = try sample()
        let original = board.journal
        let data = try all(board)
        XCTAssertThrowsError(try MeasurementSet(data: Data()))
        XCTAssertThrowsError(try MeasurementSet(data: data.prefix(data.count - 1)))
        XCTAssertThrowsError(try MeasurementSet(data: data, remaining: board.bytes - 1))
        let raw = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        func corrupt(_ change: (inout [String: Any]) -> Void) throws -> Data {
            var file = raw
            change(&file)
            return try PropertyListSerialization.data(fromPropertyList: file, format: .binary, options: 0)
        }
        for (field, wrong) in [("version", 2), ("selection", 2), ("reference", 999), ("currentIndex", 0)] {
            let broken = try corrupt { $0[field] = wrong }
            XCTAssertThrowsError(try MeasurementSet(data: broken))
        }
        let badLine = try corrupt {
            var lines = $0["lines"] as! [[String: Any]]
            lines[0]["imageIndex"] = -1
            $0["lines"] = lines
        }
        let badImage = try corrupt {
            var images = $0["images"] as! [[String: Any]]
            images[0]["png"] = Data("oops".utf8)
            $0["images"] = images
        }
        XCTAssertThrowsError(try MeasurementSet(data: badLine))
        XCTAssertThrowsError(try MeasurementSet(data: badImage))
        XCTAssertEqual(board.journal, original)
    }

    func testSaveThenReopenDoesNotReplaceWorkOrChangeSnapshots() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Spacing.picaset")
        let model = RulerModel()
        let original = try sample()
        model.activate(original)
        model.selectUnit(.rem)
        let options = SaveSelection(original)
        XCTAssertEqual(options.included, [original.currentID])
        XCTAssertTrue(options.message.contains("Reference A is excluded"))
        let old = try XCTUnwrap(original.selected)
        model.saveMeasurementSet(to: url, including: Set(original.pictures.map(\.id)))
        original.nudge(dx: -1, dy: 0)
        for _ in 0..<500 where model.isSaving { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.isSaving)
        XCTAssertNil(model.notice)
        XCTAssertNotEqual(original.selected, old)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        model.selectUnit(.pixel)
        model.load(files: [url, url])
        for _ in 0..<500 where model.isReading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.isReading)
        XCTAssertNil(model.notice)
        XCTAssertEqual(model.unit, .rem)
        XCTAssertEqual(model.sets.map(\.title), ["Untitled", "Spacing", "Spacing 2"])
        XCTAssertEqual(model.usedBytes, 3 * original.bytes)
        XCTAssertEqual(model.board.selected?.line, old.line)
        XCTAssertNotEqual(model.board.selected?.source, old.source)
        model.closeSet()
        XCTAssertEqual(model.board.title, "Spacing")
        model.activate(original)
        XCTAssertEqual(model.unit, .pixel)
        XCTAssertEqual(model.board.selected?.line.start.x, old.line.start.x - 1)
        model.showStudy()
        XCTAssertTrue(model.isPractice)
        model.activate(original)
        XCTAssertEqual(model.unit, .pixel)
        model.forgetPersonal()
        XCTAssertEqual(model.usedBytes, 0)
        XCTAssertTrue(model.sets.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testQuitGuardWaitsOnlyForTheExplicitSaveAndKeepsFailedWork() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let before = model.board.journal
        let lifecycle = SaveLifecycle()
        lifecycle.model = model
        XCTAssertNil(model.pendingSave)
        XCTAssertEqual(lifecycle.applicationShouldTerminate(.shared), .terminateNow)

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let destination = folder.appendingPathComponent("Explicit.picaset")
        let images: Set = [model.board.currentID]
        model.saveMeasurementSet(to: destination, including: images, lines: [2])
        let failing = try XCTUnwrap(model.pendingSave)
        var quits = 0
        XCTAssertEqual(lifecycle.handleQuit { quits += 1 }, .terminateCancel)
        let firstAttempt = try XCTUnwrap(lifecycle.quitAfterSaving)
        let didSave = await failing.value
        await firstAttempt.value
        XCTAssertEqual(quits, 0)
        XCTAssertNil(lifecycle.quitAfterSaving)
        XCTAssertFalse(didSave)
        XCTAssertFalse(model.isSaving)
        XCTAssertNotNil(model.notice)
        XCTAssertEqual(model.board.journal, before)
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))

        model.notice = nil
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        model.saveMeasurementSet(to: destination, including: images, lines: [2])
        let writing = try XCTUnwrap(model.pendingSave)
        XCTAssertEqual(lifecycle.handleQuit { quits += 1 }, .terminateCancel)
        let retry = try XCTUnwrap(lifecycle.quitAfterSaving)
        XCTAssertEqual(lifecycle.handleQuit { quits += 5 }, .terminateCancel)
        XCTAssertEqual(lifecycle.quitAfterSaving, retry)
        let complete = await writing.value
        await retry.value
        XCTAssertEqual(quits, 1)
        XCTAssertNil(lifecycle.quitAfterSaving)
        XCTAssertTrue(complete)
        XCTAssertNil(model.pendingSave)
        XCTAssertEqual(lifecycle.applicationShouldTerminate(.shared), .terminateNow)
        let saved = try MeasurementSet(url: destination, remaining: Board.imageBudget)
        XCTAssertEqual(saved.journal.readings.map(\.id), [2])
        XCTAssertEqual(model.board.journal, before)
    }

    func testSaveNeverCommitsOrLosesAnUnfinishedGesture() async throws {
        let model = RulerModel()
        let canvas = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: false)
        let full = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: true)
        model.workCanvas = canvas
        model.fullCanvas = full
        let before = model.board.journal
        for view in [canvas, full] {
            model.inOverlay = view.fullScreen
            view.frame = CGRect(x: 0, y: 0, width: 800, height: 500)
            view.refresh()
            XCTAssertTrue(model.canRequestSave)
            XCTAssertEqual(model.ready, !view.fullScreen)
            view.beginLine(at: .midpoint)
            let start = try XCTUnwrap(view.anchor)
            XCTAssertNil(model.prepareSaveSelection())
            XCTAssertEqual(view.anchor, start)
            XCTAssertEqual(model.inOverlay, view.fullScreen)
            XCTAssertEqual(model.toastSymbol, "info.circle")
            XCTAssertTrue(view.cancelInteraction())
            let gap = try XCTUnwrap(view.viewport).view(CGPoint(x: 312, y: 480))
            view.setGapHeld(true, at: gap)
            XCTAssertEqual(view.gap?.line.length, 33)
            XCTAssertNil(model.prepareSaveSelection())
            XCTAssertTrue(view.gapHeld)
            XCTAssertEqual(model.inOverlay, view.fullScreen)
            view.setGapHeld(false)
            XCTAssertNil(model.pendingSave)
            XCTAssertEqual(model.board.journal, before)
        }
        model.inOverlay = false
        let options = try XCTUnwrap(model.prepareSaveSelection())
        XCTAssertEqual(options.selectedLines, [1])
        XCTAssertNil(model.pendingSave)
        model.isReading = true
        XCTAssertFalse(model.canRequestSave)
        XCTAssertNil(model.prepareSaveSelection())
    }

    func testFailedOpenRetainsTheActiveSet() async throws {
        let invalid = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".picaset")
        try Data("not a document".utf8).write(to: invalid)
        defer { try? FileManager.default.removeItem(at: invalid) }
        let model = RulerModel()
        let original = try sample()
        model.activate(original)
        let before = original.journal
        model.load(files: [invalid])
        for _ in 0..<500 where model.isReading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(model.notice)
        XCTAssertEqual(model.sets.count, 1)
        XCTAssertEqual(model.board.journal, before)
        XCTAssertTrue(model.board === original)
    }
}
