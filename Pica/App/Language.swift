import Foundation

/// A preference of this app alone. All measurement and file formats remain
/// independent of the language in which a reading is presented.
enum InterfaceLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"

    static let preferenceKey = "InterfaceLanguage"
    var id: Self { self }

    func resolve(_ preferences: [String]) -> InterfaceLanguage {
        guard self == .system else { return self }
        for identifier in preferences {
            switch Locale.Language(identifier: identifier).languageCode?.identifier {
            case "zh", "yue": return .simplifiedChinese
            case "en": return .english
            default: continue
            }
        }
        return .english
    }
}

/// SwiftUI resolves its own labels using the locale in the environment.
/// AppKit, commands, custom drawing and background image import use this
/// immutable view of the very same string catalog.
struct AppText: Sendable {
    static let english = AppText(.english)
    static let chinese = AppText(.simplifiedChinese)

    let locale: Locale
    private let resources: Bundle?

    private init(_ language: InterfaceLanguage) {
        locale = Locale(identifier: language.rawValue)
        resources = Bundle.main.url(forResource: language.rawValue, withExtension: "lproj")
            .flatMap(Bundle.init(url:))
    }

    /// All arguments are preformatted strings. In particular, a language
    /// change must never round a number a second time or localize a file name.
    func callAsFunction(_ key: String, _ arguments: String...) -> String {
        let value = resources?.localizedString(forKey: key, value: key, table: nil) ?? key
        guard !arguments.isEmpty else { return value }
        return String(format: value, locale: locale, arguments: arguments)
    }

    func errorMessage(_ error: Error) -> String {
        if let message = (error as? LocalizedError)?.errorDescription {
            return self(message)
        }
        return error.localizedDescription
    }

    func libraryError(_ error: Error) -> String {
        let root = error as NSError
        let causes = [root, root.userInfo[NSUnderlyingErrorKey] as? NSError].compactMap { $0 }
        if causes.contains(where: {
            ($0.domain == NSCocoaErrorDomain && $0.code == CocoaError.fileWriteOutOfSpace.rawValue) ||
            ($0.domain == NSPOSIXErrorDomain && $0.code == Int(ENOSPC))
        }) {
            return self("Not enough disk space to save. Free up space, then press ⌘S to retry.")
        }
        return self("Couldn’t save to Library. %@", errorMessage(error))
    }

    func color(_ value: String) -> String {
        value == "Clear" ? self("Clear") : value
    }

    func finishHint(_ line: Segment) -> String {
        if line.dy == 0 { return self("Horizontal · Click to finish") }
        if line.dx == 0 { return self("Vertical · Click to finish") }
        return self("Diagonal · Click to finish")
    }

    func pictureName(_ picture: Picture) -> String {
        if picture.kind == .practice { return self("Spacing Study") }
        guard picture.usesSystemName else { return picture.name }
        let pair = picture.name.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = pair.first, ["Clipboard", "Window", "Display"].contains(first),
              pair.count == 1 || Int(pair[1]) != nil else { return picture.name }
        return self(String(first)) + (pair.count == 2 ? " " + pair[1] : "")
    }

    @MainActor func title(_ line: Reading, in board: Board) -> String {
        guard !line.name.isEmpty else { return self("Line %@", line.tag) }
        if line.studyLabel, board.picture(line.source)?.kind == .practice {
            return self(line.name)
        }
        return line.name
    }

    @MainActor func activity(_ sample: MeterReading, in board: Board) -> String {
        if let line = sample.line, !sample.gap, !sample.isPreview,
           sample.inspectedEnd == nil, sample.hit?.hasSnap != true {
            return title(line, in: board)
        }
        return self(sample.activity)
    }
}

extension RulerModel {
    func title(_ line: Reading) -> String { text.title(line, in: board) }

    func setName(_ set: Board) -> String {
        if let number = set.groupNumber { return text("Group %@", String(number)) }
        return set.title == "Untitled" && !set.hasFileName ? text("Untitled") : set.title
    }

    func nameForEditing(_ line: Reading) -> String {
        line.name.isEmpty ? "" : title(line)
    }

    func storedName(_ value: String, for line: Reading) -> String {
        value == nameForEditing(line) ? line.name : value
    }
}
