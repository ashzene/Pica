import SwiftUI

@main
struct PicaApp: App {
    @NSApplicationDelegateAdaptor(SaveLifecycle.self) private var saveLifecycle
    @State private var model = RulerModel()

    var body: some Scene {
        Window("Pica", id: "workspace") {
            Workbench(model: model)
                .onAppear { saveLifecycle.model = model }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: MeterState.width, height: MeterState.height)
        .windowToolbarStyle(.unified)
        .commands { PicaCommands(model: model) }

        Settings {
            Preferences(model: model)
        }
        MenuBarExtra("Pica", systemImage: "ruler") {
            MenuBarControls(model: model)
        }
    }
}

struct MenuBarControls: View {
    @Bindable var model: RulerModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.inOverlay {
            Button("Done") { model.finishScreenMeasurement() }
        } else {
            Button(model.shortcutRegistered ? "Measure Screen     ⌃⌥M" : "Measure Screen") { model.capture.begin() }
                .disabled(!model.ready)
            Button("Choose Window or Display…") { model.capture.choose() }.disabled(!model.ready)
            CaptureDelay(selection: $model.delay)
            Divider()
            Button("Show Pica") { openWindow(id: "workspace"); model.showMain() }
            Button("Open…") { model.openImage() }.disabled(!model.ready)
            SettingsLink().disabled(!model.ready)
        }
        Divider()
        Button("Quit Pica") { NSApp.terminate(nil) }
    }
}

