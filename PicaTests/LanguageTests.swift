import AppKit
import XCTest
@testable import Pica

@MainActor final class LanguageTests: XCTestCase {
    func testSystemRespectsLanguageOrderAndRegionVariants() async {
        let system = InterfaceLanguage.system
        for id in ["zh", "zh-Hans-HK", "zh_CN", "zh-Hant-HK", "yue-Hant-HK"] {
            XCTAssertEqual(system.resolve([id, "en-US"]), .simplifiedChinese, id)
        }
        XCTAssertEqual(system.resolve(["ja-JP", "zh-TW", "en"]), .simplifiedChinese)
        XCTAssertEqual(system.resolve(["en-GB", "zh-Hans"]), .english)
        XCTAssertEqual(system.resolve(["fr-CA"]), .english)
        XCTAssertEqual(system.resolve([]), .english)
        XCTAssertEqual(InterfaceLanguage.english.resolve(["zh"]), .english)
        XCTAssertEqual(InterfaceLanguage.simplifiedChinese.resolve(["en"]), .simplifiedChinese)
    }

    func testDesktopHintsUseTheChosenLanguageAndExplainTheNextAction() async {
        XCTAssertEqual(AppText.chinese("Click two points"), "点击起点和终点")
        XCTAssertEqual(AppText.chinese("Click the end point"), "点击终点")
        XCTAssertEqual(AppText.chinese("Use Other Apps"), "操作其他 App")
        XCTAssertEqual(AppText.chinese("Resume Measuring"), "继续测量")
        XCTAssertEqual(AppText.chinese("Allow Screen Recording"), "允许录屏")
        XCTAssertEqual(AppText.english("Click two points"), "Click two points")
        XCTAssertEqual(AppText.chinese("Already allowed?"), "已经允许了？")
        XCTAssertEqual(AppText.chinese("Show This Copy in Finder"), "在访达中显示此版本")
        let keys = Dictionary(uniqueKeysWithValues: QuickGuide.keys)
        XCTAssertEqual(keys["⌘M"], "Start at Midpoint")
        XCTAssertEqual(keys["⌘J"], "Continue from End")
        XCTAssertEqual(keys["⌘M"].map { AppText.chinese($0) }, "从中点开始")
        XCTAssertEqual(keys["⌘J"].map { AppText.chinese($0) }, "从终点续画")
        XCTAssertEqual(keys["E"].map { AppText.chinese($0) }, "显示或隐藏单线提示")
        XCTAssertEqual(AppText.chinese("Edge Hint  E"), "单线提示  E")
        XCTAssertEqual(AppText.chinese("Start at Midpoint of %@", "B"), "从 B 的中点开始")
        XCTAssertEqual(AppText.chinese("Continue from End of %@", "B"), "从 B 的终点续画")
    }

    func testClickHintUsesTheMeasuredDirectionEvenWithNoSnapGuide() async {
        let line = Segment(start: .zero, end: CGPoint(x: 60, y: 80))
        XCTAssertEqual(AppText.chinese.finishHint(line), "斜线 · 点击确定")
        XCTAssertEqual(AppText.english.finishHint(line), "Diagonal · Click to finish")
        XCTAssertEqual(AppText.chinese.finishHint(Segment(start: .zero, end: CGPoint(x: -8, y: 0))), "水平 · 点击确定")
        XCTAssertEqual(AppText.chinese.finishHint(Segment(start: .zero, end: CGPoint(x: 0, y: 2))), "垂直 · 点击确定")
    }

