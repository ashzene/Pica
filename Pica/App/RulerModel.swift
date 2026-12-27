import AppKit
import Observation
import UniformTypeIdentifiers

enum Sheet: String, Identifiable {
    case calibration, endpoints, newMeasurement, help, screenAccess, rename, target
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
    let meter = MeterState()
    let library: CaptureLibrary
    var savingScreen = false
    // A desktop session does not need the exercise or its full-size raster.
    // Only a reset replaces an observed study. First access fills the cache
    // without publishing a change in the middle of a SwiftUI view update.
    @ObservationIgnored private(set) var loadedStudy: Board?
    var practice: Board {
        access(keyPath: \.practice)
        if let loadedStudy { return loadedStudy }
        let study = SpacingStudy.make(text: text)
        loadedStudy = study
        return study
    }

    @ObservationIgnored private let preferences: UserDefaults?
    private var systemLanguage: InterfaceLanguage
    var language: InterfaceLanguage {
        didSet {
            guard language != oldValue else { return }
            preferences?.set(language.rawValue, forKey: InterfaceLanguage.preferenceKey)
            updateLanguage(from: oldValue == .system ? systemLanguage : oldValue)
        }
    }
    var resolvedLanguage: InterfaceLanguage { language == .system ? systemLanguage : language }
    var text: AppText { resolvedLanguage == .simplifiedChinese ? .chinese : .english }

