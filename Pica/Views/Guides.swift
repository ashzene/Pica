import SwiftUI
import CoreGraphics

struct ScreenAccess: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 12) {
                Image(systemName: "viewfinder").font(.system(size: 29)).foregroundStyle(.tint)
                Text("Measure a Screen").font(.title2.bold())
            }
            Text("Freeze Screen takes a single image. It stays in memory unless you save or export it.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 6) {
                Button("Choose Window or Display…") { proceed { model.capture.choose() } }
                    .keyboardShortcut(.defaultAction)
                Text("Use the macOS picker to choose what to share this time.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Button("Enable Quick Capture…") { proceed { model.capture.enableQuickCapture() } }
                Text("Enable Screen Recording in Privacy & Security to measure your desktop.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                ScreenAccessLinks(model: model)
            }
            HStack {
                Button("Open an Image…") { proceed { model.openImage() } }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.top, 8)
        }.padding(23).frame(width: 421)
    }

    private func proceed(_ action: @escaping @MainActor () -> Void) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            action()
        }
    }
}

/// The Finder link always points to the running bundle. A local update
/// and its archived versions can share the same app name and identifier.
private struct ScreenAccessLinks: View {
    let model: RulerModel
    @State private var showingHelp = false

    var body: some View {
        HStack(spacing: 16) {
            Button("Open System Settings…") { model.openRecordingSettings() }
            Button("Already allowed?") { showingHelp = true }
                .popover(isPresented: $showingHelp) { RunningCopyHelp(text: model.text) }
        }
        .buttonStyle(.link).font(.callout)
    }
}

struct RunningCopyHelp: View {
    let text: AppText
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ScreenAccessIcon(text: text).frame(width: 44, height: 44)
                Text(verbatim: ScreenAccessIcon.versionTitle).font(.headline)
            }
            Text("If you have several copies of Pica, check that Screen & System Audio Recording allows the one you’re running.")
            Button("Show This Copy in Finder") {
                dismiss()
                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
            }
            .buttonStyle(.bordered)
            Divider()
            Text("If macOS asks you to reopen Pica, save any measurements you want to keep with ⌘S first.").font(.callout).foregroundStyle(.secondary)
        }
        .font(.body)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 266, alignment: .leading)
        .padding(16)
    }
}

extension ScreenShortcut.Command {
    func settingsTitle(_ text: AppText) -> String {
        let action: MeterAction = self == .live ? .switchMouse : .freeze
        return action.title(through: false, text: text)
    }

    func explanation(_ text: AppText) -> String {
        switch self {
        case .live: text("Keep your lines and click other apps. Press again to measure.")
        case .freeze: text("Pause a menu or popup to measure it. Press again to go live.")
        }
    }
}

