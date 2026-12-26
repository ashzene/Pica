import AppKit
import XCTest
@testable import Pica

@MainActor
final class OutlineTests: XCTestCase {
    private func window(_ box: CGRect, owner: Int = 71, layer: Int = 0, alpha: Double = 1) -> [String: Any] {
        [kCGWindowLayer as String: layer, kCGWindowBounds as String: box.dictionaryRepresentation,
         kCGWindowOwnerPID as String: owner, kCGWindowAlpha as String: alpha]
    }

    private func image(on screen: LiveScreen, _ draw: (CGContext) -> Void) throws -> Raster {
        try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { context in
            context.translateBy(x: 0, y: screen.pixels.height)
            context.scaleBy(x: screen.scale, y: -screen.scale)
            draw(context)
        }
    }

    func testCachedContourUsesCurrentSystemBlueAndStaysOnePointInside() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 3, frame: CGRect(x: 0, y: 0, width: 140, height: 110), scale: scale)
            let guides = WindowOutlines(screen: screen, localFrame: CGRect(x: 20, y: 10, width: 100, height: 90),
                                        radius: 17)
            // Reuse the same path when appearance changes without moving a window.
            for name: NSAppearance.Name in [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                             .accessibilityHighContrastDarkAqua, .aqua] {
                let appearance = try XCTUnwrap(NSAppearance(named: name))
                let output = try image(on: screen) { context in
                    appearance.performAsCurrentDrawingAppearance {
                        guides.draw(in: context)
                        context.setFillColor(NSColor.systemBlue.cgColor)
                        context.fill(CGRect(x: 60, y: 40, width: 5, height: 5))
                    }
                }
                let blue = output.hex(at: CGPoint(x: 62 * scale, y: 42 * scale))
                XCTAssertEqual(blue.count, 7, "Expect an opaque system swatch")
                let x = 20 * scale
                for offset in -1...Int(scale) {
                    let color = output.hex(at: CGPoint(x: x + CGFloat(offset), y: 45 * scale))
                    XCTAssertEqual(color, (0..<Int(scale)).contains(offset) ? blue : "Clear",
                                   "\(name.rawValue), \(scale)×, pixel \(offset)")
                }
            }
        }
    }

    func testNearbyHairlinesAndAdjacentStrokesKeepTheirOwnSourcePixelsInALoupeCrop() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 1, frame: CGRect(x: 200, y: -80, width: 370, height: 350), scale: scale)
            for background in [14, 244] {
                let raw = try Raster(width: 192, height: 192) { context in
                    func fill(_ rect: CGRect, _ tone: Int) {
                        let v = CGFloat(tone) / 255
                        context.setFillColor(CGColor(srgbRed: v, green: v, blue: v, alpha: 1))
                        context.fill(rect)
                    }
                    fill(CGRect(x: 0, y: 0, width: 192, height: 192), background)
                    for (x, delta) in [(94, 2), (95, 3), (99, 1)] {
                        fill(CGRect(x: x, y: 0, width: 1, height: 192), background + delta)
                    }
                    for y in [116, 119] {
                        fill(CGRect(x: 0, y: 191 - y, width: 192, height: 1), background - 2)
                    }
                }
                let lens = LiveLens(raster: raw, source: SnapResult(point: CGPoint(x: 212.25, y: 204.5)),
                                    local: SnapResult(point: CGPoint(x: 96.25, y: 96.5)), screen: screen)
                let result = try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
                func sample(_ x: Int, _ y: Int) -> String {
                    result.hex(at: CGPoint(x: x + 116, y: y + 108))
                }
                for x in [94, 95, 99] { XCTAssertNotEqual(sample(x, 90), "Clear") }
                XCTAssertNotEqual(sample(94, 90), sample(95, 90))
                for x in [93, 96, 97, 98, 100] { XCTAssertEqual(sample(x, 90), "Clear") }
                for y in [116, 119] { XCTAssertNotEqual(sample(83, y), "Clear") }
                for y in [115, 117, 118, 120] { XCTAssertEqual(sample(83, y), "Clear") }
                XCTAssertEqual(sample(94, 1), "Clear")
                XCTAssertEqual(sample(12, 119), "Clear")
            }
        }
    }

    func testOnlyExposedPerimetersAreDrawnWithoutInventingDisplaySeams() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 2, frame: CGRect(x: -400, y: 100, width: 400, height: 300), scale: scale)
            // The secondary display starts 500 points below the main display's top.
            let rows = [
                window(CGRect(x: -390, y: 511, width: 375, height: 260), owner: 17),
                window(CGRect(x: -385, y: 523, width: 375, height: 205), alpha: 0),
                window(CGRect(x: -250, y: 550, width: 200, height: 140), layer: 25),
                window(CGRect(x: -360, y: 610, width: 205, height: 145)),
                window(CGRect(x: -450, y: 530, width: 120, height: 100))
            ]
            let guides = WindowOutlines(screen: screen, top: 900, windows: rows, excluding: 17)
            let result = try image(on: screen) { guides.draw(in: $0) }
            func marked(_ x: CGFloat, _ y: CGFloat) -> Bool {
                result.hex(at: CGPoint(x: x * scale, y: y * scale)) != "Clear"
            }
            XCTAssertTrue(marked(150, 120))
            XCTAssertTrue(marked(96, 110))
            XCTAssertFalse(marked(209, 110), "A rear edge must stop at the popup")
            XCTAssertTrue(marked(40, 185))
            XCTAssertFalse(marked(39.5, 185), "The outline must not spill outside the real window.")
            XCTAssertFalse(marked(41, 185), "One quiet outline should leave the inner edge clear.")
            XCTAssertTrue(marked(20, 30))
            XCTAssertFalse(marked(0, 65), "No border where a window crosses displays")
            XCTAssertFalse(marked(10, 100), "Skip Pica itself")
            XCTAssertFalse(marked(15, 180), "Skip transparent overlays")
            XCTAssertFalse(marked(265, 100), "The helper must leave the interior clear")
        }
    }

    func testOnePointRetinaRimsHaveSeparateTintsWithNoFalseThirdLineOrFilledGap() async throws {
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 100, height: 90), scale: 2)
        let raw = try image(on: screen) { c in
            for (x, width, tone) in [(0, 100, 240), (43, 1, 237), (44, 1, 239), (50, 1, 237), (52, 1, 237)] {
                let gray = CGFloat(tone) / 255
                c.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
                c.fill(CGRect(x: x, y: 0, width: width, height: 90))
            }
        }
        let hit = SnapResult(point: CGPoint(x: 100, y: 90))
        let lens = LiveLens(raster: raw, source: hit, local: hit, screen: screen)
        let out = try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
        func color(_ x: Int) -> String { out.hex(at: CGPoint(x: x, y: 90)) }
        for x in 84...109 {
            let highlighted = (86..<90).contains(x) || (100..<102).contains(x) || (104..<106).contains(x)
            XCTAssertEqual(color(x) != "Clear", highlighted, "Check native pixel \(x)")
        }
        XCTAssertNotEqual(color(86).prefix(7), color(88).prefix(7))
    }

    func testSoftGradientsTextSpecksAndObviousEdgesDoNotBecomeGuides() async throws {
        let screen = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 128, height: 128), scale: 1)
        for band in [1, 2, 4, 0] {
            let raw = try Raster(width: 128, height: 128) { context in
                for x in 0..<128 {
                    let tone = band == 0 ? (x < 64 ? 40 : 238) : 50 + x / band
                    let v = CGFloat(tone) / 255
                    context.setFillColor(CGColor(srgbRed: v, green: v, blue: v, alpha: 1))
                    context.fill(CGRect(x: x, y: 0, width: 1, height: 128))
                }
                context.setFillColor(CGColor(gray: 0.5, alpha: 1))
                context.fill(CGRect(x: 50, y: 49, width: 3, height: 5))
            }
            let hit = SnapResult(point: CGPoint(x: 64, y: 64))
            let lens = LiveLens(raster: raw, source: hit, local: hit, screen: screen)
            let output = try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
            let empty = try image(on: screen) { _ in }
            XCTAssertTrue(output.matches(empty), "Unexpected hints on band size \(band)")
        }
    }

    func testLoupeRimDistinguishesAdjacentRulesWhileTheEntireZoomedImageStaysOriginal() async throws {
        let model = RulerModel()
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        defer { model.liveControl.finish() }
        let bounds = CGRect(x: 0, y: 0, width: 610, height: 360)
        let point = CGPoint(x: 200, y: 160)
        let screen = try LiveScreen(id: 6, frame: bounds, scale: 2)
        let source = try image(on: screen) { c in
            for (x, width, tone) in [(0, 1220, 240), (402, 1, 238), (403, 1, 239)] {
                let v = CGFloat(tone) / 255
                c.setFillColor(CGColor(srgbRed: v, green: v, blue: v, alpha: 1))
                c.fill(CGRect(x: CGFloat(x) / 2, y: 0, width: CGFloat(width) / 2, height: 360))
            }
        }
        let at = CGPoint(x: point.x, y: bounds.height - point.y)
        XCTAssertEqual(source.hex(at: CGPoint(x: 402, y: 320)), "#EEEEEE")
        XCTAssertEqual(source.hex(at: CGPoint(x: 403, y: 320)), "#EFEFEF")
        try session.press(at: at, on: screen, raster: source, flags: .option)
        session.inspecting = true
        let panel = try XCTUnwrap(LivePointerLoupe.frame(at: point, cursor: point, avoiding: [], in: bounds))
        for scale: CGFloat in [1, 2] {
            let output = try LiveScreen(id: 9, frame: bounds, scale: scale)
            func render(enabled: Bool) throws -> Raster {
                model.showOutlines = enabled
                return try image(on: output) { context in
                    NSGraphicsContext.saveGraphicsState()
                    defer { NSGraphicsContext.restoreGraphicsState() }
                    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
                    _ = LiveRuler(session: session, screen: screen).draw(in: bounds, avoiding: nil, backing: scale)
                }
            }
            let original = try render(enabled: false)
            let aided = try render(enabled: true)
            let center = panel.midX * scale
            let y = (panel.minY + 2.5) * scale
            let left = CGPoint(x: center + 2.5 * 24, y: y)
            let right = CGPoint(x: center + 3.5 * 24, y: y)
            XCTAssertNotEqual(original.hex(at: left), aided.hex(at: left))
            XCTAssertNotEqual(original.hex(at: right), aided.hex(at: right))
            XCTAssertNotEqual(aided.hex(at: left), aided.hex(at: right))
            let area = CGRect(x: panel.minX + 5, y: panel.minY + 5, width: panel.width - 10, height: panel.height - 34)
                .applying(CGAffineTransform(scaleX: scale, y: scale))
            let a = try Raster(XCTUnwrap(original.image.cropping(to: area)))
            let b = try Raster(XCTUnwrap(aided.image.cropping(to: area)))
            XCTAssertTrue(a.matches(b))
            XCTAssertEqual(session.lens?.color, "#F0F0F0")
        }
    }

    func testLiveGuidesDisappearWithoutChangingTheSnapColorLengthOrSavedPNG() async throws {
        let suite = "OutlineTests." + UUID().uuidString
        let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(["power": 12], forKey: "RulerPreferences")
        let model = RulerModel(languageDefaults: prefs)
        model.start()
        let session = LiveMeasurement(model: model)
        session.isStarting = false
        model.live = session
        defer { model.liveControl.finish() }
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 280, height: 200), scale: 2)
        let box = CGRect(x: 30, y: 30, width: 205, height: 140)
        let stack = WindowOutlines(screen: screen, top: 200, windows: [window(box)], excluding: 17)
        func drawn() throws -> Raster {
            try image(on: screen) { session.drawOutlines(on: screen, windows: stack, in: $0) }
        }
        func key(_ code: UInt16 = 14, text: String = "e", flags: NSEvent.ModifierFlags = []) throws -> Bool {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: 0, windowNumber: 0, context: nil, characters: text,
                charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
            return model.liveControl.handle(event)
        }
        let blank = try image(on: screen) { _ in }
        let raw = try image(on: screen) { context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(origin: .zero, size: screen.frame.size))
            context.setFillColor(gray: 0.28, alpha: 1)
            context.fill(box)
            context.setFillColor(gray: 0.29, alpha: 1)
            context.fill(CGRect(x: 211, y: 42, width: 0.5, height: 114))
        }
        let start = CGPoint(x: 31, y: 100), end = CGPoint(x: 234, y: 100)
        try session.press(at: start, on: screen, raster: raw)
        session.drag(to: end)
        let preview = try XCTUnwrap(session.readout)
        let hit = try XCTUnwrap(session.lens?.source)
        let color = session.lens?.color
        XCTAssertTrue(hit.hasSnap)
        let visible = try drawn()
        XCTAssertNotEqual(visible.hex(at: CGPoint(x: 60, y: 220)), "Clear")
        XCTAssertNotEqual(visible.hex(at: CGPoint(x: 422, y: 200)), "Clear")
        XCTAssertFalse(try key(flags: .command))
        XCTAssertTrue(try key())
        XCTAssertTrue(try drawn().matches(blank))
        session.drag(to: end)
        XCTAssertEqual(session.lens?.source, hit)
        XCTAssertEqual(session.lens?.color, color)
        XCTAssertEqual(session.readout, preview)
        session.release(at: end)
        let unassisted = try MarkedScreen(session, screen: screen, frame: raw)
        XCTAssertTrue(try key())
        XCTAssertFalse(try drawn().matches(blank))
        let assisted = try MarkedScreen(session, screen: screen, frame: raw)
        XCTAssertTrue(assisted.source === raw)
        XCTAssertEqual(try assisted.png(), try unassisted.png())
        XCTAssertEqual(session.readout?.length, 205)
        session.allowClicksThrough(true)
        XCTAssertTrue(try drawn().matches(blank))
        XCTAssertFalse(try key())
        XCTAssertEqual(session.ink(on: screen).count, 1)
        session.allowClicksThrough(false)
        XCTAssertFalse(try drawn().matches(blank))
        XCTAssertTrue(try key(53, text: "\u{1B}"))
        XCTAssertNil(model.live)
        XCTAssertTrue(try drawn().matches(blank))
        XCTAssertEqual(model.board.selected?.line, preview.reading.line)
        let restored = RulerModel(languageDefaults: prefs)
        restored.start()
        XCTAssertTrue(restored.showOutlines)
        restored.showOutlines = false
        let again = RulerModel(languageDefaults: prefs)
        again.start()
        XCTAssertFalse(again.showOutlines)
    }
}
