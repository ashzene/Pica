import AppKit
import Observation
import UniformTypeIdentifiers

enum Sheet: String, Identifiable {
    case calibration, endpoints, help, screenAccess, rename, preferences, target
    var id: String { rawValue }
}

struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

@Observable
@MainActor
final class RulerModel {
    var practice = SpacingStudy.make()
    var personal: Board?
    var isPractice = true
    var board: Board { isPractice ? practice : (personal ?? practice) }
    var showingTips = true
    var inspector = true
    var sheet: Sheet?
    var notice: Notice?
    var toast: String?
    var isReading = false
    var isCapturing = false
    var waitingForTimer = false
    var inOverlay = false
    var barAtTop = false
    var shortcutRegistered = false
    var zoomLabel = "Fit"
    var scaleToFit = true
    var unit: RulerUnit = .point
    var snap = true { didSet { savePreferences() } }
    var loupe = true { didSet { savePreferences() } }
    var straighten = true { didSet { savePreferences() } }
    var rulers = true { didSet { savePreferences() } }
    var showLabels = true { didSet { savePreferences() } }
    var lensPower: Int = 12 { didSet { savePreferences() } }
    var precision: Int = 3 { didSet { savePreferences() } }
    var snapRadius: CGFloat = 6 { didSet { savePreferences() } }
    var delay: Int = 0
    var globalShortcut = true { didSet { savePreferences() } }
    @ObservationIgnored weak var mainWindow: NSWindow?
    @ObservationIgnored weak var workCanvas: RulerCanvas?
    @ObservationIgnored weak var fullCanvas: RulerCanvas?
    @ObservationIgnored lazy var capture = CaptureCoordinator(model: self)
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var shortcut: ScreenShortcut?
    @ObservationIgnored var revealMain: (() -> Void)?
    var canvas: RulerCanvas? { inOverlay ? fullCanvas : workCanvas }

    var studyPair: (Reading?, Reading?) {
        let raster = practice.current.raster
        return (practice.visible.first { SpacingStudy.matches($0, inset: 0, on: raster) },
                practice.visible.first { SpacingStudy.matches($0, inset: 1, on: raster) })
    }

    var ready: Bool { !isReading && !isCapturing && !inOverlay && sheet == nil && notice == nil }

    func start() {
        guard !started else { return }
        guard !Self.isTesting else { return }
        loadPreferences()
        started = true
        updateShortcut()
    }

    static var isTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func updateShortcut() {
        shortcut?.invalidate()
        shortcut = nil
        shortcutRegistered = false
        if globalShortcut && !Self.isTesting {
            shortcut = ScreenShortcut { [weak self] in
                guard let self else { return }
                if self.inOverlay { self.capture.finish() }
                else if self.ready { self.capture.begin() }
            }
            shortcutRegistered = shortcut != nil
        }
    }

    private func loadPreferences() {
        let p = UserDefaults.standard
        if let settings = p.dictionary(forKey: "RulerPreferences") {
            if let power = settings["power"] as? Int, [6, 12, 20, 32].contains(power) { lensPower = power }
            if let digits = settings["precision"] as? Int, (1...6).contains(digits) { precision = digits }
            if let radius = settings["radius"] as? Double, (2...12).contains(radius) { snapRadius = radius }
            globalShortcut = settings["hotKey"] as? Bool ?? true
            straighten = settings["straighten"] as? Bool ?? true
            rulers = settings["rulers"] as? Bool ?? true
            showLabels = settings["labels"] as? Bool ?? true
            snap = settings["snap"] as? Bool ?? true
            loupe = settings["lens"] as? Bool ?? true
        }
    }

    private func savePreferences() {
        guard started, !Self.isTesting else { return }
        UserDefaults.standard.set([
            "power": lensPower, "precision": precision, "radius": Double(snapRadius),
            "hotKey": globalShortcut, "straighten": straighten, "rulers": rulers,
            "labels": showLabels, "snap": snap, "lens": loupe
        ], forKey: "RulerPreferences")
    }

    func display(_ value: CGFloat?, signed: Bool = false) -> String {
        Readout.length(value, unit: unit, digits: precision, signed: signed)
    }