    func testChoiceSurvivesRelaunchAndFollowsSystemAgain() async throws {
        let suite = "PicaTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("obsolete", forKey: InterfaceLanguage.preferenceKey)
        let first = RulerModel(languageDefaults: defaults, preferredLanguages: ["zh-Hans-HK"])
        XCTAssertEqual(first.language, .system)
        XCTAssertEqual(first.text("Follow System"), "跟随系统")
        first.language = .english
        let second = RulerModel(languageDefaults: defaults, preferredLanguages: ["zh-Hans-HK"])
        XCTAssertEqual(second.language, .english)
        XCTAssertEqual(second.text("Follow System"), "Follow System")
        second.systemLanguageChanged(["zh-CN"])
        XCTAssertEqual(second.resolvedLanguage, .english)
        second.language = .system
        XCTAssertEqual(second.text("Measure Screen"), "测量屏幕")
        second.systemLanguageChanged(["en-US"])
        XCTAssertEqual(second.text("Measure Screen"), "Measure Screen")
        second.language = .simplifiedChinese
        let third = RulerModel(languageDefaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(third.text("Precision"), "精度")
        XCTAssertNil(defaults.persistentDomain(forName: suite)?["AppleLanguages"])
        XCTAssertEqual(defaults.persistentDomain(forName: suite)?.count, 1)
    }

    func testCompiledCatalogsAreCompleteWithEquivalentArguments() async throws {
        func catalog(_ name: String, _ language: String) throws -> [String: String] {
            let folder = try XCTUnwrap(Bundle.main.url(forResource: language, withExtension: "lproj"))
            let data = try Data(contentsOf: folder.appendingPathComponent(name + ".strings"))
            return try PropertyListDecoder().decode([String: String].self, from: data)
        }
        let expression = try NSRegularExpression(pattern: #"%(?:([1-9]\d*)\$)?@"#)
        func arguments(in string: String) -> [Int] {
            let value = string as NSString
            let matches = expression.matches(in: string, range: NSRange(location: 0, length: value.length))
            return matches.enumerated().map { index, match in
                let range = match.range(at: 1)
                return range.location == NSNotFound ? index + 1 : Int(value.substring(with: range)) ?? -1
            }.sorted()
        }
        for table in ["Localizable", "InfoPlist"] {
            let en = try catalog(table, "en")
            let zh = try catalog(table, "zh-Hans")
            XCTAssertFalse(en.isEmpty)
            XCTAssertEqual(Set(en.keys), Set(zh.keys))
            for (key, original) in en {
                let translated = try XCTUnwrap(zh[key], key)
                XCTAssertFalse(translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
                XCTAssertEqual(arguments(in: translated), arguments(in: original), key)
                if table == "Localizable" {
                    XCTAssertEqual(AppText.english(key), original, key)
                    XCTAssertEqual(AppText.chinese(key), translated, key)
                }
            }
        }
    }

    func testPracticeRedrawKeepsIdentitySelectionReferenceAndSubpixelAccuracy() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        model.showStudyDifference()
        let board = model.board
        board.setReference(1)
        board.select(2, end: .start)
        let snapshot = board.journal
        let picture = board.current
        model.precision = 6
        model.trailingZeros = true
        model.meter.power = 12
        let csv = model.table(separator: ",")
        let line = try XCTUnwrap(board.selected)
        XCTAssertEqual(model.title(line), "Lower inset")
        model.language = .simplifiedChinese
        XCTAssertTrue(model.board === board)
        XCTAssertEqual(board.currentID, picture.id)
        XCTAssertFalse(board.current.raster === picture.raster)
        XCTAssertEqual(board.current.calibration, picture.calibration)
        XCTAssertEqual(board.journal, snapshot)
        XCTAssertEqual(board.activeEnd, .start)
        XCTAssertEqual(SpacingStudy.measure(0, on: board.current.raster).length, 32)
        XCTAssertEqual(SpacingStudy.measure(1, on: board.current.raster).length, 33)
        XCTAssertEqual(model.title(line), "下方缩进")
        XCTAssertEqual(model.storedName(model.nameForEditing(line), for: line), line.name)
        XCTAssertEqual(model.text.pictureName(board.current), "间距练习")
        XCTAssertEqual(model.lengthText(line), "16.500000 pt")
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.5)
        XCTAssertEqual(model.meter.power, 12)
        XCTAssertEqual(model.table(separator: ","), csv)
        model.selectUnit(.pixel)
        XCTAssertEqual(model.meterReading.comparison?.difference, 1)
        model.language = .english
        XCTAssertEqual(model.unit, .pixel)
        XCTAssertEqual(model.title(line), "Lower inset")
        XCTAssertEqual(board.journal, snapshot)
        board.undo()
        XCTAssertNil(board.journal.fixedID)
        board.redo()
        XCTAssertEqual(board.journal.fixedID, 1)
    }

    func testCustomNamesAndOriginalPixelsSurviveSwitchSaveAndReopen() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let raster = try Raster(width: 110, height: 72) { _ in }
        let image = Picture(name: "Window", raster: raster, kind: .file,
                            calibration: Calibration(pixelsPerPoint: 2), scaleHint: "Set manually", verified: true)
        XCTAssertTrue(model.accept(image))
        let board = model.board
        board.add(Segment(start: .zero, end: CGPoint(x: 40, y: 0)), name: "Upper inset")
        board.add(Segment(start: .zero, end: CGPoint(x: 40.25, y: 0)), name: "窗口 50% %@")
        board.setReference(1)
        let original = board.journal
        let table = model.table(separator: "\t")
        model.language = .simplifiedChinese
        XCTAssertTrue(board.current.raster === raster)
        XCTAssertEqual(model.text.pictureName(board.current), "Window")
        XCTAssertEqual(board.visible.map(model.title), ["Upper inset", "窗口 50% %@"])
        XCTAssertEqual(model.table(separator: "\t"), table)
        XCTAssertEqual(board.journal, original)
        let file = try MeasurementSet(board, unit: .point, including: [image.id]).encode()
        let reopened = RulerModel(preferredLanguages: ["en-US"])
        reopened.restore(try MeasurementSet(data: file), title: "Untitled")
        reopened.language = .simplifiedChinese
        XCTAssertEqual(reopened.setName(reopened.board), "Untitled")
        XCTAssertEqual(reopened.board.visible.map(reopened.title), ["Upper inset", "窗口 50% %@"])
        XCTAssertEqual(reopened.board.journal.fixedID, 1)
        XCTAssertEqual(reopened.meterReading.comparison?.difference, 0.125)
        XCTAssertEqual(reopened.table(separator: "\t"), table)
    }