struct PicaCommands: Commands {
    @Bindable var model: RulerModel
    var board: Board { model.board }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Measurement…") { model.show(.newMeasurement) }
                .keyboardShortcut("n").disabled(!model.ready)
            Button("Open…") { model.openImage() }
                .keyboardShortcut("o").disabled(!model.ready)
            Button("Measure Screen") { model.capture.begin() }
                .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(!model.ready)
            Button("Choose Window or Display…") { model.capture.choose() }.disabled(!model.ready)
            CaptureDelay(selection: $model.delay).disabled(!model.ready)
            Divider()
            Button("Save Measurement Set…") { model.saveMeasurementSet() }
                .keyboardShortcut("s").disabled(!model.canRequestSave)
            Button("Export Marked Image…") { model.save(csv: false) }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!model.ready || board.visible.isEmpty)
            Button("Export Measurements…") { model.save(csv: true) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!model.ready || board.journal.readings.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            Button(board.history.undoScale && model.sheet == nil ? "Undo Image Scale" : "Undo") {
                if !sendToEditor(Selector(("undo:"))) { model.canvas?.cancelDraft(); board.undo() }
            }.keyboardShortcut("z").disabled(!board.canUndo && model.sheet == nil)
            Button(board.history.redoScale && model.sheet == nil ? "Redo Image Scale" : "Redo") {
                if !sendToEditor(Selector(("redo:"))) { model.canvas?.cancelDraft(); board.redo() }
            }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!board.canRedo && model.sheet == nil)
        }
        // Leave standard editing actions on the AppKit responder chain, including
        // native open/save panels, text fields and their field editors.
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Copy Details") { model.copy(.detail) }.keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(board.selected == nil || model.sheet != nil)
            Button("Copy Table") { model.copy(.table) }.keyboardShortcut("c", modifiers: [.command, .option])
                .disabled(board.journal.readings.isEmpty || model.sheet != nil)
            Button("Copy Pixel Color") { model.copy(.color) }.keyboardShortcut("k", modifiers: [.command, .shift])
                .disabled(model.sheet != nil)
            Divider()
            Button("Clear Measurements") { board.clear() }.disabled(board.journal.readings.isEmpty || model.sheet != nil)
        }
        CommandMenu("Measure") {
            Menu("Unit") { UnitPicker(model: model) }.disabled(model.sheet != nil)
            Menu("Precision") { PrecisionMenu(model: model) }.disabled(model.sheet != nil)
            Button("Image Scale…") { model.show(.calibration) }.keyboardShortcut("i").disabled(!model.ready)
            Button("Edit Endpoints…") { model.show(.endpoints) }
                .keyboardShortcut("e").disabled(!model.ready || board.selected == nil)
            Button("Start at Midpoint") { model.canvas?.beginAtMidpoint() }.disabled(board.selected == nil || model.sheet != nil)
            Button("Use Selected as Reference") { board.setReference(board.selected?.id) }
                .disabled(board.selected == nil || model.sheet != nil)
            Button("Set Target Length…") { model.show(.target) }
                .keyboardShortcut("t", modifiers: [.command, .shift]).disabled(!model.ready)
            Button("Compare with Previous") { board.setReference(nil) }
                .disabled(board.journal.fixedID == nil && board.journal.target == nil)
            Divider()
            Toggle("Snap to Edges and Midpoints", isOn: $model.snap)
            Toggle("Show Loupe", isOn: $model.loupe)
            Picker("Loupe Zoom", selection: $model.lensPower) {
                ForEach([6, 12, 20, 32], id: \.self) { power in Text(String(power) + "×").tag(power) }
            }
            Toggle("Show Labels", isOn: $model.showLabels)
            Toggle("Show Coordinate Rulers", isOn: $model.rulers)
            Divider()
            Button("Measure Full Screen") { model.capture.expandCurrent() }
                .keyboardShortcut("f", modifiers: [.command, .shift]).disabled(!model.ready)
        }
        CommandGroup(after: .toolbar) {
            Button("Compact Meter") { model.showMeter(true) }
                .keyboardShortcut("1").disabled(!model.ready || model.meter.compact)
            Button("Expand to Compare") { model.showMeter(false) }
                .keyboardShortcut("2").disabled(!model.ready || !model.meter.compact)
            Toggle("Keep Meter on Top", isOn: Binding(get: { model.meter.onTop }, set: { model.meter.onTop = $0 }))
            Divider()
            Button(model.inspector && !model.meter.compact ? "Hide Inspector" : "Show Inspector") {
                if model.meter.compact { model.showMeter(false) } else { model.inspector.toggle() }
            }
                .keyboardShortcut("i", modifiers: [.option, .command])
            Menu("Measurement Sets") {
                Button { model.showStudy() } label: {
                    if model.isPractice { Label("Spacing Study", systemImage: "checkmark") }
                    else { Text("Spacing Study") }
                }
                if !model.sets.isEmpty { Divider() }
                ForEach(model.sets.reversed()) { set in
                    Button { model.activate(set) } label: {
                        if set === board { Label(set.title, systemImage: "checkmark") }
                        else { Text(set.title) }
                    }
                }
            }.disabled(!model.ready)
            Button("Previous Image") { board.moveImage(by: -1) }
                .keyboardShortcut("[").disabled(!model.ready || board.pictureIndex == 0)
            Button("Next Image") { board.moveImage(by: 1) }
                .keyboardShortcut("]").disabled(!model.ready || board.pictureIndex + 1 >= board.pictures.count)
            Divider()
            Button("Zoom In") { model.canvas?.zoom(factor: 1.25) }.keyboardShortcut("=")
            Button("Zoom Out") { model.canvas?.zoom(factor: 0.8) }.keyboardShortcut("-")
            Button("Fit to Window") { model.canvas?.fit() }.keyboardShortcut("0")
            Button("Zoom to Line") { model.canvas?.zoomToSelection() }.disabled(board.selected == nil)
        }
        CommandGroup(replacing: .help) {
            Button("Pica Help") { model.show(.help) }.keyboardShortcut("/", modifiers: [.command, .shift])
            Button("Reset Spacing Study") { model.resetStudy(); model.showMain() }.disabled(!model.ready)
        }
    }

    private func sendToEditor(_ action: Selector) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return model.sheet != nil }
        if action == Selector(("undo:")) { editor.undoManager?.undo() }
        else if action == Selector(("redo:")) { editor.undoManager?.redo() }
        else { NSApp.sendAction(action, to: editor, from: nil) }
        return true
    }
}
