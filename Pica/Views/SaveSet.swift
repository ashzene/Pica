import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The system save panel makes the privacy boundary visible. Only the current
/// picture is preselected, even if other images contributed a reference line.
@Observable @MainActor
final class SaveSelection {
    let board: Board
    let text: AppText
    var included: Set<UUID>
    var lines: Set<Int>
    var choosingLines: Bool
    private let groupImages: Set<UUID>
    private let groupLines: Set<Int>

    init(_ board: Board, text: AppText = .english) {
        self.board = board
        self.text = text
        included = [board.currentID]
        lines = Set(board.journal.readings.map(\.id))
        choosingLines = board.pictures.count == 1
        let group = board.journal.readings.filter { board.lastLiveGroup.contains($0.id) }
        groupImages = Set(group.map(\.source))
        groupLines = Set(group.map(\.id))
    }

    /// Keep the one-image default. Only a deliberate click can bring in
    /// other full screenshots used by the last visible group.
    var canChooseGroup: Bool {
        groupImages.contains(board.currentID) &&
            (groupImages.count > 1 || groupLines.count != board.visible.count)
    }

    func chooseGroup() {
        guard canChooseGroup else { return }
        included = groupImages
        lines = groupLines
    }

    var available: [Reading] {
        board.journal.readings.filter { included.contains($0.source) }
    }
    var selectedLines: Set<Int> { lines.intersection(available.map(\.id)) }
    var canChooseCurrent: Bool {
        !choosingLines || board.selected.map { included.contains($0.source) } == true
    }

    func chooseCurrent() {
        if choosingLines {
            guard canChooseCurrent, let current = board.selected else { return }
            lines.subtract(available.map(\.id))
            lines.insert(current.id)
        } else { included = [board.currentID] }
    }

    func chooseAll() {
        if choosingLines { lines.formUnion(available.map(\.id)) }
        else { included = Set(board.pictures.map(\.id)) }
    }

    var message: String {
        let saved = selectedLines
        let images = text(included.count == 1 ? "%@ image" : "%@ images", String(included.count))
        let lines = text(saved.count == 1 ? "%@ line" : "%@ lines", String(saved.count))
        let summary = text("%@ and %@.", images, lines)
        if let base = board.journal.fixed, !saved.contains(base.id) {
            return text("%@ Reference %@ is excluded. The copy compares with the previous line.", summary, base.tag)
        }
        return text("%@ Each selected image is saved in full.", summary)
    }
}