    func testLineNamesEnteredInPracticeAreNotCatalogKeys() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        model.showStudyDifference()
        let board = model.board
        board.add(Segment(start: .zero, end: CGPoint(x: 48, y: 0)), name: "Upper inset")
        board.change { $0.rename(2, name: "Upper inset") }
        model.language = .simplifiedChinese
        XCTAssertEqual(board.visible.map(model.title), ["上方缩进", "Upper inset", "Upper inset"])
        board.undo()
        XCTAssertEqual(board.visible.map(model.title), ["上方缩进", "下方缩进", "Upper inset"])
    }

    func testClipboardAndCaptureNamesAreLocalizedOnlyForGeneratedSources() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let raster = try Raster(width: 60, height: 70) { _ in }
        let raw = try XCTUnwrap(NSBitmapImageRep(cgImage: raster.image).representation(using: .png, properties: [:]))
        let picture = try ImageRequest.clipboard(raw).read(remaining: Board.imageBudget)
        XCTAssertTrue(model.accept(picture))
        XCTAssertTrue(model.accept(try ImageRequest.clipboard(raw).read(remaining: Board.imageBudget)))
        func add(_ name: String, kind: Pica.Picture.Kind) {
            XCTAssertTrue(model.accept(Picture(name: name, raster: raster, kind: kind,
                                              calibration: picture.calibration, scaleHint: "Known")))
        }
        add("Clipboard", kind: .file)
        add("Window 3", kind: .capture)
        add("Display", kind: .capture)
        add("Window layout", kind: .capture)
        let saved = model.board.pictures.map(\.name)
        model.language = .simplifiedChinese
        XCTAssertEqual(model.board.pictures.map(model.text.pictureName),
                       ["剪贴板", "剪贴板 2", "Clipboard 3", "窗口 3", "显示器", "Window layout"])
        XCTAssertEqual(saved, model.board.pictures.map(\.name))
        let ids = Set(model.board.pictures.map(\.id))
        let file = try MeasurementSet(model.board, unit: .point, including: ids).encode()
        let restored = try MeasurementSet(data: file)
        XCTAssertEqual(restored.pictures.map(model.text.pictureName), model.board.pictures.map(model.text.pictureName))
        XCTAssertEqual(restored.pictures.map(\.name), saved)
        XCTAssertTrue(restored.pictures.allSatisfy { $0.kind == .file })
        model.language = .english
        XCTAssertEqual(saved, model.board.pictures.map(model.text.pictureName))
    }

    func testDraftAndTargetAreNotCommittedOrResetByLanguageSwitch() async throws {
        let model = RulerModel(preferredLanguages: ["en"])
        let board = model.board
        board.setTarget(try XCTUnwrap(TargetLength(16, unit: .point, vertical: 26)))
        let original = board.journal
        let draft = Segment(start: .zero, end: CGPoint(x: 0, y: 52.25))
        model.meter.tracking = .init(source: board.currentID, hit: nil, draft: draft, editing: nil, gap: true)
        let before = model.meterReading
        model.language = .simplifiedChinese
        XCTAssertEqual(model.meterReading, before)
        XCTAssertEqual(model.text.activity(before, in: board), "间距")
        XCTAssertEqual(model.meterReading.comparison?.difference, 0.125)
        XCTAssertEqual(board.journal, original)
        XCTAssertTrue(model.meterReading.isPreview)
    }

    func testChineseComparisonCopyAndExcludedReferenceNotice() async throws {
        let model = RulerModel(preferredLanguages: ["zh"])
        let picture = model.practice.current
        for kind in [Pica.Picture.Kind.file, .capture] {
            XCTAssertTrue(model.accept(Picture(name: "Inset", raster: picture.raster, kind: kind,
                                               calibration: picture.calibration, scaleHint: "Estimated")))
            model.board.add(Segment(start: .zero, end: CGPoint(x: kind == .file ? 64 : 13, y: 0)))
        }
        model.board.setReference(1)
        let line = try XCTUnwrap(model.board.selected)
        let detail = model.detail(line)
        XCTAssertTrue(detail.contains("相对 A   ≈ −25.5 pt"))
        XCTAssertTrue(detail.contains("A 的图像比例为估算值"))
        XCTAssertTrue(detail.contains("线段 B"))
        XCTAssertTrue(SaveSelection(model.board, text: model.text).message.contains("未包含基准线 A"))
        XCTAssertEqual(model.text("Opened %@ of %@ files", "3", "4"), "共 4 个文件，已打开 3 个")
        let failed = ImageBatch([.clipboard(Data())], remaining: Board.imageBudget, text: model.text)
        XCTAssertTrue(try XCTUnwrap(failed.failures.first).hasPrefix("剪贴板 — "))
        XCTAssertFalse(try XCTUnwrap(failed.failures.first).contains("could not be read"))
    }
}
