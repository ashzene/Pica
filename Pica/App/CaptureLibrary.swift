import Foundation
import Observation

@MainActor @Observable
final class CaptureLibrary {
    let store: LibraryStore
    private(set) var items: [LibraryItem] = []
    var selection: UUID?

    init(directory: URL) {
        store = LibraryStore(directory: directory)
    }

    func didSave(_ item: LibraryItem) {
        items.removeAll { $0.id == item.id }
        items.insert(item, at: 0)
        selection = item.id
    }
}
