import AppKit

/// Run via check-library.sh. Neither process reads the desktop, persistent
/// preferences, the general pasteboard or the user's library.
@main @MainActor
enum CheckLibrary {
    enum Failure: Error { case mismatch(Int) }

    static func check(_ value: Bool, line: Int = #line) throws {
        if !value { throw Failure.mismatch(line) }
    }

    static func main() async throws {
        let args = CommandLine.arguments
        let displays = [1920: (1080, 1.0), 3456: (2234, 2.0), 5120: (2880, 2.0)]
        guard args.count == 4, RulerModel.isTesting, let width = Int(args[3]),
              let (height, scale) = displays[width] else { throw Failure.mismatch(#line) }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let root = URL(fileURLWithPath: args[2], isDirectory: true)
        let model = RulerModel(preferredLanguages: ["en"], libraryURL: root.appending(path: "Library"))
        let before = root.appending(path: "Before.png")
        let size = CGSize(width: width, height: height)
        switch args[1] {
        case "write":
            try await write(model, size: size, scale: scale, before: before)
        case "read":
            try await read(model.library, size: size, scale: scale, before: before, to: root.appending(path: "Export.png"))
        default:
            throw Failure.mismatch(#line)
        }
        print("PID", ProcessInfo.processInfo.processIdentifier, args[1], width, height, scale, "passed")
    }

    static func write(_ model: RulerModel, size: CGSize, scale: CGFloat, before: URL) async throws {
        let live = LiveMeasurement(model: model)
        live.isStarting = false
        model.live = live
        model.snap = false
        defer { model.liveControl.finish() }
        let points = CGRect(x: 0, y: 0, width: size.width / scale, height: size.height / scale)
        let grid = try LiveScreen(id: 1, frame: points, scale: scale)
        let frame = try Raster(width: Int(size.width), height: Int(size.height)) { context in
            context.setFillColor(gray: 0.97, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
            for y in stride(from: 0, to: Int(size.height), by: 91) {
                for x in stride(from: 0, to: Int(size.width), by: 173) {
                    context.setFillColor(red: CGFloat(x % 113) / 148, green: CGFloat(y % 97) / 120, blue: 0.8, alpha: 1)
                    context.fill(CGRect(x: x, y: y, width: 164, height: 79))
                }
            }
        }
        for i in 0..<16 {
            let start = CGPoint(x: 70 + 320 * (i % 4), y: 80 + 180 * (i / 4))
            let end = CGPoint(x: start.x + CGFloat(52 + i) / scale, y: start.y)
            try live.press(at: start, on: grid, raster: frame)
            if i.isMultiple(of: 2) {
                live.release(at: start)
                try live.press(at: end, on: grid, raster: frame)
            }
            live.release(at: end)
        }
        try check(model.board.visible.count == 16)
        model.board.setReference(model.board.visible[0].id)
        let shot = try MarkedScreen(live, screen: grid, frame: frame)
        try check(try model.library.store.list().isEmpty)
        try shot.png().write(to: before, options: .withoutOverwriting)
        model.writeScreen(shot)
        let success = await model.pendingSave?.value
        try check(success == true)
        try check(try model.library.store.list().count == 1)
    }

    static func read(_ library: CaptureLibrary, size: CGSize, scale: CGFloat, before: URL, to destination: URL) async throws {
        try check(library.items.isEmpty)
        try await library.reload()
        guard let item = library.selectedItem else { throw Failure.mismatch(#line) }
        try check(CGSize(width: item.width, height: item.height) == size)
        try check(item.scale == scale && item.lineCount == 16)
        try check(try library.store.thumbnail(item).width == 420)
        let saved = try library.store.load(item)
        let journal = saved.set.journal
        try check(journal.readings.map(\.line.length) == (52...67).map(CGFloat.init))
        try check(journal.fixedID == journal.readings[0].id)
        try await library.loadSelection()
        guard let preview = library.preview else { throw Failure.mismatch(#line) }
        let clipboard = NSPasteboard.withUniqueName()
        defer { clipboard.releaseGlobally() }
        try await preview.copy(to: clipboard)
        let original = try Data(contentsOf: before)
        try check(clipboard.data(forType: .png) == original)
        let copied = NSImage(pasteboard: clipboard)?.representations.first
        try check(copied?.pixelsWide == item.width && copied?.pixelsHigh == item.height)
        try await preview.export(to: destination)
        try check(try Data(contentsOf: destination) == original)
        try check(try library.store.list().count == 1)
    }
}
