import XCTest
@testable import Pica

final class MeasurementTests: XCTestCase {
    let retina = Calibration(pixelsPerPoint: 2)
    let ordinary = Calibration(pixelsPerPoint: 1)
    let first = UUID()
    let second = UUID()

    func testBoundaryToBoundary() {
        let line = Segment(start: .zero, end: CGPoint(x: 1, y: 0))
        XCTAssertEqual(line.length, 1)
        XCTAssertEqual(retina.convert(line.length, to: .point), 0.5)
        XCTAssertEqual(ordinary.convert(line.length, to: .point), 1)
        XCTAssertEqual(retina.convert(271 / 2, to: .point), 67.75)
    }

    func testDiagonalInAllDirections() {
        for dx in [-3, 3] {
            for dy in [-4, 4] {
                let line = Segment(start: CGPoint(x: 10, y: 10), end: CGPoint(x: 10 + dx, y: 10 + dy))
                XCTAssertEqual(line.length, 5)
                XCTAssertEqual(line.distance(to: line.midpoint), 0)
                XCTAssertEqual(line.midpoint.distance(to: line.start), 2.5)
                XCTAssertEqual(line.angle, atan2(CGFloat(dy), CGFloat(dx)) * 180 / .pi, accuracy: 1e-12)
            }
        }
    }

    func testViewportRoundTripsAcrossResizeAndZoom() {
        for width in [583, 1920, 3456, 5001] {
            for density: CGFloat in [1, 2, 3] {
                let size = CGSize(width: width, height: 1603)
                var view = Viewport.fitted(size, inside: CGRect(x: 19, y: 11, width: 753, height: 521), displayScale: density)
                let anchor = CGPoint(x: 311.5, y: 213.25)
                let pixel = view.source(anchor)
                view.zoom(to: 8.0, at: anchor)
                XCTAssertLessThan(pixel.distance(to: view.source(anchor)), 1e-10)
                for i in 0...100 {
                    let test = CGPoint(x: CGFloat(i) * size.width / 100, y: CGFloat(100 - i) * size.height / 100)
                    XCTAssertLessThan(test.distance(to: view.source(view.view(test))), 1e-10)
                }
            }
        }
    }

    func testWebUnitsAndZoom() {
        let s = Calibration(pixelsPerPoint: 2, browserZoom: 1.25, rootFont: 20)
        XCTAssertEqual(s.convert(100, to: .pixel), 100)
        XCTAssertEqual(s.convert(100, to: .point), 50)
        XCTAssertEqual(s.convert(100, to: .css), 40)
        XCTAssertEqual(s.convert(100, to: .rem), 2)
        XCTAssertEqual(s.convert(100, to: .pica), 2.5)
        var calibrated = retina
        XCTAssertTrue(calibrated.calibrate(pixels: 100, length: 40, unit: .css))
        XCTAssertEqual(calibrated.browserZoom, 1.25)
        XCTAssertEqual(calibrated.convert(100, to: .point), 50)
    }

    func testPhysicalUnitsNeedCalibration() throws {
        var s = retina
        XCTAssertNil(s.convert(120, to: .inch))
        XCTAssertFalse(s.calibrate(pixels: 120, length: 0, unit: .millimeter))
        XCTAssertFalse(s.calibrate(pixels: .infinity, length: 12, unit: .millimeter))
        XCTAssertTrue(s.calibrate(pixels: 254, length: 25.4, unit: .millimeter))
        XCTAssertEqual(try XCTUnwrap(s.convert(254, to: .inch)), 1, accuracy: 1e-10)
        XCTAssertEqual(try XCTUnwrap(s.convert(254, to: .centimeter)), 2.54, accuracy: 1e-10)
        XCTAssertEqual(try XCTUnwrap(s.convert(254, to: .millimeter)), 25.4, accuracy: 1e-10)
        XCTAssertEqual(s.convert(254, to: .point), 127)
    }

