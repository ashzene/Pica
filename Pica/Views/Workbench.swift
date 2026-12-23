import SwiftUI

struct Workbench: View {
    @Bindable var model: RulerModel
    @Environment(\.openWindow) private var openWindow
    @State private var confirmClose = false
    @State private var confirmForget = false

    var board: Board { model.board }

    var body: some View {
        HStack(spacing: 0) {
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
            if model.inspector {
                Divider()
                Inspector(model: model).frame(width: 294)
            }
        }
        .frame(minWidth: 874, minHeight: 570)
        .toolbar { toolbar }
        .navigationTitle("Pica")
        .navigationSubtitle(board.current.name)
        .onOpenURL { url in model.load(files: [url]) }
        .onAppear {
            model.revealMain = { openWindow(id: "workspace") }
            model.start()
        }
        .onChange(of: model.sheet) { _, next in
            if next == nil { model.mainWindow?.makeFirstResponder(model.workCanvas) }
        }
        .onChange(of: model.inOverlay) { _, active in
            if !active { model.mainWindow?.makeFirstResponder(model.workCanvas) }
        }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .calibration: CalibrationEditor(model: model)
            case .endpoints: EndpointEditor(model: model)
            case .rename: RenameEditor(model: model)
            case .target: TargetEditor(model: model)
            case .help: QuickGuide(model: model)
            case .preferences: Preferences(model: model)
            case .screenAccess: ScreenAccess(model: model)
            }
        }
        .alert(item: $model.notice) { item in
            Alert(title: Text(item.title), message: Text(item.message))
        }
        .alert("Close this image?", isPresented: $confirmClose) {
            Button("Cancel", role: .cancel) {}
            Button("Close Image", role: .destructive) { model.closePicture() }
        } message: { Text("This removes its lines and clears the undo history. Your original file stays untouched.") }
        .alert("Forget all images and lines?", isPresented: $confirmForget) {
            Button("Cancel", role: .cancel) {}
            Button("Forget All", role: .destructive) { model.forgetPersonal() }
        } message: { Text("All personal measurements and images will be released from memory. Files you saved remain on disk.") }
    }

    @ViewBuilder
    var notification: some View {
        if model.isReading || model.isCapturing || model.toast != nil {
            HStack(spacing: 8) {
                if model.isReading || model.isCapturing {
                    ProgressView().controlSize(.small)
                    Text(model.isReading ? "Opening image…" : "Waiting for capture…")
                    if model.waitingForTimer {
                        Button("Cancel") { model.capture.cancelPending() }.controlSize(.small)
                    }
                } else if let toast = model.toast {
                    Image(systemName: "checkmark")
                    Text(toast).lineLimit(2)
                }
            }
            .font(.callout)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.1), radius: 5, y: 2).padding(.bottom, 13)
            .allowsHitTesting(model.isCapturing)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { model.openImage() } label: { Label("Open Image", systemImage: "folder") }
                .help("Open images (⌘O). You can also drop or paste screenshots.")
                .disabled(!model.ready)
            Menu {
                Button("Measure Screen") { model.capture.begin() }
                Button("Choose Window or Display…") { model.capture.choose() }
                Divider()
                Picker("Delay", selection: $model.delay) {
                    Text("No Delay").tag(0)
                    Text("3 Seconds").tag(3)
                    Text("5 Seconds").tag(5)
                }
            } label: {
                Label(model.delay > 0 ? "Screen · \(model.delay)s" : "Measure Screen", systemImage: "viewfinder")
                    .labelStyle(.titleAndIcon)
            } primaryAction: { model.capture.begin() }
            .help("Freeze the display under the pointer" + (model.shortcutRegistered ? " (⌃⌥M)" : ""))
            .disabled(!model.ready)
        }
        ToolbarItem(placement: .principal) {
            HStack(spacing: 5) {
                Picker("Unit", selection: Binding(get: { model.unit }, set: { model.selectUnit($0) })) {
                    ForEach([RulerUnit.point, .pixel, .css]) { unit in Text(unit.rawValue).tag(unit) }
                    if ![RulerUnit.point, .pixel, .css].contains(model.unit) { Text(model.unit.rawValue).tag(model.unit) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                .help("Points, original pixels or CSS pixels (U)")
                Menu {
                    unitMenu
                    Divider()
                    Button("Image Scale…") { model.sheet = .calibration }
                } label: { Image(systemName: "chevron.down").font(.caption.bold()) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help("More units and calibration").accessibilityLabel("More units")
            }
        }
        ToolbarItemGroup(placement: .automatic) {
            Toggle(isOn: $model.snap) { Label("Snap", systemImage: "scope") }
                .help("Snap to edges and midpoints (S). Hold Option to pause or G to measure a gap.")
            Toggle(isOn: $model.loupe) { Label("Loupe", systemImage: "plus.magnifyingglass") }
                .help("Show the pixel loupe (L)")
            Button { model.capture.expandCurrent() } label: {
                Label("Expand", systemImage: "arrow.up.left.and.arrow.down.right")
            }.help("Measure this image full screen (⇧⌘F)").disabled(!model.ready)
            Button { model.inspector.toggle() } label: {
                Label("Inspector", systemImage: "sidebar.right")
            }.help("Show or hide measurements (⌥⌘I)")
        }
    }

    var unitMenu: some View {
        Picker("Unit", selection: Binding(get: { model.unit }, set: { model.selectUnit($0) })) {
            ForEach(RulerUnit.allCases) { unit in Text(unit.label + " (" + unit.rawValue + ")").tag(unit) }
        }.pickerStyle(.inline)
    }

    private var studyBar: some View {
        let pair = model.studyPair
        let progress = pair.0 != nil && pair.1 != nil
        let studyScale = board.current.calibration
        let hint = "The Pin sample adds 1 px. At " + board.current.densityLabel + ", that’s "
            + Readout.length(studyScale.convert(1, to: .point), unit: .point) + "."
        return HStack(spacing: 13) {
            Image(systemName: progress ? "checkmark.circle.fill" : "ruler")
                .font(.system(size: 21, weight: .medium)).foregroundStyle(progress ? .green : Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(progress ? "One pixel apart" : (pair.0 == nil ? "Compare two insets" : "Can you spot the difference?"))
                    .font(.headline)
                Text(progress ? hint
                     : (pair.0 == nil ? "Measure from each panel’s left edge to the start of its divider."
                        : "Drag to Pin’s lower divider, or hold G in the gap and click."))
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

    private var footer: some View {
        HStack(spacing: 12) {
            Menu {
                Button("Spacing Study") { model.isPractice = true; model.showingTips = true }
                if let personal = model.personal {
                    Divider()
                    ForEach(personal.pictures) { picture in
                        Button { model.isPractice = false; personal.show(picture.id) } label: {
                            if picture.id == board.currentID { Label(picture.name, systemImage: "checkmark") }
                            else { Text(picture.name) }
                        }
                    }
                    Divider()
                    if !model.isPractice {
                        Button("Close Image…") {
                            if board.visible.isEmpty { model.closePicture() } else { confirmClose = true }
                        }
                    }
                    Button("Forget All Images…") { confirmForget = true }
                }
            } label: {
                let count = board.pictures.count
                let title = count > 1 ? "Image \(board.pictureIndex + 1) of \(count)" : board.current.sizeLabel
                Label(title, systemImage: model.isPractice ? "photo" : "photo.stack")
                    .monospacedDigit().lineLimit(1)
            }
            .menuStyle(.borderlessButton).fixedSize().help(board.current.sizeLabel + " · Switch images (⌘[ and ⌘])")
            Button { model.sheet = .calibration } label: {
                HStack(spacing: 4) {
                    Text((board.current.needsScaleCheck ? "Verify " : "Scale ") + board.current.densityLabel)
                    if model.unit.isWeb {
                        Text("· " + Readout.number(board.current.calibration.browserZoom * 100, digits: 2) + "%")
                    }
                    Image(systemName: "slider.horizontal.3")
                }
            }.buttonStyle(.borderless).help(board.current.scaleHint + ". Set image scale, web zoom or physical calibration.")
            Spacer(minLength: 0)
            Button { model.canvas?.zoom(factor: 0.8) } label: { Image(systemName: "minus") }
                .buttonStyle(.plain).help("Zoom out (⌘−)").accessibilityLabel("Zoom out")
            Menu {
                Button("Fit to Window") { model.canvas?.fit() }
                Button("Zoom to Line") { model.canvas?.zoomToSelection() }.disabled(board.selected == nil)
                Divider()
                ForEach([50, 100, 200, 400, 800, 1600], id: \.self) { percent in
                    Button(String(percent) + "%") { model.canvas?.zoom(to: CGFloat(percent) / 100 / board.current.calibration.pixelsPerPoint) }
                }
            } label: { Text(model.zoomLabel).monospacedDigit().frame(minWidth: 42) }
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
    }
}
