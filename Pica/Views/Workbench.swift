import SwiftUI

struct Workbench: View {
    @Bindable var model: RulerModel
    @Environment(\.openWindow) private var openWindow
    @State private var confirmClose = false
    @State private var confirmCloseSet = false
    @State private var confirmForget = false
    var board: Board { model.board }

    private var windowTitle: String {
        if let live = model.live {
            if live.isHoldingImage { return model.text("Frozen Frame") }
            if live.windowOnly { return model.text("Live Window") }
            if live.studyScreen != nil { return model.text("Live Practice") }
            return "Pica"
        }
        if model.meter.compact { return model.isPractice && model.meter.screen == .workspace ? model.text("Pica · Sample") : "Pica" }
        return model.text.pictureName(board.current)
    }

    private var workspace: some View {
        VStack(spacing: 0) {
            CanvasHost(model: model)
                .frame(minWidth: 440, maxWidth: .infinity, minHeight: 315, maxHeight: .infinity)
                .overlay(alignment: .bottom) { notification }
            if model.isPractice && model.showingTips {
                Divider()
                studyBar
            }
            Divider()
            footer
        }
        .frame(minWidth: 510, minHeight: 465)
        .inspector(isPresented: $model.inspector) {
            Inspector(model: model)
                .inspectorColumnWidth(min: 282, ideal: 302, max: 400)
        }
        .toolbar(id: "measurement") { toolbar }
    }

