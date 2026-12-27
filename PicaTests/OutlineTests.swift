import AppKit
import XCTest
@testable import Pica

@MainActor
final class OutlineTests: XCTestCase {
    private func image(on screen: LiveScreen, _ draw: (CGContext) -> Void) throws -> Raster {
        try Raster(width: Int(screen.pixels.width), height: Int(screen.pixels.height)) { context in
            context.translateBy(x: 0, y: screen.pixels.height)
            context.scaleBy(x: screen.scale, y: -screen.scale)
            draw(context)
        }
    }

    func testRepeatingOneLevelSidebarTextureNeverLightsUpAsASeparator() async throws {
        let grid = try LiveScreen(id: 7, frame: CGRect(x: 0, y: 0, width: 96, height: 96), scale: 2)
        let empty = try image(on: grid) { _ in }
        // A flat-looking sidebar can contain a regular, one-channel pattern.
        for vertical in [false, true] {
            let pixels = try Raster(width: 192, height: 192) { c in
                c.setFillColor(CGColor(srgbRed: 23/255, green: 22/255, blue: 22/255, alpha: 1))
                c.fill(CGRect(x: 0, y: 0, width: 192, height: 192))
                c.setFillColor(CGColor(srgbRed: 23/255, green: 23/255, blue: 22/255, alpha: 1))
                for n in stride(from: 0, to: 192, by: 8) {
                    c.fill(vertical ? CGRect(x: n, y: 0, width: 1, height: 192)
                                    : CGRect(x: 0, y: 191 - n, width: 192, height: 1))
                }
            }
            let center = SnapResult(point: CGPoint(x: 96, y: 96))
            let lens = LiveLens(raster: pixels, source: center, local: center, screen: grid)
            let overlay = try image(on: grid) { NearbyEdges.draw(lens, in: $0) }
            XCTAssertTrue(overlay.matches(empty), "A repeated one-level texture should stay quiet.")
        }
    }

