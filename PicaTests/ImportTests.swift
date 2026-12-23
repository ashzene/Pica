import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import Pica

@MainActor final class ImportTests: XCTestCase {
    private func png(width: Int, height: Int) throws -> Data {
        let raster = try Raster(width: width, height: height) { context in
            context.setFillColor(CGColor(gray: 0.4, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return try XCTUnwrap(NSBitmapImageRep(cgImage: raster.image).representation(using: .png, properties: [:]))
    }

    private func finish(_ model: RulerModel) async throws {
        for _ in 0..<500 where model.isReading { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertFalse(model.isReading)
    }

    func testMultipleFilesAndSuccessiveFinderEventsPreserveOrderAndScale() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("Scale@2x.png")
        let second = directory.appendingPathComponent("Scale@1x.png")
        try png(width: 240, height: 120).write(to: first)
        try png(width: 120, height: 60).write(to: second)
        let model = RulerModel()
        model.load(files: [first, second])
        model.load(files: [first])
        try await finish(model)
        XCTAssertNil(model.notice)
        let board = try XCTUnwrap(model.personal)
        XCTAssertEqual(board.pictureIndex, 0)
        XCTAssertEqual(board.pictures.map(\.name), ["Scale@2x.png", "Scale@1x.png", "Scale@2x.png 2"])
        XCTAssertEqual(board.pictures.map(\.calibration.pixelsPerPoint), [2,1,2])
        board.moveImage(by: -1)
        XCTAssertEqual(board.pictureIndex, 0)
        board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)))
        board.toggleReference(1)
        board.moveImage(by: 1)
        XCTAssertNil(board.selected)
        board.add(Segment(start: .zero, end: CGPoint(x: 20, y: 0)))
        let b = try XCTUnwrap(board.selected)
        XCTAssertEqual(board.comparison(b, in: .point)?.difference, 0)
        XCTAssertEqual(board.comparison(b, in: .pixel)?.difference, -20)
        board.moveImage(by: 1)
        board.moveImage(by: 1)
        XCTAssertEqual(board.pictureIndex, 2)
        board.add(Segment(start: .zero, end: CGPoint(x: 41, y: 0)))
        XCTAssertEqual(board.comparison(try XCTUnwrap(board.selected), in: .point)?.difference, 0.5)
        board.moveImage(by: -1)
        XCTAssertEqual(board.selected, b)
    }

    func testBatchRespectsByteLimitAndRetainsOtherValidImages() async throws {
        let good = try png(width: 20, height: 24)
        let input: [ImageRequest] = [.clipboard(good), .clipboard(Data("bad image".utf8)),
                                     .clipboard(try png(width: 21, height: 24)), .clipboard(good)]
        let response = ImageBatch(input, remaining: 20*24*4*2)
        XCTAssertEqual(response.pictures.map(\.raster.width), [20,20])
        XCTAssertEqual(response.failures.count, 2)
        XCTAssertTrue(response.failures[1].contains("384 MB"))
        let model = RulerModel(preferredLanguages: ["en"])
        model.enqueue(input)
        try await finish(model)
        XCTAssertEqual(model.personal?.pictures.count, 3)
        XCTAssertEqual(model.notice?.title, "Opened 3 of 4 files")
        XCTAssertEqual(model.board.pictureIndex, 0)
    }

    func testPasteUsesOnlyTheChosenPasteboard() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.declareTypes([.png], owner: nil)
        XCTAssertTrue(pasteboard.setData(try png(width: 63, height: 15), forType: .png))
        let model = RulerModel()
        model.paste(pasteboard)
        try await finish(model)
        XCTAssertEqual(model.personal?.current.raster.size, CGSize(width: 63, height: 15))
        XCTAssertEqual(model.board.current.name, "Clipboard")
        XCTAssertTrue(model.board.current.needsScaleCheck)
        XCTAssertNil(model.notice)
    }
}

extension ImportTests {
    func testTIFFOrientationPreservesDimensionsAndCornerOrder() async throws {
        let r = try Raster(width: 40, height: 30) { c in
            for (i, color) in [NSColor.red, .green, .blue, .black].enumerated() {
                c.setFillColor(color.cgColor)
                c.fill(CGRect(x: i % 2 * 20, y: (1 - i / 2) * 15, width: 20, height: 15))
            }
        }
        func corners(_ image: Raster) -> [String] {
            let maxX = CGFloat(image.width - 1)
            let maxY = CGFloat(image.height - 1)
            return [CGPoint.zero, CGPoint(x: maxX, y: 0), CGPoint(x: 0, y: maxY),
                    CGPoint(x: maxX, y: maxY)].map { image.hex(at: $0) }
        }
        let expected = corners(r)
        let order = [[0, 1, 2, 3], [1, 0, 3, 2], [3, 2, 1, 0], [2, 3, 0, 1],
                     [0, 2, 1, 3], [2, 0, 3, 1], [3, 1, 2, 0], [1, 3, 0, 2]]
        for orientation in 1...8 {
            let data = NSMutableData()
            let out = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil))
            let metadata = [kCGImagePropertyOrientation: orientation] as CFDictionary
            CGImageDestinationAddImage(out, r.image, metadata)
            XCTAssertTrue(CGImageDestinationFinalize(out))
            let image = try ImportedImage.decode(data as Data, name: "Document.tiff").raster
            XCTAssertEqual(image.size, orientation < 5 ? r.size : CGSize(width: 30, height: 40))
            XCTAssertEqual(corners(image), order[orientation - 1].map { expected[$0] }, "Orientation \(orientation)")
        }
    }
}