    func selectUnit(_ newUnit: RulerUnit) {
        unit = newUnit
        if newUnit.isPhysical && board.current.calibration.pixelsPerInch == nil && !inOverlay {
            sheet = .calibration
        }
    }

    func resetStudy() {
        practice = SpacingStudy.make()
        isPractice = true
        showingTips = true
        unit = .point
        inspector = true
    }

    func showStudyDifference() {
        let (a, b) = studyPair
        let raster = practice.current.raster
        if a == nil { practice.add(SpacingStudy.measure(0, on: raster), name: "Toss inset") }
        if b == nil { practice.add(SpacingStudy.measure(1, on: raster), name: "Pin inset") }
        let pair = studyPair
        if let reference = pair.0, let other = pair.1 {
            if practice.journal.target == nil, practice.journal.reference(for: other.id)?.id != reference.id {
                practice.setReference(reference.id)
            }
            practice.select(other.id)
        }
        inspector = true
        if unit != .pixel && unit != .point { unit = .point }
        canvas?.fit()
    }

    func showMain() {
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
        } else { revealMain?() }
        NSApp.activate(ignoringOtherApps: true)
    }

    func show(_ newSheet: Sheet) {
        if inOverlay { capture.finish() }
        showMain()
        sheet = newSheet
    }

    func announce(_ message: String) {
        toastTask?.cancel()
        toast = message
        toastTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(1.7)) } catch { return }
            self?.toast = nil
        }
    }

    @discardableResult
    func accept(_ picture: Picture) -> Bool {
        // Keep pixels available for revisiting old lines, but put a bound on peak memory.
        if let personal, personal.bytes + picture.raster.byteCount > 384 * 1024 * 1024 {
            showMain()
            notice = Notice(title: "Close an image first",
                            message: "The open images are using the 384 MB workspace budget. Close an old image from the source menu, then try again.")
            return false
        }
        var unique = picture
        if let existing = personal?.pictures.map(\.name) {
            var number = 2
            while existing.contains(unique.name) {
                unique.name = picture.name + " " + String(number)
                number += 1
            }
        }
        if let personal {
            personal.append(unique)
        } else {
            let newBoard = Board(unique)
            if let goal = practice.journal.target { newBoard.setTarget(goal) }
            personal = newBoard
        }
        isPractice = false
        if unit.isPhysical && unique.calibration.pixelsPerInch == nil { unit = .point }
        return true
    }

    func closePicture() {
        guard !isPractice, let personal else { return }
        if personal.pictures.count == 1 { forgetPersonal() }
        else { personal.closeCurrent() }
    }

    func forgetPersonal() {
        isPractice = true
        personal = nil
        unit = .point
    }

    func openImage() {
        guard ready else { return }
        showMain()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose an image at its original resolution."
        if panel.runModal() == .OK, let url = panel.url { load(file: url) }
    }

    func load(file url: URL) {
        guard ready, url.isFileURL else { return }
        let scope = url.startAccessingSecurityScopedResource()
        let name = url.lastPathComponent
        importImage(name: name) {
            defer { if scope { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            return try ImportedImage.decode(data, name: name)
        }
    }

    func paste(_ pasteboard: NSPasteboard = .general) {
        guard ready else { return }
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first {
            load(file: first)
        } else if let data = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff) {
            importImage(name: "Clipboard") { try ImportedImage.decode(data, name: "Clipboard") }
        } else {
            notice = Notice(title: "No image found", message: "Copy a screenshot or an image file, then paste it here.")
        }
    }

    private func importImage(name: String, decode: @escaping @Sendable () throws -> ImportedImage) {
        isReading = true
        Task { @MainActor in
            defer { isReading = false }
            do {
                let imported = try await Task.detached(priority: .userInitiated, operation: decode).value
                let picture = Picture(name: name, raster: imported.raster, kind: .file,
                                      calibration: Calibration(pixelsPerPoint: imported.scale),
                                      scaleHint: imported.scaleHint)
                if accept(picture) {
                    showMain()
                    announce("Image scale " + picture.densityLabel + " · Change in Scale")
                }
            } catch { notice = Notice(title: "Couldn’t open image", message: error.localizedDescription) }
        }
    }
}
