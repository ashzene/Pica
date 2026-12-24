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

    func open() throws -> Board {
        switch self {
        case .open(let board): board
        case .packed(let snapshot): try snapshot.unpack()
        }
    }
}

extension RulerModel {
    func setName(_ entry: WorkspaceSet) -> String {
        switch entry {
        case .open(let board): return setName(board)
        case .packed(let snapshot):
            if let number = snapshot.groupNumber { return text("Group %@", String(number)) }
            return snapshot.title
        }
    }
}
