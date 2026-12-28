import SwiftUI

@main
struct PicaApp: App {
    @NSApplicationDelegateAdaptor(SaveLifecycle.self) private var saveLifecycle
    @State private var model = RulerModel(startOnDesktop: true)

    var body: some Scene {
        Window("Pica", id: "workspace") {
            Workbench(model: model)
                .environment(\.locale, model.text.locale)
                .onReceive(NotificationCenter.default.publisher(for: NSLocale.currentLocaleDidChangeNotification)) { _ in
                    model.systemLanguageChanged(Locale.preferredLanguages)
                }
                .onAppear { saveLifecycle.model = model }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: MeterState.desktopSize.width, height: MeterState.desktopSize.height)
        .windowToolbarStyle(.unifiedCompact)
        .commands { PicaCommands(model: model) }

        Window("Pica Library", id: "library") {
            LibraryView(model: model)
                .environment(\.locale, model.text.locale)
        }
        .defaultSize(width: 960, height: 618)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .windowToolbarStyle(.unified)

        Settings {
            Preferences(model: model)
                .environment(\.locale, model.text.locale)
        }
        MenuBarExtra {
            MenuBarControls(model: model)
                .environment(\.locale, model.text.locale)
        } label: {
            Image(nsImage: MenuRuler.image)
                .renderingMode(.template)
                .accessibilityLabel(Text(verbatim: "Pica"))
        }
    }
}

/// Keep both names visible so that the way back is legible in either language.
struct LanguagePicker: View {
    @Bindable var model: RulerModel

    var body: some View {
        Picker(selection: $model.language) {
            Text(model.text("Follow System")).tag(InterfaceLanguage.system)
            Text(verbatim: "简体中文").tag(InterfaceLanguage.simplifiedChinese)
            Text(verbatim: "English").tag(InterfaceLanguage.english)
        } label: {
            Label { Text(verbatim: "语言 / Language") } icon: { Image(systemName: "globe") }
        }
        .pickerStyle(.menu)
    }
}

struct MenuBarControls: View {
    @Bindable var model: RulerModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let live = model.live {
            if live.isDesktop {
                Button(MeterAction.switchMouse.title(through: live.passesClicks, popup: live.meterPopup != nil, text: model.text) +
                       (model.liveShortcutRegistered ? "     " + ScreenShortcut.Command.live.keyLabel : "")) { model.liveControl.toggle() }
                    .disabled(live.isStarting)
                Button(MeterAction.freeze.title(through: live.passesClicks, held: live.isHoldingImage, text: model.text) +
                       (model.shortcutRegistered ? "     " + ScreenShortcut.Command.freeze.keyLabel : "")) {
                    model.liveControl.freezePopup()
                }.disabled(live.previewing || live.isStarting)
                if !live.isHoldingImage {
                    Button(model.text(live.popupCountdown == nil ? "Freeze in 3s" : "Cancel")) {
                        model.liveControl.togglePopupTimer()
                    }.disabled(live.previewing || live.isStarting)
                }
                Button(model.text("Save Screen to Library") + "     ⌘S") { model.liveControl.saveScreen() }
                    .disabled(!model.canSaveScreen)
            }
            Button(model.text("End Live Measure")) { model.liveControl.finish() }
            Button(model.text("Move Meter")) { model.liveControl.moveMeter() }
            SettingsLink { Text(model.text("Settings…")) }
        } else if model.inOverlay {
            Button(model.text("Done")) { model.finishScreenMeasurement() }
        } else {
            Button(model.text("Live Measure") + (model.liveShortcutRegistered ? "     " + ScreenShortcut.Command.live.keyLabel : "")) { model.liveControl.begin() }
                .disabled(!model.ready)
            Button(model.text("Freeze Screen") + (model.shortcutRegistered ? "     " + ScreenShortcut.Command.freeze.keyLabel : "")) { model.capture.begin() }
                .disabled(!model.ready)
            Divider()
            Button(model.text("Show Pica")) { openWindow(id: "workspace"); model.showMain() }
            Button(model.text("Open…")) { model.openImage() }.disabled(!model.ready)
            LanguagePicker(model: model)
            SettingsLink { Text(model.text("Settings…")) }.disabled(!model.ready)
        }
        Divider()
        Button(model.text("Pica Library") + "     ⌘3") {
            if model.library.reveal == nil { model.library.reveal = { [openWindow] in openWindow(id: "library") } }
            model.showLibrary()
        }.disabled(!model.canShowLibrary)
        Divider()
        Button(model.text("Quit Pica")) { NSApp.terminate(nil) }
    }
}

