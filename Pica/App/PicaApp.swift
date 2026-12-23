import SwiftUI

@main
struct PicaApp: App {
    @State private var model = RulerModel()

    var body: some Scene {
        Window("Pica", id: "workspace") {
            Workbench(model: model)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1080, height: 666)
        .windowToolbarStyle(.unified)
        .commands { PicaCommands(model: model) }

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
            Button("Done") { model.capture.finish() }
        } else {
            Button(model.shortcutRegistered ? "Measure Screen     ⌃⌥M" : "Measure Screen") { model.capture.begin() }
                .disabled(!model.ready)
            Button("Choose Window or Display…") { model.capture.choose() }.disabled(!model.ready)
            Picker("Delay", selection: $model.delay) {
                Text("No Delay").tag(0)
                Text("3 Seconds").tag(3)
                Text("5 Seconds").tag(5)
            }
            Divider()
            Button("Show Pica") { openWindow(id: "workspace"); model.showMain() }
            Button("Open Image…") { model.openImage() }.disabled(!model.ready)
            Button("Settings…") { model.show(.preferences) }.disabled(!model.ready)
        }
        Divider()
        Button("Quit Pica") { NSApp.terminate(nil) }
    }
}

struct PicaCommands: Commands {
    @Bindable var model: RulerModel
    var board: Board { model.board }

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") { model.show(.preferences) }
                .keyboardShortcut(",").disabled(!model.ready)
        }
        CommandGroup(replacing: .newItem) {
            Button("New Measurement…") { board.select(nil); model.show(.endpoints) }
                .keyboardShortcut("n").disabled(!model.ready)
            Button("Open Image…") { model.openImage() }
                .keyboardShortcut("o").disabled(!model.ready)
            Button("Measure Screen") { model.capture.begin() }
                .keyboardShortcut("m", modifiers: [.command, .shift]).disabled(!model.ready)
            Button("Choose Window or Display…") { model.capture.choose() }.disabled(!model.ready)
            Divider()
            Button("Export Marked Image…") { model.save(csv: false) }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!model.ready || board.visible.isEmpty)
            Button("Export Measurements…") { model.save(csv: true) }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!model.ready || board.journal.readings.isEmpty)
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Undo") {
                if !sendToEditor(Selector(("undo:"))) { model.canvas?.cancelDraft(); board.undo() }
            }.keyboardShortcut("z").disabled(!board.canUndo && model.sheet == nil)
            Button("Redo") {
                if !sendToEditor(Selector(("redo:"))) { model.canvas?.cancelDraft(); board.redo() }
            }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(!board.canRedo && model.sheet == nil)
        }
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { _ = sendToEditor(#selector(NSText.cut(_:))) }.keyboardShortcut("x").disabled(model.sheet == nil)
            Button("Copy") { if !sendToEditor(#selector(NSText.copy(_:))) { model.copy(.value) } }
                .keyboardShortcut("c").disabled(board.selected == nil && model.sheet == nil)
            Button("Paste") { if !sendToEditor(#selector(NSText.paste(_:))) { model.paste() } }
                .keyboardShortcut("v")
            Button("Select All") { _ = sendToEditor(#selector(NSText.selectAll(_:))) }
                .keyboardShortcut("a").disabled(model.sheet == nil)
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
            Toggle("Snap to Edges", isOn: $model.snap)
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
            Button(model.inspector ? "Hide Inspector" : "Show Inspector") { model.inspector.toggle() }
                .keyboardShortcut("i", modifiers: [.option, .command])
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