    func testSubtractAfterConversionAndBeforeRounding() throws {
        var j = Journal()
        let a = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)), source: first))
        let b = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 20, y: 0)), source: second))
        let c = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 41, y: 0)), source: first))
        let scale: (UUID) -> Calibration? = { $0 == self.first ? self.retina : self.ordinary }
        XCTAssertEqual(j.comparison(for: b, unit: .point, scale: scale)?.difference, 0)
        XCTAssertEqual(j.comparison(for: b, unit: .pixel, scale: scale)?.difference, -20)
        XCTAssertEqual(j.comparison(for: c, unit: .point, scale: scale)?.difference, 0.5)
        XCTAssertEqual(j.reference(for: c.id), b)
        XCTAssertNil(j.reference(for: a.id))
        j.useReference(a.id)
        XCTAssertEqual(j.reference(for: c.id), a)
        XCTAssertEqual(j.comparison(for: c, unit: .point, scale: scale)?.percentage, 2.5)
        XCTAssertNil(j.comparison(for: c, unit: .inch, scale: scale))
        j.useReference(c.id)
        XCTAssertNil(j.reference(for: c.id))
        XCTAssertEqual(j.comparison(for: a, unit: .point, scale: scale)?.difference, -0.5)
        j.remove([c.id])
        XCTAssertEqual(j.referenceForNext, b)
        XCTAssertNil(j.fixed)
        let diagonal = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 401, y: 402)), source: first))
        let comparison = try XCTUnwrap(j.comparison(for: diagonal, unit: .point, scale: scale))
        XCTAssertEqual(comparison.difference, hypot(401.0, 402.0) / 2 - 20, accuracy: 1e-10)
    }

    func testLookupAndComparisonWithHolesAfterDeletingLines() throws {
        var journal = Journal()
        let source = UUID()
        for i in 1...300 {
            let line = Segment(start: .zero, end: CGPoint(x: i, y: 0))
            XCTAssertEqual(journal.add(line, source: source)?.id, i)
        }
        let removed = Set((2...300).filter { $0.isMultiple(of: 3) || (151...224).contains($0) })
        journal.remove(removed)
        var last: Int?
        for id in 1...300 {
            if removed.contains(id) {
                XCTAssertNil(journal.reading(id))
                XCTAssertNil(journal.reference(for: id))
            } else {
                XCTAssertEqual(journal.reading(id)?.id, id)
                XCTAssertEqual(journal.reference(for: id)?.id, last)
                last = id
            }
        }
        XCTAssertEqual(journal.reference(for: 301)?.id, last)
        for id in [Int.min, -1, 0, 302, Int.max] {
            XCTAssertNil(journal.reading(id))
            XCTAssertNil(journal.reference(for: id))
        }
        journal.rename(226, name: "Inset")
        journal.revise(226, line: Segment(start: .zero, end: CGPoint(x: 26, y: 0)))
        XCTAssertEqual(journal.reading(226)?.name, "Inset")
        XCTAssertEqual(journal.reading(226)?.line.length, 26)
    }

    func testUndoAndInvalidEdits() throws {
        var j = Journal()
        var history = History()
        let empty = Segment(start: .zero, end: .zero)
        XCTAssertNil(j.add(empty, source: first))
        XCTAssertNil(j.add(Segment(start: .zero, end: CGPoint(x: CGFloat.nan, y: 0)), source: first))
        history.record(.lines(j))
        let a = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 10, y: 0)), source: first))
        j.revise(a.id, line: empty)
        XCTAssertEqual(j.selection, a)
        guard case .lines(let before) = history.undo(j) else { return XCTFail("Expected the previous lines") }
        XCTAssertNil(before.selection)
        guard case .lines(let after) = history.redo(before) else { return XCTFail("Expected the revised lines") }
        XCTAssertEqual(after.selection, a)
    }

    func testFormattingAndScaleHints() {
        XCTAssertEqual(Readout.number(67.75), "67.75")
        XCTAssertEqual(Readout.number(-0.5, signed: true), "−0.5")
        XCTAssertEqual(Readout.number(0, signed: true), "0")
        XCTAssertNotEqual(Readout.number(0.00001, signed: true), "0")
        XCTAssertEqual(Readout.tag(26), "Z")
        XCTAssertEqual(Readout.tag(27), "AA")
        XCTAssertEqual(ImportedImage.inferScale(name: "Pin@2x.png", dpi: 72).scale, 2)
        XCTAssertEqual(ImportedImage.inferScale(name: "Preview.PNG", dpi: 144.002).scale, 2)
        XCTAssertEqual(ImportedImage.inferScale(name: "Preview.PNG", dpi: 300).scale, 1)
        XCTAssertThrowsError(try Raster.checkSize(width: Int.max, height: 20))
    }

    func testDesignTargetKeepsSourceUnitAcrossDisplays() throws {
        var j = Journal()
        let target = try XCTUnwrap(TargetLength(20, unit: .point))
        j.useTarget(target)
        let a = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 41, y: 0)), source: first))
        let b = try XCTUnwrap(j.add(Segment(start: .zero, end: CGPoint(x: 21, y: 0)), source: second))
        let scale: (UUID) -> Calibration? = { $0 == self.first ? self.retina : self.ordinary }
        XCTAssertEqual(j.comparison(for: a, unit: .point, scale: scale)?.difference, 0.5)
        XCTAssertEqual(j.comparison(for: b, unit: .point, scale: scale)?.difference, 1)
        XCTAssertEqual(j.comparison(for: a, unit: .pixel, scale: scale)?.difference, 1)
        XCTAssertEqual(j.comparison(for: b, unit: .pixel, scale: scale)?.difference, 1)
        XCTAssertNil(j.referenceForNext)
        j.useReference(a.id)
        XCTAssertNil(j.target)
        XCTAssertEqual(j.comparison(for: b, unit: .point, scale: scale)?.difference, 0.5)
        j.useTarget(try XCTUnwrap(TargetLength(25.4, unit: .millimeter)))
        XCTAssertNil(j.fixedID)
        XCTAssertNil(j.comparison(for: a, unit: .pixel, scale: scale))
        XCTAssertNil(TargetLength(.nan, unit: .pixel))
        XCTAssertNil(TargetLength(0, unit: .point))
    }
}

