import XCTest
@testable import Pica

final class ScaleEntryTests: XCTestCase {
    func testRatioAndPercentAreEquivalentAndNeverChangePointScale() throws {
        let original = Calibration(pixelsPerPoint: 2, browserZoom: 1.25, rootFont: 18)
        var entry = ScaleEntry(original, unit: .css)
        XCTAssertEqual(entry.zoom, "125")
        entry.setRatio(true)
        XCTAssertEqual(entry.zoom, "2.5")
        XCTAssertEqual(entry.calibrated(with: nil)?.pixelsPerCSSPixel, original.pixelsPerCSSPixel)
        XCTAssertEqual(entry.calibrated(with: nil)?.webScale, .imagePixelsPerCSSPixel(2.5))
        entry.setRatio(false)
        XCTAssertEqual(entry.calibrated(with: nil), original)
        entry.known = "48"
        let result = try XCTUnwrap(entry.calibrated(with: 144))
        XCTAssertEqual(result.pixelsPerCSSPixel, 3)
        XCTAssertEqual(result.convert(144, to: .point), 72)
        XCTAssertEqual(result.convert(144, to: .css), 48)
        XCTAssertEqual(result.convert(144, to: .pica), 3)
    }

    func testPointCalibrationPreservesTheChosenWebInput() throws {
        for ratio in [true, false] {
            var entry = ScaleEntry(Calibration(pixelsPerPoint: 1, browserZoom: 1.25), unit: .point)
            entry.setRatio(ratio)
            entry.known = "20"
            let final = try XCTUnwrap(entry.calibrated(with: 40))
            XCTAssertEqual(final.pixelsPerPoint, 2)
            XCTAssertEqual(final.pixelsPerCSSPixel, ratio ? 1.25 : 2.5)
        }
    }

    func testReopeningScaleDoesNotTurnKnownCSSRatioIntoPageZoom() throws {
        let original = Calibration(pixelsPerPoint: 1)
        var first = ScaleEntry(original, unit: .css)
        first.known = "160"
        let known = try XCTUnwrap(first.calibrated(with: 400))
        XCTAssertEqual(known.webScale, .imagePixelsPerCSSPixel(2.5))
        var second = ScaleEntry(known, unit: .point)
        XCTAssertTrue(second.ratio)
        XCTAssertEqual(second.zoom, "2.5")
        second.density = "2"
        let verified = try XCTUnwrap(second.base)
        XCTAssertEqual(verified.convert(400, to: .point), 200)
        XCTAssertEqual(verified.convert(400, to: .css), 160)
        XCTAssertEqual(verified.convert(43, to: .css), 17.2)
        second.setRatio(false)
        XCTAssertEqual(second.zoom, "125")
        second.density = "1"
        XCTAssertEqual(second.base?.convert(400, to: .css), 320)
    }

    func testPhysicalLengthRequiresSoundInput() throws {
        var entry = ScaleEntry(Calibration(pixelsPerPoint: 2), unit: .millimeter)
        XCTAssertNil(entry.calibrated(with: 254)?.pixelsPerInch)
        entry.known = "25,4"
        let calibrated = try XCTUnwrap(entry.calibrated(with: 254))
        XCTAssertEqual(try XCTUnwrap(calibrated.pixelsPerInch), 254, accuracy: 1e-12)
        XCTAssertEqual(calibrated.pixelsPerPoint, 2)
        XCTAssertNil(entry.calibrated(with: nil))
        for text in ["-2", "0", "1.2.3", "NaN", "∞", "3e444", "1e-99"] {
            entry.known = text
            XCTAssertNil(entry.calibrated(with: 254))
        }
        entry.known = ""
        entry.density = "0"
        XCTAssertNil(entry.base)
    }
}
