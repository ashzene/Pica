import AppKit
import XCTest
@testable import Pica

@MainActor
final class NavigationTests: XCTestCase {
    private func canvas(_ model: RulerModel, full: Bool = false) -> RulerCanvas {
        let view = RulerCanvas(model: model, backdrop: CanvasBackdrop(), fullScreen: full)
        if !full { model.workCanvas = view }
        view.frame = CGRect(x: 0, y: 0, width: 740, height: 490)
        view.refresh()
        return view
    }

    func testChoosingAnotherLineAfterCloseInspectionBringsItIntoView() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let first = try XCTUnwrap(model.board.journal.reading(1))
        let second = try XCTUnwrap(model.board.selected)
        let view = canvas(model)
        view.zoomToSelection()
        let zoomed = try XCTUnwrap(view.viewport)
        XCTAssertFalse(zoomed.bounds.contains(zoomed.view(first.line.midpoint)))
        model.board.select(first.id)
        view.refresh()
        let revealed = try XCTUnwrap(view.viewport)
        XCTAssertEqual(revealed.scale, zoomed.scale, accuracy: 1e-10)
        for point in [first.line.start, first.line.end] {
            XCTAssertTrue(revealed.bounds.insetBy(dx: 6, dy: 6).contains(revealed.view(point)))
        }
        XCTAssertEqual(model.board.journal.readings, [first,second])
        XCTAssertEqual(model.board.comparison(second, in: .point)?.difference, 0.5)
    }

    func testVisibleSelectionDoesNotPanAndLongLineRemainsEntirelyVisible() async throws {
        let model = RulerModel()
        model.showStudyDifference()
        let view = canvas(model)
        let fitted = try XCTUnwrap(view.viewport)
        model.board.select(1)
        view.refresh()
        XCTAssertEqual(view.viewport, fitted)
        view.zoomToSelection()
        let nearby = Segment(start: CGPoint(x: 300, y: 345), end: CGPoint(x: 315, y: 345))
        let old = view.viewport
        model.board.add(nearby)
        view.refresh()
        XCTAssertEqual(view.viewport, old)
        let diagonal = Segment(start: .zero, end: CGPoint(x: 1240, y: 760))
        model.board.add(diagonal)
        view.refresh()
        let v = try XCTUnwrap(view.viewport)
        for point in [diagonal.start, diagonal.end] {
            XCTAssertTrue(v.bounds.insetBy(dx: 6, dy: 6).contains(v.view(point)))
        }
        let full = canvas(model, full: true)
        let before = full.viewport
        model.board.select(1)
        full.refresh()
        XCTAssertEqual(full.viewport, before)
    }

    func testShiftZFitsAllLinesOnThisImageWithoutChangingTheirMeasurements() async throws {
        let model = RulerModel()
        let raster = try Raster(width: 1440, height: 900) { _ in }
        for name in ["First", "Second"] {
            XCTAssertTrue(model.accept(Picture(name: name, raster: raster, kind: .capture,
                                               calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Test")))
            if name == "First" {
                model.board.add(Segment(start: .zero, end: CGPoint(x: 1440, y: 900)))
            }
        }
        let board = model.board
        board.add(Segment(start: CGPoint(x: 32, y: 40), end: CGPoint(x: 84, y: 40)))
        board.add(Segment(start: CGPoint(x: 85, y: 122), end: CGPoint(x: 32, y: 122)))
        board.add(Segment(start: CGPoint(x: 11, y: 144), end: CGPoint(x: 11, y: 52)))
        board.setReference(2)
        board.select(3)
        let journal = board.journal
        let view = canvas(model)
        let fitted = try XCTUnwrap(view.viewport)
        func pressZ(_ flags: NSEvent.ModifierFlags) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 1, windowNumber: 0, context: nil, characters: "Z", charactersIgnoringModifiers: "Z",
                isARepeat: false, keyCode: 6))
            XCTAssertTrue(view.handleKey(event))
        }
        try pressZ([])
        let single = try XCTUnwrap(view.viewport)
        try pressZ(.shift)
        let group = try XCTUnwrap(view.viewport)
        XCTAssertGreaterThan(group.scale, fitted.scale * 2)
        XCTAssertLessThan(group.scale, single.scale)
        for item in board.visible {
            for p in [item.line.start, item.line.end] {
                XCTAssertTrue(group.bounds.insetBy(dx: 20, dy: 20).contains(group.view(p)))
            }
        }
        try pressZ(.shift)
        XCTAssertEqual(try XCTUnwrap(view.viewport).scale, group.scale, accuracy: 1e-8)
        XCTAssertEqual(board.journal, journal)
        XCTAssertEqual(board.comparison(try XCTUnwrap(board.selected), in: .point)?.difference, 0.5)
        view.fit()
        XCTAssertEqual(view.viewport, fitted)
    }
}