extension MeasurementTests {
    func testOnlyFloatingPointNoiseIsIgnored() throws {
        XCTAssertEqual(Readout.delta(0.1 + 0.2, 0.3), 0)
        XCTAssertEqual(Readout.delta(CGFloat(26).nextDown, 26), 0)
        XCTAssertGreaterThan(Readout.delta(26.000000001, 26), 0)
        XCTAssertEqual(Readout.delta(26.5, 26), 0.5)
        var calibration = Calibration(pixelsPerPoint: 2)
        XCTAssertFalse(calibration.calibrate(pixels: 100, length: 1e-10, unit: .inch))
        XCTAssertNil(calibration.pixelsPerInch)
        XCTAssertTrue(calibration.calibrate(pixels: 100, length: 51.2, unit: .millimeter))
        let measured = try XCTUnwrap(calibration.convert(100, to: .millimeter))
        XCTAssertEqual(Readout.delta(measured, 51.2), 0)
    }

    func testNearestDesignTargetCannotAlterSourceMeasurements() throws {
        let target = try XCTUnwrap(TargetLength(26, unit: .point))
        XCTAssertEqual(target.title, "26 pt")
        var journal = Journal()
        journal.useTarget(target)
        for width: CGFloat in [51, 52, 53, 135.5] {
            let segment = Segment(start: .zero, end: CGPoint(x: 0, y: width))
            let reading = try XCTUnwrap(journal.add(segment, source: first))
            XCTAssertEqual(journal.comparison(for: reading, unit: .point) { _ in self.retina }?.difference, width / 2 - 26)
            XCTAssertEqual(journal.comparison(for: reading, unit: .pixel) { _ in self.retina }?.difference, width - 52)
            XCTAssertEqual(reading.line.length, width)
        }
    }
}