    var compactControls: some View {
        Group {
            if let live = model.live { LiveMeter(model: model, live: live) }
            else if model.meter.screen == .workspace { Meter(model: model) }
            else { DesktopStandby(model: model) }
        }
            .overlay(alignment: .bottom) { notification }
            .toolbar(removing: .title)
            .toolbar {
                if #available(macOS 26, *) {
                    ToolbarItem(placement: .navigation) {
                        Text(windowTitle).font(.headline).lineLimit(1)
                    }.sharedBackgroundVisibility(.hidden)
                    ToolbarSpacer(.flexible)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    libraryButton
                    if let live = model.live {
                        liveMenu(live)
                        if !live.isDesktop {
                            Button("Done") { model.liveControl.finish() }
                                .accessibilityLabel(model.text("Done"))
                                .help("End live measurement (Esc)")
                        }
                    } else if model.meter.screen == .workspace {
                        captureMenu
                    } else {
                        Menu {
                            Button("Open…") { model.openImage() }.disabled(!model.ready)
                            Divider()
                            LanguagePicker(model: model)
                            SettingsLink { Text(model.text("Settings…")) }
                        } label: { Label("More", systemImage: "ellipsis") }
                            .menuIndicator(.hidden).help("Measurement options")
                    }
                    if model.hasDocument { expandButton }
                }
            }
    }

    private var meterNeedsPanel: Bool {
        model.meter.compact && !model.inOverlay && model.sheet == nil && model.notice == nil &&
        (model.live?.isDesktop == true || (model.live == nil && model.meter.screen == .stopped))
    }

    var body: some View {
        Group {
            if model.meter.compact {
                compactControls
            } else {
                workspace
            }
        }
        .onChange(of: model.meter.compact, initial: true) { old, compact in
            if let window = model.mainWindow {
                model.meter.present(in: window, restore: old != compact)
                if model.live != nil { model.meter.setFloatingLevel(in: window, measuring: true) }
            }
        }
        .onChange(of: model.meter.onTop) { _, _ in
            model.savePreferences()
            if model.live == nil, let window = model.mainWindow {
                model.meter.present(in: window, restore: false)
            }
            model.backgroundMeter.sync(active: NSApp.isActive)
        }
        .navigationTitle(windowTitle)
        .navigationSubtitle(model.sets.count > 1 && !model.isPractice && !model.meter.compact ? model.setName(board) : "")
        .onOpenURL { url in model.load(files: [url]) }
        .onAppear {
            model.revealMain = { openWindow(id: "workspace") }
            model.library.reveal = { [openWindow] in openWindow(id: "library") }
            model.start()
            model.meterBecameActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if model.recordingGuide.panel != nil { model.recordingGuide.dismiss() }
            model.backgroundMeter.sync(active: true)
            model.meterBecameActive()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            model.backgroundMeter.sync(active: false)
        }
        .onChange(of: meterNeedsPanel, initial: true) { _, _ in
            model.backgroundMeter.sync(active: NSApp.isActive)
        }
        .onChange(of: model.live?.passesClicks) { _, _ in
            model.backgroundMeter.sync(active: NSApp.isActive)
        }
        .onDisappear {
            model.recordingGuide.dismiss()
            model.backgroundMeter.dismiss()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { note in
            if (note.object as? NSWindow) === model.mainWindow { model.meterBecameActive() }
        }
        .onChange(of: model.sheet) { _, next in
            if next == nil { model.restoreCanvasFocus() }
        }
        .onChange(of: model.inOverlay) { _, active in
            if !active { model.restoreCanvasFocus() }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .calibration: CalibrationEditor(model: model)
            case .endpoints: EndpointEditor(model: model)
            case .newMeasurement: EndpointEditor(model: model, adding: true)
            case .rename: RenameEditor(model: model)
            case .target: TargetEditor(model: model)
            case .help: QuickGuide(model: model)
            case .screenAccess: ScreenAccess(model: model)
            }
        }
        .alert(item: $model.notice) { item in
            Alert(title: Text(item.title), message: Text(item.message))
        }
        .alert("Close this image?", isPresented: $confirmClose) {
            Button("Cancel", role: .cancel) {}
            Button("Close Image", role: .destructive) { model.closePicture() }
        } message: { Text("This removes the image and its lines from Pica. Your original file stays untouched.") }
        .alert("Close this measurement set?", isPresented: $confirmCloseSet) {
            Button("Cancel", role: .cancel) {}
            Button("Close Set", role: .destructive) { model.closeSet() }
        } message: { Text("This releases the images in this set. Any changes since your last save will be lost.") }
        .alert("Forget all images and lines?", isPresented: $confirmForget) {
            Button("Cancel", role: .cancel) {}
            Button("Forget All", role: .destructive) { model.forgetPersonal() }
        } message: { Text("All personal measurements and images will be released from memory. Files you saved remain on disk.") }
    }

    @ViewBuilder
    var notification: some View {
        if !model.showSaveInFooter && (model.isReading || model.isSaving || model.isCapturing || model.toast != nil) {
            HStack(spacing: 8) {
                if model.isReading || model.isSaving || model.isCapturing {
                    ProgressView().controlSize(.small)
                    Text(model.text(model.isReading ? "Opening files…" : (model.isSaving ?
                        (model.savingScreen ? "Saving to Library…" : "Saving set…") : "Waiting for capture…")))
                    if model.waitingForTimer {
                        Button("Cancel") { model.capture.cancelPending() }.controlSize(.small)
                    }
                } else if let toast = model.toast {
                    Image(systemName: model.toastSymbol)
                    Text(toast).lineLimit(2)
                }
            }
            .font(.callout)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.1), radius: 5, y: 2)
            .padding(.bottom, model.live?.isDesktop == true ? 60 : 13)
            .allowsHitTesting(model.isCapturing)
        }
    }

    private var libraryButton: some View {
        Button { model.showLibrary() } label: {
            Label(model.text("Library"), systemImage: "photo.stack").labelStyle(.titleAndIcon)
        }
        .help(model.text("Open Pica Library (⌘3)"))
        .disabled(!model.canShowLibrary)
    }

    private var expandButton: some View {
        Button { model.showMeter(false) } label: {
            Label("Expand", systemImage: "arrow.up.left.and.arrow.down.right").labelStyle(.iconOnly)
        }
        .help("Show the canvas and compare measurements (⌘2)")
        .disabled(!model.ready && (model.live == nil || model.live?.dragging == true))
    }

    private var liveHint: String {
        model.text("Click two points or drag anywhere on screen (%@)", ScreenShortcut.Command.live.key(registered: model.liveShortcutRegistered))
    }

    private var liveButton: some View {
        Button { model.liveControl.begin() } label: {
            Label(model.text(model.meter.compact ? "Live" : "Live Measure"), systemImage: "ruler").labelStyle(.titleAndIcon)
        }
        .help(liveHint)
        .disabled(!model.ready)
    }

    private func liveMenu(_ live: LiveMeasurement) -> some View {
        Menu {
            if let lens = live.lens {
                let hit = lens.source.point
                Text(verbatim: "X " + model.coordinate(hit.x) + "   Y " + model.coordinate(hit.y) + " px")
                Button { model.copy(.color) } label: {
                    Text(model.text("Copy Pixel Color") + "   " + model.text.color(lens.color))
                }
                Divider()
            }
            Button("Move Meter") { model.liveControl.moveMeter() }
            if live.studyScreen == nil {
                Button(model.text(live.isHoldingImage ? "Resume Live Image" : "Hold This Frame")) {
                    model.liveControl.toggleHold()
                }.disabled(!live.canHoldImage)
            }
            if live.hasInk {
                if let last = live.lastVisibleLine, !live.passesClicks {
                    ForEach(LineAnchor.allCases, id: \.self) { anchor in
                        Button(anchor.label(model.text, line: last.tag)) {
                            model.liveControl.continueLine(at: anchor, from: last.id)
                        }
                        .disabled(live.previewing)
                    }
                }
                Button("Clear Onscreen Lines") { live.clearInk(); model.liveControl.refresh() }.disabled(live.dragging)
                Button("Save Measurement Set…") { model.saveMeasurementSet() }.disabled(!model.canRequestSave)
            }
            Divider()
            Toggle("Edge Hint  E", isOn: $model.showEdgeHint)
            Toggle("Snap to Edges and Midpoints", isOn: $model.snap)
            Toggle("Loupe by Pointer", isOn: $model.liveLoupe)
            Menu("Unit") { UnitPicker(model: model) }
            Menu("Precision") { PrecisionMenu(model: model) }
            Divider()
            LanguagePicker(model: model)
            SettingsLink { Text(model.text("Settings…")) }
        } label: { Label("More", systemImage: "ellipsis") }
        .menuIndicator(.hidden)
        .help("Measurement options")
    }

    private var captureMenu: some View {
        Menu {
            if model.meter.compact {
                Button { model.liveControl.begin() } label: { Label("Live Measure", systemImage: "ruler") }
            }
            Button { model.capture.begin() } label: { Label("Freeze Screen", systemImage: "camera.viewfinder") }
            Button("Choose Window or Display…") { model.capture.choose() }
            CaptureDelay(model: model)
            Divider()
            Button("Open…") { model.openImage() }
            Button("Paste") { model.paste() }
            Button("Measure Full Screen") { model.capture.expandCurrent() }
            if model.meter.compact {
                Divider()
                Toggle("Snap to Edges and Midpoints", isOn: $model.snap)
                Toggle("Keep Meter on Top", isOn: Binding(get: { model.meter.onTop }, set: { model.meter.onTop = $0 }))
                LanguagePicker(model: model)
                SettingsLink { Text(model.text("Settings…")) }
            }
        } label: {
            if model.meter.compact {
                Text(model.text("Live Measure"))
            } else {
                let title = model.delay > 0 ? model.text("Measure in %@s", String(model.delay)) : model.text("Freeze Screen")
                Label(title, systemImage: model.delay > 0 ? "timer" : "camera.viewfinder")
            }
        } primaryAction: {
            if model.meter.compact { model.liveControl.begin() }
            else { model.capture.begin() }
        }
        .help(model.meter.compact ? liveHint :
            model.text("%@ (%@). Open the menu for more sources.",
                         model.delay > 0 ? model.text("Measure in %@s", String(model.delay)) : model.text("Freeze Screen"),
                         ScreenShortcut.Command.freeze.key(registered: model.shortcutRegistered)))
        .disabled(!model.ready)
    }

    @ToolbarContentBuilder
    private var sources: some CustomizableToolbarContent {
        ToolbarItem(id: "library") { libraryButton }.keepVisible()
        ToolbarItem(id: "open") {
            Button { model.openImage() } label: { Label("Open", systemImage: "folder") }
                .help("Open images or measurement sets (⌘O). You can also drop or paste screenshots.")
                .disabled(!model.ready)
        }
        ToolbarItem(id: "liveMeasure") { liveButton }.keepVisible()
        ToolbarItem(id: "screen") { captureMenu }.keepVisible()
    }

    @ToolbarContentBuilder
    private var toolbar: some CustomizableToolbarContent {
        sources
        ToolbarItem(id: "unit", placement: .principal) {
            Menu {
                UnitPicker(model: model)
                Divider()
                Menu("Precision") { PrecisionMenu(model: model) }
                Button("Image Scale…") { model.sheet = .calibration }
            } label: {
                Text(model.unit.rawValue).fontWeight(.medium)
            }
            .fixedSize()
            .help("Units, precision and calibration (U)")
            .accessibilityLabel("Unit").accessibilityValue(model.unit.rawValue)
        }
        .keepVisible()
        ToolbarItem(id: "snap") {
            Toggle(isOn: $model.snap) { Label("Snap", systemImage: "scope") }
                .help("Snap to edges and midpoints (S). Hold Option to pause or G to measure a gap.")
        }
        ToolbarItem(id: "loupe") {
            Toggle(isOn: $model.loupe) { Label("Loupe", systemImage: "plus.magnifyingglass") }
                .help("Show the pixel loupe (L)")
        }
        ToolbarItem(id: "expand") {
            Button { model.capture.expandCurrent() } label: {
                Label("Expand", systemImage: "arrow.up.left.and.arrow.down.right")
            }.help("Measure this image full screen (⇧⌘F)").disabled(!model.ready)
        }
        if #available(macOS 26, *) { ToolbarSpacer(.fixed) }
        ToolbarItem(id: "compactMeter") {
            Button { model.showMeter(true) } label: {
                Label("Meter", systemImage: "pip.enter").labelStyle(.titleAndIcon)
            }
            .help("Return to the compact meter (⌘1)").disabled(!model.ready)
        }
        .keepVisible()
        ToolbarItem(id: "inspector") {
            Button { model.inspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.right")
            }.help("Show or hide measurements (⌥⌘I)")
        }
        .keepVisible()
    }

    private var studyBar: some View {
        let pair = model.studyPair
        let progress = pair.0 != nil && pair.1 != nil
        let studyScale = board.current.calibration
        let hint = model.text("The lower inset is 1 px wider. At %@, that’s %@.", board.current.densityLabel,
                              Readout.length(studyScale.convert(1, to: .point), unit: .point))
        return HStack(spacing: 13) {
            Image(systemName: progress ? "checkmark.circle.fill" : "ruler")
                .font(.system(size: 21, weight: .medium)).foregroundStyle(progress ? .green : Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.text(progress ? "One pixel apart" : (pair.0 == nil ? "Measure the two insets" : "Measure the lower inset")))
                    .font(.headline)
                Text(progress ? hint
                     : model.text(pair.0 == nil ? "Drag from the album list’s left edge to each divider."
                        : "Drag between the orange marks, or hold G there and click."))
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if progress {
                Button("Try Again") { model.resetStudy() }
            } else {
                Button("Show Me") { model.showStudyDifference() }
                    .help("Use edge detection to measure both insets")
            }
            Button { model.showingTips = false } label: { Image(systemName: "xmark").font(.caption.weight(.semibold)) }
                .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Hide practice tip")
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
        .background(.background)
    }

    private var sourceMenu: some View {
        let hasGroups = board.groupNumber != nil || model.sets.count > 1
        let singleGroup = board.groupNumber != nil && board.pictures.count == 1
        return Menu {
            if let personal = model.personal {
                if hasGroups || model.isPractice {
                    Section("Measurement Sets") {
                        ForEach(model.sets.reversed()) { set in
                            Button { model.activate(set) } label: {
                                if set.id == board.id { Label(model.setSummary(set), systemImage: "checkmark") }
                                else { Text(model.setSummary(set)) }
                            }
                        }
                    }
                }
                if personal.pictures.count > 1 || (!hasGroups && !model.isPractice) {
                    Divider()
                    ForEach(personal.pictures) { picture in
                        Button {
                            if model.isPractice { model.activate(personal) }
                            personal.show(picture.id)
                        } label: {
                            if picture.id == board.currentID { Label(model.text.pictureName(picture), systemImage: "checkmark") }
                            else { Text(model.text.pictureName(picture)) }
                        }
                    }
                }
                Divider()
                if !model.isPractice {
                    if !singleGroup {
                        Button("Close Image…") {
                            if board.visible.isEmpty { model.closePicture() } else { confirmClose = true }
                        }
                    }
                    if board.groupNumber != nil || (model.sets.count > 1 && board.pictures.count > 1) {
                        Button("Close Measurement Set…") { confirmCloseSet = true }
                    }
                }
                if model.sets.count > 1 || personal.pictures.count > 1 || model.isPractice {
                    Button("Forget All Images…") { confirmForget = true }
                }
                Divider()
            }
            Button("Spacing Study") { model.showStudy() }
        } label: {
            if board.groupNumber != nil {
                Label(model.setSummary(.open(board)), systemImage: "rectangle.stack")
                    .monospacedDigit().lineLimit(1)
            } else {
                let count = board.pictures.count
                let title = count > 1 ? model.text("Image %@ of %@", String(board.pictureIndex + 1), String(count)) : board.current.sizeLabel
                Label(title, systemImage: model.isPractice ? "photo" : "photo.stack").monospacedDigit().lineLimit(1)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(model.text(hasGroups ? "%@ · Switch between measurement sets" : "%@ · Switch images (⌘[ and ⌘])",
                         board.current.sizeLabel))
        .disabled(!model.ready)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            sourceMenu
            Button { model.sheet = .calibration } label: {
                HStack(spacing: 4) {
                    Text(model.text(board.current.needsScaleCheck ? "Verify %@" : "Scale %@", board.current.densityLabel))
                    if model.unit.isWeb {
                        Text("· " + board.current.calibration.webScaleLabel)
                    }
                    Image(systemName: "slider.horizontal.3")
                }
            }.buttonStyle(.borderless).help(model.text("%@. Set image scale, web zoom or physical calibration.", model.text(board.current.scaleHint)))
            Spacer(minLength: 0)
            if model.prefersLibrarySave {
                Button { model.saveReviewedScreen() } label: {
                    ViewThatFits(in: .horizontal) {
                        Label(model.text("Save to Library") + "  ⌘S", systemImage: "photo.badge.plus")
                            .labelStyle(.titleAndIcon).fixedSize()
                        Image(systemName: "photo.badge.plus")
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(model.text("Save to Library"))
                .help(model.text("Save a new copy of this image and its lines to Pica Library (⌘S)"))
                .disabled(!model.canSaveReviewedScreen)
                Divider().frame(height: 14)
            }
            Button { model.canvas?.zoom(factor: 0.8) } label: { Image(systemName: "minus") }
                .buttonStyle(.plain).help("Zoom out (⌘−)").accessibilityLabel("Zoom out")
            Menu {
                Button("Fit to Window") { model.canvas?.fit() }
                Button("Zoom to Line") { model.canvas?.zoomToSelection() }.disabled(board.selected == nil)
                Button("Zoom to All Lines") { model.canvas?.zoomToAllLines() }.disabled(board.visible.isEmpty)
                Divider()
                ForEach([50, 100, 200, 400, 800, 1600], id: \.self) { percent in
                    Button(String(percent) + "%") { model.canvas?.zoom(to: CGFloat(percent) / 100 / board.current.calibration.pixelsPerPoint) }
                }
            } label: { Text(model.scaleToFit ? model.text("Fit") : model.zoomLabel).monospacedDigit().frame(minWidth: 42) }
                .menuStyle(.borderlessButton).fixedSize().help("Canvas zoom. Measurements stay at the original scale.")
            Button { model.canvas?.zoom(factor: 1.25) } label: { Image(systemName: "plus") }
                .buttonStyle(.plain).help("Zoom in (⌘+)").accessibilityLabel("Zoom in")
            Divider().frame(height: 14)
            Button { model.sheet = .help } label: { Image(systemName: "questionmark.circle").font(.system(size: 14)) }
                .buttonStyle(.plain).help("Pica Help (⌘?)").accessibilityLabel("Pica Help")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 15).frame(height: 36)
        .background(.bar)
    }
}

private extension CustomizableToolbarContent {
    @ToolbarContentBuilder
    func keepVisible() -> some CustomizableToolbarContent {
        if #available(macOS 26.1, *) { visibilityPriority(.high) }
        else { self }
    }
}

struct UnitPicker: View {
    let model: RulerModel

    var body: some View {
        Picker(model.text("Unit"), selection: Binding(get: { model.unit }, set: { model.selectUnit($0) })) {
            ForEach(RulerUnit.allCases) { unit in
                if !unit.isPhysical || (model.hasDocument && model.live == nil && (!model.inOverlay || model.board.current.calibration.pixelsPerInch != nil)) {
                    Text(model.text(unit.label) + " (" + unit.rawValue + ")").tag(unit)
                }
            }
        }.pickerStyle(.inline)
    }
}

struct CaptureDelay: View {
    @Bindable var model: RulerModel

    var body: some View {
        Picker(model.text("Capture Delay"), selection: $model.delay) {
            Text(model.text("No Delay")).tag(0)
            Text(model.text("3 Seconds")).tag(3)
            Text(model.text("5 Seconds")).tag(5)
        }
    }
}