struct Preferences: View {
    @Bindable var model: RulerModel
    var body: some View {
        Form {
            Section { LanguagePicker(model: model) }
            Section("Meter and Loupe") {
                Picker("Loupe Zoom", selection: $model.lensPower) {
                    ForEach(MeterState.loupePowers, id: \.self) { n in Text(String(n) + "×").tag(n) }
                }
                Toggle("Keep Meter on Top", isOn: Binding(get: { model.meter.onTop },
                    set: { model.meter.onTop = $0; model.savePreferences() }))
                Toggle("Show a loupe beside the pointer in Live Measure", isOn: $model.liveLoupe)
                Toggle("Show loupe on still images", isOn: $model.loupe)
                Text("Use ⌘+ and ⌘− to zoom. In Live Measure, hold Z to look closer. Press L to keep the loupe by the pointer.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Section("Global Shortcuts") {
                shortcut(.live, isOn: $model.globalLiveShortcut)
                shortcut(.freeze, isOn: $model.globalShortcut)
                if (model.globalLiveShortcut || model.globalShortcut) && model.shortcutsPaused {
                    shortcutNote("Global shortcuts pause while VoiceOver is running. Use the menu bar ruler.")
                } else if model.checkedShortcuts {
                    if model.globalLiveShortcut && !model.liveShortcutRegistered {
                        shortcutNote("⌥L is unavailable. Use ⇧⌘L in Pica.")
                    }
                    if model.globalShortcut && !model.shortcutRegistered {
                        shortcutNote("⌥F is unavailable. Use ⇧⌘M in Pica.")
                    }
                }
            }
            Section("Measurement") {
                Toggle("Highlight the nearest faint edge in blue (E)", isOn: $model.showEdgeHint)
                Toggle("Snap to edges and midpoints", isOn: $model.snap)
                LabeledContent("Snap distance") {
                    Slider(value: $model.snapRadius, in: 2...12, step: 1).frame(width: 120)
                    Text(Readout.number(model.snapRadius) + " pt").monospacedDigit().frame(width: 45)
                }
                Toggle("Straighten nearly horizontal or vertical lines", isOn: $model.straighten)
                    .help("With snapping off, only two clicks straighten. Hold Option for an exact angle.")
                Toggle("Show measurement labels", isOn: $model.showLabels)
                Toggle("Show coordinate rulers", isOn: $model.rulers)
            }
            Section("Precision") {
                Picker("Decimal places", selection: $model.precision) {
                    ForEach(0...6, id: \.self) { n in Text(String(n)).tag(n) }
                }.pickerStyle(.segmented).frame(maxWidth: .infinity)
                Toggle("Show trailing zeros", isOn: $model.trailingZeros).disabled(model.precision == 0)
                Picker("Arrow key step", selection: $model.arrowStep) {
                    ForEach(ArrowStep.allCases) { step in Text(step.label).tag(step) }
                }
                Text("Rounding affects the readout. Tiny differences stay visible. Comparisons and CSV use the original values.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 470, height: 600)
        .background(MeterWindowLink(model: model, settings: true))
    }

    private func shortcut(_ command: ScreenShortcut.Command, isOn: Binding<Bool>) -> some View {
        let title = command.settingsTitle(model.text)
        let explanation = command.explanation(model.text)
        return Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title).fontWeight(.medium)
                    Spacer(minLength: 8)
                    Text(verbatim: command.settingsKey).foregroundStyle(.secondary).fixedSize()
                }
                Text(explanation).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(.switch)
        .accessibilityLabel(title + ", " + command.settingsKey)
        .accessibilityHint(explanation)
    }

    private func shortcutNote(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

struct QuickGuide: View {
    let model: RulerModel
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pica Help").font(.title2.bold())
            Picker("Section", selection: $page) {
                Text("Measurement").tag(0)
                Text("Accuracy").tag(1)
                Text("Shortcuts").tag(2)
            }.labelsHidden().pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if page == 0 {
                        note("Two clicks", "Click two points or drag to measure any angle. Pica straightens nearly horizontal or vertical lines. Measure again to add a line. Click a line or label to pin it as the reference. Right-click or press Delete to cancel the start.")
                        note("Start from a line", "Press ⌘M for the midpoint or ⌘J for the end. Move the pointer and click to finish. Live Measure uses the last visible line. Right-click an earlier line or its label to choose either point. On a still image, select a line first.")
                        note("Edge Hint", "Move near a faint edge to highlight it in blue. With two close edges, move between them to highlight one at a time. Hold Z to see the same edge marked on the loupe rim. Press E to hide the hint. Snapping and saved images use the original pixels.")
                        note("Fine-tune a live line", "Move to a line and use the arrows to adjust its end. Tab switches ends. You can also right-click a line or its number and choose Adjust Start or Adjust End. The loupe uses the original pixels until you move the pointer. Use Delete for one line or Command-Z to undo.")
                        note("Save a screen image", "Press ⌘S to save the marked display to Pica Library. Open it with ⌘3 to copy, edit or export a PNG. Saving edits creates a new copy. Esc clears the screen. Use ⌘2 to review groups until you close them or quit.")
                        note("Look closer", "Press Command-Plus or Command-Minus to change the zoom. Hold Z to see the pixels next to the pointer, even during a drag. Press L to keep that loupe open. On crowded windows use the meter. T moves it out of the way.")
                        note("Switch to other apps", "Click Use Other Apps or press ⌥L (Option + L) to click through your lines. Click Resume or press ⌥L again to measure. Click Exit or press Esc in Pica to clear the screen.")
                        note("Measure a popup", "Click Freeze or press ⌥F (Option + F) to hold the current screen. Click Go Live to resume. For a menu bar popup, click Use Other Apps, open the popup, then click Measure Popup. If it closes too quickly, click Freeze in 3s before opening it.")
                        note("Hold a moving image", "Pica holds the image between clicks or during a drag. Press F to hold it for several lines. Switching to another app restores the live image.")
                        note("Browser zoom", "Choose a web unit. Click the unit next to the reading and match Page to your browser’s zoom. Use ⌘I after measuring for a custom ratio.")
                        note("Finish a live measurement", "Hold Option to bypass snapping and alignment. Hold Control to lock an axis. Space clears the labels and lines. Esc restores normal clicks. Completed lines stay in memory.")
                        note("Start in the meter", "Use the zoom buttons in the meter or press Command-Plus and Command-Minus. In Settings, change magnification or turn off Keep Meter on Top.")
                        note("Try the spacing study", "Compare Insets measures the second gap. Open Expand to see both lines. Try dragging from the album list’s left edge to the start of the lower divider.")
                        note("Switch views", "Use Command-2 for the full canvas and comparisons. Choose Meter or press Command-1 to return to the same line.")
                        note("Change language", "Choose Language in the Pica menu or press Command-Comma to open Settings. Your measurements stay in place when you switch.")
                        note("Measure your own work", "Use File to freeze a screen or open an image. Open a saved measurement set in Finder to review the original pixels without starting a desktop preview.")
                        note("Place the endpoints", "On a still image, drag between a window edge and the visible edge of a letter, or click the two endpoints. Shift locks an axis. Option ignores snapping.")
                        note("Find the middle", "Move halfway between parallel dividers or two lines you drew. An orange diamond marks the midpoint between their centers. Press M to start at the midpoint of a single selected line.")
                        note("Find a gap", "Hold G in a gap and click to keep it. For the other axis, add Option in Live Measure or Shift on a still image.")
                        note("Window to text", "A straight edge next to compact lettering can pair with the outermost stroke. Check the preview. To measure along a specific row, drag on that row.")
                        note("Compare a whole set", "Every new line compares with the previous line, even on a different image. Pin any row to compare all lines with it. Choose Set Target for a fixed length or a different gap on each axis. With three or more lines, click the largest difference to find it.")
                        note("Keep what you need", "To save an editable file, press ⇧⌘S during desktop measurement or when reviewing a screen. Use ⌘S for imported documents. Each selected image is saved in full. Reopen with ⌘O.")
                        note("Share measurements", "Export a marked image for the current picture or a CSV for all lines in this set. A marked image includes the original content. The spacing study stays separate.")
                    } else if page == 1 {
                        note("Points and pixels", "Pica measures the distance between boundaries. A span from x = 10 to x = 50 is 40 image pixels. At 2× it measures 20 macOS points. A backing pixel may differ from a physical screen pixel.")
                        note("Check an estimate", "A file name or image metadata can suggest a scale. Check it with Command-I. Editing only web or physical units leaves the point scale unconfirmed. Click Verify A to check a reference on another image. Command-Z undoes a scale change.")
                        note("Web units", "At 100% page zoom, Pica assumes one CSS pixel per point. Enter the page zoom or calibrate with a known width. A measured ratio stays fixed when you change pixels per point. One CSS pica equals 16 CSS pixels. One rem uses the root font size.")
                        note("Why a page can measure 17.2 CSS px", "At 2× and 125% zoom, 17 CSS px would span 42.5 image pixels. A browser may draw 43. Pica reports the visible 43 ÷ 2.5 = 17.2 CSS px. A screenshot cannot recover the original style rule.")
                        note("Calibrate a real length", "Measure a known distance, open Image Scale, enter its length and click Done. Physical units require a calibration for each source.")
                        note("Visible edges", "The detector looks for local color changes, including ink and shadows. Approach a letter from the empty side. Past a thin stroke you may pick up its far edge. Inspect faint or softened edges in the loupe. The color is the sRGB cell below and right of the crosshair, clamped at the border.")
                        note("Precision", "Choose Measure → Precision for decimal places and the arrow key step. ≈ marks rounding or an estimated scale. Endpoint coordinates keep fractional steps visible. Comparisons use original values. Extra digits don’t add detail to the image.")
                        note("Angles on the image", "A diagonal shows its acute angle to the horizontal in either direction. To compare two lines, pin one and point to the other. A shared endpoint shows the interior angle. A crossing shows the smaller angle.")
                        note("Coordinates", "The origin is at the top left. A line’s direction is measured clockwise from the right. Length is √(Δx² + Δy²). A midpoint can lie between pixels.")
                    } else {
                        ForEach(Self.keys, id: \.0) { key, action in
                            HStack {
                                Text(model.text(key)).font(.system(.callout, design: .monospaced)).frame(width: 113, alignment: .leading)
                                Text(model.text(action))
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 10)
            }
            HStack {
                Button("Reset Spacing Study") { model.resetStudy(); dismiss() }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 502, height: 560)
    }

    func note(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.text(title)).font(.headline)
            Text(model.text(text)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    static let keys = [
        (ScreenShortcut.Command.live.keyLabel, "Start measuring or switch mouse control from any app"),
        ("⇧⌘L", "Start measuring or switch mouse control in Pica"),
        (LineAnchor.midpoint.keyLabel, LineAnchor.midpoint.title),
        (LineAnchor.end.keyLabel, LineAnchor.end.title),
        ("E", "Show or hide the nearest edge hint"),
        ("F", "Hold or resume the image in Live Measure"),
        ("Shift-drag", "Keep adding lines. Use Shift to start on top of another line."),
        ("Hold Z", "Temporarily magnify the live preview"),
        ("L", "Keep the loupe by the pointer in Live Measure"),
        ("⌘+ / ⌘−", "Zoom in or out"),
        ("Control", "Lock an axis during a live drag"),
        ("G + Option", "Preview the other axis in Live Measure"),
        ("Space", "Clear live lines but keep the measurements"),
        ("⌘1 / ⌘2", "Show compact meter or expand to compare"),
        ("⌘,", "Open settings and change language"),
        (ScreenShortcut.Command.freeze.keyLabel, "Freeze the display under the pointer"),
        ("⇧⌘F", "Expand this image for measuring"),
        ("⌘O / ⌘V", "Open or paste images or sets"),
        ("⌘3", "Open Pica Library. Select a saved image and press ⌘C to copy it."),
        ("⌘S", "Save the current display or an edited copy to Pica Library. Save imported documents to a file."),
        ("⇧⌘S", "Save an editable set while measuring or reviewing a screen. In Pica Library, export a PNG."),
        ("⌘N", "Add a line using exact coordinates"),
        ("⇧⌘T", "Compare all lines with a target length"),
        ("⌘[ / ⌘]", "Move between open images"),
        ("Hold G", "Preview a gap and click to keep it"),
        ("G + Shift", "Preview the other axis on a still image"),
        ("Shift", "Lock an axis on a still image"),
        ("Option", "Temporarily disable snapping"),
        ("⌘ drag", "Start a new line on an existing handle"),
        ("Tab", "Switch the active endpoint"),
        ("Delete", "Cancel a pending first point or delete a line"),
        ("Arrows", "Nudge by the selected step (default 1 px)"),
        ("⇧ / ⌥ arrows", "Move by ten pixels or half a pixel"),
        ("S / L / H", "Toggle snap, loupe or labels on still images"),
        ("U / R", "Cycle units or pin the reference"),
        ("M", "Start at the selected midpoint"),
        ("F / Z", "Fit a still image or zoom to its line"),
        ("⇧Z", "Zoom to All Lines"),
        ("Space drag", "Pan a zoomed image"),
        ("T", "Move the meter or full-screen controls"),
        ("⌘C / ⇧⌘C", "Copy length or details"),
        ("⌥⌘C", "Copy the full table"),
        ("⌘Z / ⇧⌘Z", "Undo or redo"),
        ("Return", "Finish a line or review a screen capture"),
        ("Esc", "Clear live lines and stop sharing, or cancel a line on a still image")
    ]
}