struct SaveSetOptions: View {
    @Bindable var choice: SaveSelection
    private var board: Board { choice.board }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if board.pictures.count > 1 && !board.journal.readings.isEmpty {
                    Picker("Include", selection: $choice.choosingLines) {
                        Text("Images").tag(false)
                        Text("Lines").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 148)
                } else {
                    Text(choice.text(choice.choosingLines ? "Include Lines" : "Include Images")).font(.headline)
                }
                Spacer()
                Button("Current") { choice.chooseCurrent() }
                    .disabled(!choice.canChooseCurrent)
                    .help(choice.text(choice.choosingLines ? "Only the active line on the selected images" : "Only the current image"))
                if choice.canChooseGroup {
                    Button("Last Group") { choice.chooseGroup() }
                        .help("Select the last group of live lines and the full images they use.")
                }
                Button("All") { choice.chooseAll() }
                    .help(choice.text(choice.choosingLines ? "All lines on the selected images" : "All images in this set"))
            }.controlSize(.small)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if choice.choosingLines {
                        if choice.available.isEmpty {
                            Text("The selected images have no lines.").foregroundStyle(.secondary).padding(.top, 5)
                        }
                        ForEach(choice.available) { line in
                            lineRow(line)
                        }
                    } else {
                        ForEach(board.pictures) { picture in
                            imageRow(picture)
                        }
                    }
                }.padding(.trailing, 8)
            }
            .id(choice.choosingLines)
            .frame(height: CGFloat(min(4, max(board.pictures.count, board.journal.readings.count))) * 26)
            Text(choice.message).font(.callout).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6).frame(width: 380)
    }

    private func imageRow(_ picture: Picture) -> some View {
        let name = choice.text.pictureName(picture)
        let title = Text(name).lineLimit(1).truncationMode(.middle).help(name)
        let only = choice.included.count == 1 && choice.included.contains(picture.id)
        return HStack {
            let check = Toggle(isOn: Binding(get: { choice.included.contains(picture.id) }, set: { enabled in
                if enabled { choice.included.insert(picture.id) }
                else if choice.included.count > 1 { choice.included.remove(picture.id) }
            })) { title }.toggleStyle(.checkbox)
            if only {
                // Lock the last checkmark while keeping the file name legible.
                HStack(spacing: 5) {
                    check.labelsHidden().disabled(true).accessibilityLabel(name)
                    title.accessibilityHidden(true)
                }
            } else { check }
            Spacer()
            if let preview = choice.preview(picture) {
                if !preview.lineTags.isEmpty {
                    Text(preview.lineTags).font(.callout.weight(.medium)).lineLimit(1)
                        .frame(maxWidth: 74, alignment: .trailing)
                }
                Text(picture.sizeLabel).foregroundStyle(.secondary).monospacedDigit().fixedSize()
                SavePreviewButton(preview: preview, text: choice.text)
            }
        }.frame(height: 26)
    }

    private func lineRow(_ line: Reading) -> some View {
        let source = board.picture(line.source).map(choice.text.pictureName) ?? ""
        let name = line.name.isEmpty ? source : choice.text.title(line, in: board)
        return HStack {
            Toggle(isOn: Binding(get: { choice.lines.contains(line.id) }, set: { enabled in
                if enabled { choice.lines.insert(line.id) }
                else { choice.lines.remove(line.id) }
            })) {
                HStack(spacing: 6) {
                    Text(line.tag).fontWeight(.medium)
                    Text(name).lineLimit(1).truncationMode(.middle)
                    if board.journal.fixedID == line.id {
                        Image(systemName: "pin.fill").accessibilityLabel("Reference")
                    }
                }
            }
            .toggleStyle(.checkbox).help(choice.text.title(line, in: board) + " · " + source)
            Spacer()
            Text(Readout.length(line.line.length, unit: .pixel, digits: 6))
                .foregroundStyle(.secondary).monospacedDigit().fixedSize()
            if let picture = board.picture(line.source), let preview = choice.preview(picture, focusing: line) {
                SavePreviewButton(preview: preview, text: choice.text)
            }
        }.frame(height: 26)
    }
}

extension RulerModel {
    /// Leave a completed overlay before presenting a system panel, which
    /// would otherwise sit underneath it. Never accept or drop a draft here.
    func prepareSaveSelection() -> SaveSelection? {
        guard canRequestSave else { return nil }
        if canvas?.anchor != nil {
            announce(text("Finish the line or press Esc before saving."), symbol: "info.circle")
            return nil
        }
        if canvas?.gapHeld == true {
            announce(text("Click to keep a gap. Release G before saving."), symbol: "info.circle")
            return nil
        }
        if live != nil { liveControl.finish() }
        if inOverlay { capture.finish() }
        guard ready else { return nil }
        return SaveSelection(board, text: text)
    }

    func saveMeasurementSet() {
        guard let options = prepareSaveSelection() else { return }
        showMain()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.picaSet]
        panel.nameFieldStringValue = (board.hasFileName ? board.title : text("Measurements")) +
            "." + MeasurementSet.fileExtension
        panel.message = text(board.pictures.count > 1
            ? "Choose full images and lines for a local copy."
            : "Save a local copy of this entire image and its scale.")
        if board.pictures.count > 1 || !board.journal.readings.isEmpty {
            let accessory = NSHostingView(rootView: SaveSetOptions(choice: options).environment(\.locale, text.locale))
            accessory.frame.size = accessory.fittingSize
            panel.accessoryView = accessory
        }
        guard panel.runModal() == .OK, let url = panel.url, board === options.board else { return }
        saveMeasurementSet(to: url, including: options.included, lines: options.selectedLines)
    }

    func saveMeasurementSet(to url: URL, including images: Set<UUID>, lines: Set<Int>? = nil) {
        guard ready else { return }
        do {
            let snapshot = try MeasurementSet(board, unit: unit, including: images, lines: lines)
            pendingSave = Task { @MainActor in
                defer { pendingSave = nil }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        try snapshot.encode().write(to: url, options: .atomic)
                    }.value
                    announce(text("Saved %@", url.lastPathComponent))
                    return true
                } catch {
                    notice = Notice(title: text("Couldn’t save this set"), message: text.errorMessage(error))
                    return false
                }
            }
        } catch { notice = Notice(title: text("Couldn’t save this set"), message: text.errorMessage(error)) }
    }
}