struct PicaCommands: Commands {
    @Bindable var model: RulerModel
    var board: Board { model.board }
    var canEdit: Bool { !model.library.isKey && model.hasDocument && model.ready }
    var nextAction: String {
        guard let live = model.live else { return model.text("Start Measuring") }
        guard live.isDesktop else { return model.text("End Live Measure") }
        return MeterAction.switchMouse.title(through: live.passesClicks, popup: live.meterPopup != nil, text: model.text)
    }

    var body: some Commands {
        CommandGroup(after: .appSettings) {
            LanguagePicker(model: model)
        }
        CommandGroup(replacing: .newItem) {
            Button(model.text("New Measurement…")) { model.show(.newMeasurement) }
                .keyboardShortcut("n").disabled(!canEdit)
            Button(model.text("Open…")) {
                if model.live != nil { model.liveControl.finish() }
                model.openImage()
            }.keyboardShortcut("o").disabled(!model.ready && model.live?.dragging != false)
            Button(nextAction) { model.liveControl.toggle() }
                .keyboardShortcut("l", modifiers: [.command, .shift]).disabled(!model.ready && model.live == nil)
            if model.live != nil {
                Button(model.text("End Live Measure")) { model.liveControl.finish() }
            }
            if let live = model.live, live.isDesktop {
                Button(model.text(live.isHoldingImage ? "Go Live" : "Freeze Screen")) { model.liveControl.freezePopup() }
                    .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(live.previewing || live.isStarting)
            } else {
                Button(model.text("Freeze Screen")) { model.capture.begin() }
                    .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(!model.ready)
            }
            CaptureDelay(model: model).disabled(!model.ready)
            Divider()
            if model.library.isKey {
                Button(model.text("Export to Desktop…")) { model.library.exportSelected(text: model.text) }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.library.preview == nil || model.library.busy)
            } else if model.live?.isDesktop == true {
                Button(model.text("Save Screen to Library")) { model.liveControl.saveScreen() }
                    .keyboardShortcut("s").disabled(!model.canSaveScreen)
                Button(model.text("Save Measurement Set…")) { model.saveMeasurementSet() }
                    .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(!model.canRequestSave)
            } else if model.prefersLibrarySave {
                Button(model.text("Save to Library")) { model.saveReviewedScreen() }
                    .keyboardShortcut("s").disabled(!model.canSaveReviewedScreen)
                Button(model.text("Save Measurement Set…")) { model.saveMeasurementSet() }
                    .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(!model.canRequestSave)
                Button(model.text("Export Marked Image…")) { model.save(csv: false) }
                    .disabled(!canEdit || board.visible.isEmpty)
            } else {
                Button(model.text("Save Measurement Set…")) { model.saveMeasurementSet() }
                    .keyboardShortcut("s").disabled(!model.canRequestSave)
                Button(model.text("Export Marked Image…")) { model.save(csv: false) }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(!canEdit || board.visible.isEmpty)
            }
            Button(model.text("Export Measurements…")) { model.save(csv: true) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!canEdit || board.journal.readings.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(model.text(canEditLive && board.history.undoScale && model.sheet == nil ? "Undo Image Scale" : "Undo")) {
                if !sendToEditor(Selector(("undo:"))) { model.canvas?.cancelDraft(); board.undo() }
            }.keyboardShortcut("z").disabled(!canEditLive || (!board.canUndo && model.sheet == nil))
            Button(model.text(canEditLive && board.history.redoScale && model.sheet == nil ? "Redo Image Scale" : "Redo")) {
                if !sendToEditor(Selector(("redo:"))) { model.canvas?.cancelDraft(); board.redo() }
            }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!canEditLive || (!board.canRedo && model.sheet == nil))
        }
        // Leave standard editing actions on the AppKit responder chain, including
        // native open/save panels, text fields and their field editors.
        CommandGroup(after: .pasteboard) {
            Divider()
            Button(model.text("Copy Details")) { model.copy(.detail) }.keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(!canEditLive || board.selected == nil || model.sheet != nil)
            Button(model.text("Copy Table")) { model.copy(.table) }.keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(!canEditLive || board.journal.readings.isEmpty || model.sheet != nil)
            Button(model.text("Copy Pixel Color")) { model.copy(.color) }.keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(model.sheet != nil || (!model.hasDocument && model.live == nil))
            Divider()
            if let live = model.live {
                Button(model.text("Clear Onscreen Lines")) { live.clearInk(); model.liveControl.refresh() }
                    .disabled(!live.hasInk || live.dragging)
            } else {
                Button(model.text("Clear Measurements")) { board.clear() }.disabled(!model.hasDocument || board.journal.readings.isEmpty || model.sheet != nil)
            }
        }
        CommandMenu(model.text("Measure")) {
            Menu(model.text("Unit")) { UnitPicker(model: model) }.disabled(model.sheet != nil)
            Menu(model.text("Precision")) { PrecisionMenu(model: model) }.disabled(model.sheet != nil)
            Button(model.text("Image Scale…")) { model.show(.calibration) }.keyboardShortcut("i").disabled(!canEdit)
            Button(model.text("Edit Endpoints…")) { model.show(.endpoints) }
                .keyboardShortcut("e").disabled(!canEdit || board.selected == nil)
            ForEach(LineAnchor.allCases, id: \.self) { anchor in
                if let live = model.live {
                    Button(anchor.label(model.text)) { model.liveControl.continueLine(at: anchor) }
                        .disabled(live.passesClicks || live.previewing || !live.hasInk || model.library.isKey)
                } else {
                    Button(anchor.label(model.text)) { model.canvas?.beginLine(at: anchor) }
                        .disabled((!canEdit && !model.inOverlay) || model.sheet != nil ||
                                  model.library.isKey || model.canvas?.canBeginLine != true)
                }
            }
            Button(model.text("Use Selected as Reference")) { board.setReference(board.selected?.id) }
                .disabled(!canEditLive || board.selected == nil || model.sheet != nil)
            Button(model.text("Set Target Length…")) { model.show(.target) }
                .keyboardShortcut("t", modifiers: [.command, .shift]).disabled(!canEdit)
            Button(model.text("Compare with Previous")) { board.setReference(nil) }
                .disabled(!canEditLive || (board.journal.fixedID == nil && board.journal.target == nil))
            Divider()
            Toggle(model.text("Snap to Edges and Midpoints"), isOn: $model.snap)
            if model.live != nil {
                Toggle(model.text("Loupe by Pointer"), isOn: $model.liveLoupe)
            } else {
                Toggle(model.text("Show Loupe"), isOn: $model.loupe)
            }
            Picker(model.text("Loupe Zoom"), selection: $model.lensPower) {
                ForEach(MeterState.loupePowers, id: \.self) { power in Text(String(power) + "×").tag(power) }
            }
            Toggle(model.text("Show Labels"), isOn: $model.showLabels)
            Toggle(model.text("Show Coordinate Rulers"), isOn: $model.rulers)
            Divider()
            Button(model.text("Measure Full Screen")) { model.capture.expandCurrent() }
                .keyboardShortcut("f", modifiers: [.command, .shift]).disabled(!canEdit)
        }
        CommandGroup(after: .toolbar) {
            Button(model.text("Compact Meter")) { model.showMeter(true) }
                .keyboardShortcut("1").disabled(!model.ready || model.meter.compact)
            Button(model.text("Expand to Compare")) { model.showMeter(false) }
                .keyboardShortcut("2").disabled(!model.hasDocument || (!model.ready && (model.live == nil || model.live?.dragging == true)) || !model.meter.compact)
            Button(model.text("Pica Library")) { model.showLibrary() }
                .keyboardShortcut("3").disabled(!model.canShowLibrary)
            Toggle(model.text("Keep Meter on Top"), isOn: Binding(get: { model.meter.onTop }, set: { model.meter.onTop = $0 }))
            Divider()
            Button(model.text(model.inspector && !model.meter.compact ? "Hide Inspector" : "Show Inspector")) {
                if model.meter.compact { model.showMeter(false) } else { model.inspector.toggle() }
            }
                .keyboardShortcut("i", modifiers: [.option, .command]).disabled(!model.hasDocument)
            Menu(model.text("Measurement Sets")) {
                Button { model.showStudy() } label: {
                    if model.hasDocument && model.isPractice { Label(model.text("Spacing Study"), systemImage: "checkmark") }
                    else { Text(model.text("Spacing Study")) }
                }
                if !model.sets.isEmpty { Divider() }
                ForEach(model.sets.reversed()) { set in
                    Button { model.activate(set) } label: {
                        if set.id == board.id { Label(model.setSummary(set), systemImage: "checkmark") }
                        else { Text(model.setSummary(set)) }
                    }
                }
            }.disabled(!model.ready)
            Button(model.text("Previous Image")) { board.moveImage(by: -1) }
                .keyboardShortcut("[").disabled(!canEdit || board.pictureIndex == 0)
            Button(model.text("Next Image")) { board.moveImage(by: 1) }
                .keyboardShortcut("]").disabled(!canEdit || board.pictureIndex + 1 >= board.pictures.count)
            Divider()
            Button(model.text("Zoom In")) {
                if model.live != nil || model.inOverlay || model.meter.screen != .workspace { model.stepMagnification(up: true) }
                else { model.canvas?.zoom(factor: 1.25) }
            }.keyboardShortcut("+")
            Button(model.text("Zoom Out")) {
                if model.live != nil || model.inOverlay || model.meter.screen != .workspace { model.stepMagnification(up: false) }
                else { model.canvas?.zoom(factor: 0.8) }
            }.keyboardShortcut("-")
            Button(model.text("Fit to Window")) { model.canvas?.fit() }.keyboardShortcut("0").disabled(model.live != nil)
            Button(model.text("Zoom to Line")) { model.canvas?.zoomToSelection() }.disabled(!model.hasDocument || board.selected == nil || model.live != nil)
            Button(model.text("Zoom to All Lines")) { model.canvas?.zoomToAllLines() }
                .disabled(!canEdit || model.meter.compact || board.visible.isEmpty)
        }
        CommandGroup(replacing: .help) {
            Button(model.text("Pica Help")) { model.show(.help) }.keyboardShortcut("/", modifiers: [.command, .shift])
            Button(model.text("Try Live Measure on the Sample")) { model.liveControl.tryStudy() }.disabled(!model.ready)
            Button(model.text("Reset Spacing Study")) { model.resetStudy(); model.showMain() }.disabled(!model.ready)
        }
    }

    private var canEditLive: Bool { !model.library.isKey && model.hasDocument && (model.live?.canSave ?? true) }

    private func sendToEditor(_ action: Selector) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return model.sheet != nil }
        if action == Selector(("undo:")) { editor.undoManager?.undo() }
        else if action == Selector(("redo:")) { editor.undoManager?.redo() }
        else { NSApp.sendAction(action, to: editor, from: nil) }
        return true
    }
}
