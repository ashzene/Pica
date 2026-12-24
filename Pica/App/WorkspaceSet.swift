import Foundation

/// The selected entry is always open. Inactive desktop groups and library
/// copies can stay in memory without keeping their decoded bitmaps alive.
@MainActor enum WorkspaceSet: Identifiable {
    case open(Board)
    case packed(Board.Packed)

    nonisolated var id: UUID {
        switch self {
        case .open(let board): board.id
        case .packed(let snapshot): snapshot.id
        }
    }

    var title: String {
        switch self {
        case .open(let board): board.title
        case .packed(let snapshot): snapshot.title
        }
    }

    var active: Board? {
        if case .open(let board) = self { return board }
        return nil
    }

    var lineCount: Int {
        switch self {
        case .open(let board): board.journal.readings.count
        case .packed(let snapshot): snapshot.lineCount
        }
    }

    func open() throws -> Board {
        switch self {
        case .open(let board): board
        case .packed(let snapshot): try snapshot.unpack()
        }
    }
}

extension RulerModel {
    var reviewTitle: String {
        sets.count > 1 ? text("Review %@ sets", String(sets.count)) : text("Review Measurements")
    }

    func setSummary(_ entry: WorkspaceSet) -> String {
        let lines = entry.lineCount == 1 ? text("1 line") : text("%@ lines", String(entry.lineCount))
        return setName(entry) + " · " + lines
    }

    func setName(_ entry: WorkspaceSet) -> String {
        switch entry {
        case .open(let board): return setName(board)
        case .packed(let snapshot):
            if let number = snapshot.groupNumber { return text("Group %@", String(number)) }
            return snapshot.title
        }
    }
}