    func testCurrentHintFollowsSystemBlueAndStaysOnItsOriginalPixel() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 3, frame: CGRect(x: 0, y: 0, width: 140, height: 110), scale: scale)
            let pixels = try image(on: screen) { c in
                c.setFillColor(CGColor(srgbRed: 0.7, green: 0.7, blue: 0.7, alpha: 1))
                c.fill(CGRect(origin: .zero, size: screen.frame.size))
                c.setFillColor(CGColor(srgbRed: 0.68, green: 0.68, blue: 0.68, alpha: 1))
                c.fill(CGRect(x: 20, y: 10, width: 1 / scale, height: 90))
            }
            let hit = SnapResult(point: CGPoint(x: 20 * scale, y: 45 * scale))
            let lens = LiveLens(raster: pixels, source: hit, local: hit, screen: screen)
            for name: NSAppearance.Name in [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                             .accessibilityHighContrastDarkAqua, .aqua] {
                let appearance = try XCTUnwrap(NSAppearance(named: name))
                let output = try image(on: screen) { context in
                    appearance.performAsCurrentDrawingAppearance {
                        NearbyEdges.draw(lens, in: context)
                        context.setFillColor(NSColor.systemBlue.cgColor)
                        context.fill(CGRect(x: 60, y: 40, width: 5, height: 5))
                    }
                }
                let blue = output.hex(at: CGPoint(x: 62 * scale, y: 42 * scale))
                XCTAssertEqual(blue.count, 7)
                for offset in -1...1 {
                    let color = output.hex(at: CGPoint(x: hit.point.x + CGFloat(offset), y: hit.point.y))
                    XCTAssertEqual(color, offset == 0 ? blue : "Clear", "\(name.rawValue), \(scale)×, pixel \(offset)")
                }
            }
        }
    }

    func testHintSpans48PointsButNeverExtendsPastTheActualEdge() async throws {
        for scale: CGFloat in [1, 2] {
            let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 120, height: 120), scale: scale)
            for vertical in [false, true] {
                for span in [16, 90] {
                    let raw = try image(on: screen) { c in
                        c.setFillColor(CGColor(gray: 0.5, alpha: 1))
                        c.fill(CGRect(origin: .zero, size: screen.frame.size))
                        c.setFillColor(CGColor(gray: 0.48, alpha: 1))
                        let length = CGFloat(span)
                        let start = 60 - length / 2
                        c.fill(vertical ? CGRect(x: 60, y: start, width: 1 / scale, height: length)
                                        : CGRect(x: start, y: 60, width: length, height: 1 / scale))
                    }
                    let hit = SnapResult(point: CGPoint(x: 60 * scale, y: 60 * scale))
                    let lens = LiveLens(raster: raw, source: hit, local: hit, screen: screen)
                    let overlay = try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
                    let center = 60 * Int(scale)
                    let marked = (0..<(120 * Int(scale))).filter { n in
                        overlay.hex(at: vertical ? CGPoint(x: center, y: n) : CGPoint(x: n, y: center)) != "Clear"
                    }
                    let half = (span == 16 ? 8 : 24) * Int(scale)
                    XCTAssertEqual(marked, Array((center - half)..<(center + half)))
                }
            }
        }
    }

    func testOnlyTheNearestHairlineGetsABlueHintInALoupeCrop() async throws {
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
                let swatch = try image(on: screen) { c in
                    c.setFillColor(NSColor.systemBlue.cgColor)
                    c.fill(CGRect(x: 0, y: 0, width: 3, height: 3))
                }.hex(at: .zero)
                func render(_ x: CGFloat, _ y: CGFloat) throws -> Raster {
                    let lens = LiveLens(raster: raw, source: SnapResult(point: CGPoint(x: x + 116, y: y + 108)),
                                        local: SnapResult(point: CGPoint(x: x, y: y)), screen: screen)
                    return try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
                }
                for (x, selected) in [(94.0, 94), (95.0, 95), (96.25, 95), (99.0, 99)] {
                    let out = try render(x, 96.5)
                    for column in 92...101 {
                        let color = out.hex(at: CGPoint(x: column + 116, y: 204))
                        XCTAssertEqual(color, column == selected ? swatch : "Clear", "x=\(x) column=\(column)")
                    }
                    XCTAssertEqual(out.hex(at: CGPoint(x: selected + 116, y: 205 - 24 * Int(scale))), swatch)
                    XCTAssertEqual(out.hex(at: CGPoint(x: selected + 116, y: 204 - 24 * Int(scale))), "Clear")
                    XCTAssertEqual(out.hex(at: CGPoint(x: 211, y: 224)), "Clear")
                }
                let horizontal = try render(83, 118.75)
                XCTAssertEqual(horizontal.hex(at: CGPoint(x: 199, y: 227)), swatch)
                XCTAssertEqual(horizontal.hex(at: CGPoint(x: 199, y: 224)), "Clear")
                let distant = try render(70, 90)
                XCTAssertTrue(distant.matches(try image(on: screen) { _ in }))
            }
        }
    }

    func testIdleScreensStayClearInDesktopAndWindowSessions() async throws {
        for isWindow in [false, true] {
            let model = RulerModel()
            let session = LiveMeasurement(model: model)
            model.live = session
            session.isStarting = false
            session.windowOnly = isWindow
            defer { model.liveControl.finish() }
            let screen = try LiveScreen(id: 2, frame: CGRect(x: -400, y: 100, width: 400, height: 300),
                                        scale: 2, isWindow: isWindow)
            let blank = try image(on: screen) { _ in }
            let output = try image(on: screen) { session.drawEdgeHint(on: screen, in: $0) }
            XCTAssertTrue(output.matches(blank))
        }
    }

    func testOnePointRetinaRimsLightUpSeparatelyWithoutFillingTheGap() async throws {
        let screen = try LiveScreen(id: 1, frame: CGRect(x: 0, y: 0, width: 100, height: 90), scale: 2)
        let raw = try image(on: screen) { c in
            for (x, width, tone) in [(0, 100, 240), (43, 1, 237), (44, 1, 239), (50, 1, 237), (52, 1, 237)] {
                let gray = CGFloat(tone) / 255
                c.setFillColor(CGColor(srgbRed: gray, green: gray, blue: gray, alpha: 1))
                c.fill(CGRect(x: x, y: 0, width: width, height: 90))
            }
        }
        for x in [86, 87, 88, 89, 100, 104] {
            let hit = SnapResult(point: CGPoint(x: x, y: 90))
            let lens = LiveLens(raster: raw, source: hit, local: hit, screen: screen)
            let out = try image(on: screen) { NearbyEdges.draw(lens, in: $0) }
            let marked = (84...109).filter { out.hex(at: CGPoint(x: $0, y: 90)) != "Clear" }
            XCTAssertEqual(marked, [x - x % 2, x - x % 2 + 1])
        }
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

    func testLoupeRimMarksOnlyTheCurrentRuleAndLeavesTheZoomedImageUntouched() async throws {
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
                model.showEdgeHint = enabled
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
            XCTAssertEqual(original.hex(at: right), aided.hex(at: right))
            let swatch = try image(on: output) { c in
                c.setFillColor(NSColor.systemBlue.cgColor)
                c.fill(CGRect(x: 0, y: 0, width: 3, height: 3))
            }
            XCTAssertEqual(aided.hex(at: left), swatch.hex(at: .zero))
            let area = CGRect(x: panel.minX + 5, y: panel.minY + 5, width: panel.width - 10, height: panel.height - 34)
                .applying(CGAffineTransform(scaleX: scale, y: scale))
            let a = try Raster(XCTUnwrap(original.image.cropping(to: area)))
            let b = try Raster(XCTUnwrap(aided.image.cropping(to: area)))
            XCTAssertTrue(a.matches(b))
            XCTAssertEqual(session.lens?.color, "#F0F0F0")
            session.drag(to: CGPoint(x: at.x + 1.5, y: at.y), flags: .option)
            let moved = try render(enabled: true)
            let livePanel = try XCTUnwrap(LivePointerLoupe.frame(at: CGPoint(x: point.x + 1.5, y: point.y),
                cursor: CGPoint(x: point.x + 1.5, y: point.y), avoiding: [], in: bounds))
            let mid = livePanel.midX * scale
            let top = (livePanel.minY + 2.5) * scale
            XCTAssertEqual(moved.hex(at: CGPoint(x: mid + 12, y: top)), swatch.hex(at: .zero))
            XCTAssertNotEqual(moved.hex(at: CGPoint(x: mid - 12, y: top)), swatch.hex(at: .zero))
            session.drag(to: at, flags: .option)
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
        func drawn() throws -> Raster {
            try image(on: screen) { session.drawEdgeHint(on: screen, in: $0) }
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
            context.fill(CGRect(x: 231, y: 42, width: 0.5, height: 114))
        }
        let start = CGPoint(x: 31, y: 100), end = CGPoint(x: 234, y: 100)
        try session.press(at: start, on: screen, raster: raw)
        session.drag(to: end)
        let preview = try XCTUnwrap(session.readout)
        let hit = try XCTUnwrap(session.lens?.source)
        let color = session.lens?.color
        XCTAssertTrue(hit.hasSnap)
        let visible = try drawn()
        XCTAssertEqual(visible.hex(at: CGPoint(x: 60, y: 220)), "Clear")
        XCTAssertNotEqual(visible.hex(at: CGPoint(x: 462, y: 200)), "Clear")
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
        XCTAssertTrue(try drawn().matches(blank), "Wait for a new pointer sample before showing another hint.")
        XCTAssertTrue(try key(53, text: "\u{1B}"))
        XCTAssertNil(model.live)
        XCTAssertTrue(try drawn().matches(blank))
        XCTAssertEqual(model.board.selected?.line, preview.reading.line)
        let restored = RulerModel(languageDefaults: prefs)
        restored.start()
        XCTAssertTrue(restored.showEdgeHint)
        restored.showEdgeHint = false
        let again = RulerModel(languageDefaults: prefs)
        again.start()
        XCTAssertFalse(again.showEdgeHint)
    }
}