    init(languageDefaults: UserDefaults? = nil, preferredLanguages: [String] = Locale.preferredLanguages,
         startOnDesktop: Bool = false, libraryURL: URL? = nil) {
        let defaults = languageDefaults ?? (Self.isTesting ? nil : UserDefaults.standard)
        let value = defaults?.string(forKey: InterfaceLanguage.preferenceKey) ?? ""
        let choice = InterfaceLanguage(rawValue: value) ?? .system
        self.preferences = defaults
        let root = libraryURL ?? (Self.isTesting ?
            FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory) :
            URL.applicationSupportDirectory.appending(path: "Pica/Library", directoryHint: .isDirectory))
        library = CaptureLibrary(directory: root)
        self.systemLanguage = InterfaceLanguage.system.resolve(preferredLanguages)
        self.language = choice
        if startOnDesktop { meter.screen = .opening }
    }

    func systemLanguageChanged(_ preferred: [String]) {
        let previous = resolvedLanguage
        systemLanguage = InterfaceLanguage.system.resolve(preferred)
        updateLanguage(from: previous)
    }

    private func updateLanguage(from previous: InterfaceLanguage) {
        guard previous != resolvedLanguage else { return }
        toastTask?.cancel()
        toast = nil
        loadedStudy?.translateStudy(SpacingStudy.raster(text: text))
    }
    private(set) var sets: [WorkspaceSet] = []
    private var groupNumber = 0
    var personal: Board? { sets.last?.active }
    /// Budget of decoded, immediately editable pixel buffers.
    var usedBytes: Int { sets.reduce(0) { $0 + ($1.active?.bytes ?? 0) } }
    var inactiveBytes: Int {
        sets.reduce(0) { total, entry in
            if case .packed(let packed) = entry { return total + packed.byteCount }
            return total
        }
    }
    var isPractice = true
    var board: Board { isPractice ? practice : (personal ?? practice) }
    var showingTips = true
    var inspector = true
    var sheet: Sheet? { didSet { if sheet != .calibration { calibrationPurpose = nil } } }
    private enum CalibrationPurpose {
        case switchUnit(RulerUnit), compareTarget(RulerUnit), compareReference(Reading)
    }
    private var calibrationPurpose: CalibrationPurpose?
    var notice: Notice?
    var toast: String?
    private(set) var toastSymbol = "checkmark"
    var isReading = false
    var pendingSave: Task<Bool, Never>?
    var isSaving: Bool { pendingSave != nil }
    var isCapturing = false
    var waitingForTimer = false
    var inOverlay = false
    var live: LiveMeasurement?
    @ObservationIgnored lazy var backgroundMeter = BackgroundMeter(model: self)
    @ObservationIgnored let recordingGuide = RecordingGuide()
    @ObservationIgnored lazy var liveControl = LiveCoordinator(model: self)
    var barAtTop = false
    private(set) var shortcutRegistered = false
    private(set) var liveShortcutRegistered = false
    private(set) var shortcutsPaused = false
    private(set) var checkedShortcuts = false
    var zoomLabel = "Fit"
    var scaleToFit = true
    var unit: RulerUnit = .point
    var snap = true { didSet { savePreferences() } }
    var loupe = true { didSet { savePreferences() } }
    var liveLoupe = false { didSet { savePreferences() } }
    var showEdgeHint = true {
        didSet {
            savePreferences()
            if live != nil { liveControl.refresh() }
        }
    }
    var straighten = true { didSet { savePreferences() } }
    var rulers = true { didSet { savePreferences() } }
    var showLabels = true { didSet { savePreferences() } }
    var lensPower: Int = 12 { didSet { savePreferences() } }
    var precision: Int = 3 { didSet { savePreferences() } }
    var trailingZeros = false { didSet { savePreferences() } }
    var arrowStep = ArrowStep.pixel { didSet { savePreferences() } }
    var snapRadius: CGFloat = 6 { didSet { savePreferences() } }
    var delay: Int = 0
    var globalShortcut = true { didSet { shortcutPreferencesChanged() } }
    var globalLiveShortcut = true { didSet { shortcutPreferencesChanged() } }
    @ObservationIgnored private var voiceOverObservation: NSKeyValueObservation?
    @ObservationIgnored var incoming: [ImageRequest] = []
    @ObservationIgnored weak var mainWindow: NSWindow?
    @ObservationIgnored weak var workCanvas: RulerCanvas?
    @ObservationIgnored weak var fullCanvas: RulerCanvas?
    @ObservationIgnored lazy var capture = CaptureCoordinator(model: self)
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var shortcut: ScreenShortcut?
    @ObservationIgnored var revealMain: (() -> Void)?
    var canvas: RulerCanvas? {
        guard live == nil else { return nil }
        return inOverlay ? fullCanvas : workCanvas
    }

    func restoreCanvasFocus() {
        guard let canvas, let window = canvas.window, window === mainWindow else { return }
        window.makeFirstResponder(canvas)
    }

    var studyPair: (Reading?, Reading?) {
        return (practice.visible.first { SpacingStudy.matches($0, inset: 0) },
                practice.visible.first { SpacingStudy.matches($0, inset: 1) })
    }

    var hasDocument: Bool { !isPractice || meter.screen == .workspace }
    private var available: Bool {
        !isReading && !isSaving && !isCapturing && sheet == nil && notice == nil
    }
    var canRequestSave: Bool { available && (live?.canSave ?? hasDocument) }
    var ready: Bool { available && !inOverlay && live == nil }

    func start() {
        guard !started, let preferences else { return }
        loadPreferences(preferences)
        started = true
        if !Self.isTesting {
            voiceOverObservation = NSWorkspace.shared.observe(\.isVoiceOverEnabled, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.updateShortcut() }
            }
        }
        updateShortcut()
    }

    static var isTesting: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private func shortcutPreferencesChanged() {
        guard started else { return }
        savePreferences()
        updateShortcut()
    }

    private func updateShortcut() {
        guard !Self.isTesting else { return }
        shortcut?.invalidate()
        shortcutsPaused = NSWorkspace.shared.isVoiceOverEnabled
        let commands = ScreenShortcut.Command.enabled(live: globalLiveShortcut, freeze: globalShortcut,
                                                      voiceOver: shortcutsPaused)
        shortcut = ScreenShortcut(commands) { [weak self] command in self?.performShortcut(command) }
        liveShortcutRegistered = shortcut?.contains(.live) == true
        shortcutRegistered = shortcut?.contains(.freeze) == true
        checkedShortcuts = true
    }

    func performShortcut(_ command: ScreenShortcut.Command) {
        // Carbon can fire inside the modal loop of an Open or Save panel.
        guard NSApp.modalWindow == nil, mainWindow?.attachedSheet == nil,
              library.window?.attachedSheet == nil else { return }
        if library.isKey { library.window?.performClose(nil) }
        if let live {
            if command == .live { liveControl.toggle() }
            else if live.isDesktop { liveControl.freezePopup() }
            else { liveControl.finish() }
            return
        }
        if inOverlay {
            if command == .freeze { finishScreenMeasurement() }
            return
        }
        guard ready else { return }
        switch command {
        case .live: liveControl.begin()
        case .freeze: capture.begin()
        }
    }

    private func loadPreferences(_ p: UserDefaults) {
        if let settings = p.dictionary(forKey: "RulerPreferences") {
            if let power = settings["power"] as? Int, MeterState.loupePowers.contains(power) { lensPower = power }
            if let digits = settings["precision"] as? Int, (0...6).contains(digits) { precision = digits }
            trailingZeros = settings["trailingZeros"] as? Bool ?? false
            if let step = settings["arrowStep"] as? Double {
                arrowStep = ArrowStep(rawValue: step) ?? .pixel
            }
            if let radius = settings["radius"] as? Double, (2...12).contains(radius) { snapRadius = radius }
            globalShortcut = settings["hotKey"] as? Bool ?? true
            globalLiveShortcut = settings["liveHotKey"] as? Bool ?? globalShortcut
            meter.onTop = settings["meterOnTop"] as? Bool ?? true
            straighten = settings["straighten"] as? Bool ?? true
            rulers = settings["rulers"] as? Bool ?? true
            showLabels = settings["labels"] as? Bool ?? true
            snap = settings["snap"] as? Bool ?? true
            loupe = settings["lens"] as? Bool ?? true
            liveLoupe = settings["liveLens"] as? Bool ?? false
            showEdgeHint = settings["outlines"] as? Bool ?? true
        }
    }

    func savePreferences() {
        guard started, let preferences else { return }
        preferences.set([
            "power": lensPower, "precision": precision, "radius": Double(snapRadius),
            "trailingZeros": trailingZeros, "arrowStep": arrowStep.rawValue,
            "hotKey": globalShortcut, "liveHotKey": globalLiveShortcut, "meterOnTop": meter.onTop,
            "straighten": straighten, "rulers": rulers,
            "labels": showLabels, "snap": snap, "lens": loupe, "liveLens": liveLoupe,
            "outlines": showEdgeHint
        ], forKey: "RulerPreferences")
    }

    func number(_ value: CGFloat?, signed: Bool = false) -> String {
        Readout.number(value, digits: precision, signed: signed, padded: trailingZeros)
    }

    func angleText(_ mark: AngleMark) -> String {
        caption(mark.degrees, estimated: false, includeUnit: false) + "°"
    }

    /// A rounded length is a display preference. Keep fractional positions
    /// visible so a quarter-pixel nudge never looks like a missed keypress.
    func coordinate(_ value: CGFloat) -> String {
        let formatted = number(value)
        if Double(formatted) == Double(value) { return formatted }
        let detailed = Readout.number(value, digits: 6)
        return Double(detailed) == Double(value) ? detailed : "≈" + detailed
    }

    func caption(_ value: CGFloat?, estimated: Bool? = nil, signed: Bool = false, includeUnit: Bool = true) -> String {
        guard let value else { return "—" }
        let needsScale = estimated ?? board.current.estimatesScale(for: unit)
        let approximate = needsScale || Readout.isRounded(value, digits: precision)
        let marker = approximate ? (includeUnit ? "≈ " : "≈") : ""
        return marker + (includeUnit ? display(value, signed: signed) : number(value, signed: signed))
    }

    /// A length uses only its own source. A difference may also depend on an
    /// unverified reference on a different image, or on a target's unit.
    func lengthText(_ line: Reading, includeUnit: Bool = true) -> String {
        let estimate = board.picture(line.source)?.estimatesScale(for: unit) == true
        return caption(board.length(line, in: unit), estimated: estimate, includeUnit: includeUnit)
    }

    func differenceText(_ value: CGFloat, for line: Reading, includeUnit: Bool = true) -> String {
        let estimate = board.scaleToVerify(for: line, in: unit) != nil
        return caption(value, estimated: estimate, signed: true, includeUnit: includeUnit)
    }

    func display(_ value: CGFloat?, in alternate: RulerUnit? = nil, signed: Bool = false) -> String {
        Readout.length(value, unit: alternate ?? unit, digits: precision, signed: signed, padded: trailingZeros)
    }

    func cycleUnit() {
        let units: [RulerUnit] = [.point, .pixel, .css]
        let current = units.firstIndex(of: unit) ?? -1
        selectUnit(units[(current + 1) % units.count])
    }

    func selectUnit(_ newUnit: RulerUnit) {
        guard live == nil || !newUnit.isPhysical else { return }
        if newUnit.isPhysical && board.current.calibration.pixelsPerInch == nil {
            guard !inOverlay else { return }
            calibrationPurpose = .switchUnit(newUnit)
            sheet = .calibration
        } else {
            unit = newUnit
        }
    }

    // A missing physical scale can belong to a reference on a different image.
    // Offer that line for calibration without moving the current selection.
    var calibrationReading: Reading? {
        if case .compareReference(let reference) = calibrationPurpose { return reference }
        return board.selected
    }
    var calibrationUnit: RulerUnit {
        switch calibrationPurpose {
        case .switchUnit(let choice), .compareTarget(let choice): choice
        default: unit
        }
    }
    var calibrationPicture: Picture {
        calibrationReading.flatMap { board.picture($0.source) } ?? board.current
    }

    func verifyScale(for reading: Reading) {
        guard ready, board.picture(reading.source) != nil else { return }
        calibrationPurpose = .compareReference(reading)
        sheet = .calibration
    }

    func calibrateToCompare(_ item: Reading) {
        if unit.isPhysical, board.current.calibration.pixelsPerInch != nil,
           let reference = board.journal.reference(for: item.id),
           board.scale(reference.source)?.pixelsPerInch == nil {
            calibrationPurpose = .compareReference(reference)
        } else if let goal = board.journal.target, goal.unit.isPhysical, !unit.isPhysical {
            // The target needs a PPI. Keep the display unit chosen by the user.
            calibrationPurpose = .compareTarget(goal.unit)
        }
        sheet = .calibration
    }

    func applyCalibration(_ scale: Calibration, confirmingPoints: Bool) {
        board.updateScale(scale, for: calibrationPicture.id, confirmingPoints: confirmingPoints)
        if case .switchUnit(let choice) = calibrationPurpose, scale.pixelsPerUnit(choice) != nil {
            unit = choice
        }
    }

    func resetStudy() {
        meter.screen = .workspace
        if !isPractice { personal?.savedUnit = unit }
        withMutation(keyPath: \.practice) { loadedStudy = SpacingStudy.make(text: text) }
        isPractice = true
        showingTips = true
        unit = .point
        inspector = true
    }

    func showStudyDifference() {
        let (a, b) = studyPair
        let raster = practice.current.raster
        if a == nil { practice.add(SpacingStudy.measure(0, on: raster), name: SpacingStudy.names[0], studyLabel: true) }
        if b == nil { practice.add(SpacingStudy.measure(1, on: raster), name: SpacingStudy.names[1], studyLabel: true) }
        let pair = studyPair
        if let reference = pair.0, let other = pair.1 {
            if practice.journal.target == nil, practice.journal.reference(for: other.id)?.id != reference.id {
                practice.setReference(reference.id)
            }
            practice.select(other.id)
        }
        inspector = true
        if unit != .pixel && unit != .point { unit = .point }
        if let canvas, canvas.compact { canvas.focusMeter() }
        else { canvas?.fit() }
    }

    func showMain() {
        backgroundMeter.dismiss()
        if let mainWindow {
            if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
            mainWindow.makeKeyAndOrderFront(nil)
        } else { revealMain?() }
        NSApp.activate(ignoringOtherApps: true)
    }

    func show(_ newSheet: Sheet) {
        if live != nil { liveControl.finish() }
        if inOverlay { capture.finish() }
        showMain()
        sheet = newSheet
    }

    func announce(_ message: String, symbol: String = "checkmark", duration: Duration = .seconds(1.7)) {
        toastTask?.cancel()
        toastSymbol = symbol
        toast = message
        toastTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: duration) } catch { return }
            self?.toast = nil
        }
    }

    /// A pinned line belongs to its own group. A manually entered target
    /// can still be used when rechecking another window against the same spec.
    var nextGroupTarget: TargetLength? {
        isPractice ? loadedStudy?.journal.target : personal?.journal.target
    }

    /// Delay creation until the first real drop. Opening or canceling a
    /// two-click measurement must leave the previous page and its undo intact.
    func beginDesktopGroup(with picture: Picture) -> Bool {
        let reference = nextGroupTarget
        if let personal, !isPractice { personal.savedUnit = unit }
        var updated = retiringCurrent()
        guard canKeep(picture, alongside: updated) else { return false }
        groupNumber += 1
        let next = Board(picture)
        next.groupNumber = groupNumber
        if let reference { next.setTarget(reference) }
        if unit.isPhysical && picture.calibration.pixelsPerInch == nil { unit = .point }
        next.savedUnit = unit
        updated.append(.open(next))
        sets = updated
        isPractice = false
        return true
    }

    /// If compression fails the original stays open. No history or pixels
    /// are dropped and a refused addition cannot strand the active document.
    private func retiringCurrent() -> [WorkspaceSet] {
        var result = sets
        if let previous = personal, previous.groupNumber != nil || previous.libraryCopy,
           let packed = try? Board.Packed(previous) {
            result[result.count - 1] = .packed(packed)
        }
        return result
    }

    private func canKeep(_ picture: Picture, alongside others: [WorkspaceSet]) -> Bool {
        let decoded = others.reduce(0) { $0 + ($1.active?.bytes ?? 0) }
        if decoded + picture.raster.byteCount > Board.imageBudget {
            showMain()
            notice = Notice(title: text("Close an image first"),
                            message: text("The open images are using the 384 MB workspace budget. Close an old image from the source menu, then try again."))
            return false
        }
        return true
    }

    @discardableResult
    func accept(_ picture: Picture, select: Bool = true) -> Bool {
        guard canKeep(picture, alongside: sets) else { return false }
        var unique = picture
        if let existing = personal?.pictures.map(\.name) {
            var number = 2
            while existing.contains(unique.name) {
                unique.name = picture.name + " " + String(number)
                number += 1
            }
        }
        if let personal {
            personal.append(unique, select: select)
        } else {
            let newBoard = Board(unique)
            if let goal = loadedStudy?.journal.target { newBoard.setTarget(goal) }
            sets.append(.open(newBoard))
        }
        isPractice = false
        if unit.isPhysical && unique.calibration.pixelsPerInch == nil { unit = .point }
        return true
    }

    func closePicture() {
        guard !isPractice, let personal else { return }
        if personal.pictures.count == 1 { closeSet() }
        else { personal.closeCurrent() }
    }

    func showStudy() {
        meter.screen = .workspace
        if !isPractice { personal?.savedUnit = unit }
        isPractice = true
        showingTips = true
        unit = practice.savedUnit
    }

    func activate(_ entry: WorkspaceSet) {
        guard let current = sets.first(where: { $0.id == entry.id }) else { return }
        do { activate(try current.open()) }
        catch { notice = Notice(title: text("Couldn’t open this screen"), message: text.errorMessage(error)) }
    }

    func activate(_ next: Board) {
        if hasDocument { board.savedUnit = unit }
        var updated = personal?.id == next.id ? sets : retiringCurrent()
        updated.removeAll { $0.id == next.id }
        updated.append(.open(next))
        sets = updated
        meter.screen = .workspace
        unit = next.savedUnit
        isPractice = false
    }

    func restore(_ file: MeasurementSet, title: String, libraryCopy: Bool = false) {
        let next = Board(file, title: title)
        next.libraryCopy = libraryCopy
        var count = 1
        while sets.contains(where: { $0.title == next.title }) {
            count += 1
            next.title = title + " " + String(count)
        }
        activate(next)
    }

    func closeSet() {
        guard !isPractice, !sets.isEmpty else { return }
        guard sets.count > 1 else { forgetPersonal(); return }
        do {
            let previous = try sets[sets.count - 2].open()
            sets.replaceSubrange((sets.count - 2)..<sets.count, with: [.open(previous)])
            unit = previous.savedUnit
        } catch {
            notice = Notice(title: text("Couldn’t open this screen"), message: text.errorMessage(error))
        }
    }

    func forgetPersonal() {
        isPractice = true
        sets.removeAll()
        groupNumber = 0
        meter.screen = .stopped
        meter.compact = true
        unit = .point
    }
}
