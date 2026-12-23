import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The system save panel makes the privacy boundary visible. Only the current
/// picture is preselected, even if other images contributed a reference line.
@Observable @MainActor
final class SaveSelection {
    let board: Board
    var included: Set<UUID>

    init(_ board: Board) {
        self.board = board
        included = [board.currentID]
    }

    var message: String {
        if let base = board.journal.fixed, !included.contains(base.source) {
            return "Reference \(base.tag) is excluded. The saved copy will compare with the previous line."
        }
        let count = board.journal.readings.filter { included.contains($0.source) }.count
        let images = included.count == 1 ? "1 image" : "\(included.count) images"
        return images + " and " + (count == 1 ? "1 measurement" : "\(count) measurements") + " will be saved."
    }
}

struct SaveSetOptions: View {
    let choice: SaveSelection
    private var board: Board { choice.board }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Include Images").font(.headline)
                Spacer()
                Button("Current") { choice.included = [board.currentID] }
                Button("All") { choice.included = Set(board.pictures.map(\.id)) }
            }.controlSize(.small)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(board.pictures) { picture in
                        HStack {
                            Toggle(isOn: Binding(get: { choice.included.contains(picture.id) }, set: { enabled in
                                if enabled { choice.included.insert(picture.id) }
                                else if choice.included.count > 1 { choice.included.remove(picture.id) }
                            })) {
                                Text(picture.name).lineLimit(1).truncationMode(.middle)
                            }
                            .toggleStyle(.checkbox)
                            .disabled(choice.included.count == 1 && choice.included.contains(picture.id))
                            Spacer()
                            Text(picture.sizeLabel).foregroundStyle(.secondary).monospacedDigit()
                        }
                        .frame(height: 26)
                    }
                }.padding(.trailing, 8)
            }
            .frame(height: CGFloat(min(4, board.pictures.count)) * 26)
            Text(choice.message).font(.callout).foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6).frame(width: 380)
    }
}

extension RulerModel {
    func saveMeasurementSet() {
        guard ready else { return }
        showMain()
        let options = SaveSelection(board)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.picaSet]
        panel.nameFieldStringValue = (board.title == "Untitled" ? "Measurements" : board.title) +
            "." + MeasurementSet.fileExtension
        panel.message = board.pictures.count > 1
            ? "Save copies of the selected images with their measurements and scales."
            : "Save a full copy of this image with its measurements and scale."
        if board.pictures.count > 1 {
            let accessory = NSHostingView(rootView: SaveSetOptions(choice: options))
            accessory.frame.size = accessory.fittingSize
            panel.accessoryView = accessory
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saveMeasurementSet(to: url, including: options.included)
    }

    func saveMeasurementSet(to url: URL, including images: Set<UUID>) {
        guard ready else { return }
        do {
            let snapshot = try MeasurementSet(board, unit: unit, including: images)
            isSaving = true
            Task { @MainActor in
                defer { isSaving = false }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        let scoped = url.startAccessingSecurityScopedResource()
                        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                        try snapshot.encode().write(to: url, options: .atomic)
                    }.value
                    announce("Saved " + url.lastPathComponent)
                } catch {
                    notice = Notice(title: "Couldn’t save this set", message: error.localizedDescription)
                }
            }
        } catch { notice = Notice(title: "Couldn’t save this set", message: error.localizedDescription) }
    }
}
