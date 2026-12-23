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
}
