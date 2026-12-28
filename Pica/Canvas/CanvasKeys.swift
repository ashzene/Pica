import AppKit

/// Keep both commands local to a focused canvas or an active measuring
/// session so normal Mac window and text shortcuts still work elsewhere.
enum LineAnchor: String, CaseIterable {
    case midpoint = "m"
    case end = "j"

    var keyLabel: String { "⌘" + rawValue.uppercased() }
    var title: String { self == .midpoint ? "Start at Midpoint" : "Continue from End" }
    var shortTitle: String { self == .midpoint ? "Midpoint" : "End" }

    func label(_ text: AppText, line: String? = nil) -> String {
        let action = line.map { text(self == .midpoint ? "Start at Midpoint of %@" : "Continue from End of %@", $0) }
        return (action ?? text(title)) + "  " + keyLabel
    }

    func point(on line: Segment) -> CGPoint {
        switch self {
        case .midpoint: line.midpoint
        case .end: line.end
        }
    }
}

extension NSEvent {
    var measurementAnchor: LineAnchor? {
        guard type == .keyDown,
              modifierFlags.intersection([.command, .shift, .control, .option]) == .command,
              let key = charactersIgnoringModifiers?.lowercased() else { return nil }
        return LineAnchor(rawValue: key)
    }

    /// Arrow distances are in the source picture's pixels, at any loupe power.
    func rulerNudge(step: ArrowStep) -> CGPoint? {
        guard type == .keyDown, modifierFlags.isDisjoint(with: [.command, .control]) else { return nil }
        let amount: CGFloat = modifierFlags.contains(.shift) ? 10 : (modifierFlags.contains(.option) ? 0.5 : step.pixels)
        switch keyCode {
        case 123: return CGPoint(x: -amount, y: 0)
        case 124: return CGPoint(x: amount, y: 0)
        case 125: return CGPoint(x: 0, y: amount)
        case 126: return CGPoint(x: 0, y: -amount)
        default: return nil
        }
    }

    /// AppKit can deliver either the shifted glyph or its base key. Leave
    /// Command-Option shortcuts, including macOS accessibility zoom, alone.
    var rulerZoomIn: Bool? {
        guard type == .keyDown, modifierFlags.contains(.command),
              modifierFlags.isDisjoint(with: [.option, .control]) else { return nil }
        switch charactersIgnoringModifiers {
        case "+", "=": return true
        case "-", "−": return false
        default: return characters == "+" ? true : nil
        }
    }
}

extension RulerCanvas {
    func adjustZoom(_ event: NSEvent) -> Bool {
        guard let up = event.rulerZoomIn else { return false }
        if fullScreen { model.stepMagnification(up: up) }
        else { zoom(factor: up ? 1.25 : 0.8) }
        return true
    }

    func handleKey(_ event: NSEvent) -> Bool {
        if adjustZoom(event) { return true }
        let flags = event.modifierFlags
        let key = event.charactersIgnoringModifiers?.lowercased()
        if flags.contains(.command) {
            if let start = event.measurementAnchor, board.selected != nil {
                if !event.isARepeat { beginLine(at: start) }
                return true
            }
            switch key {
            case "c":
                if flags.contains(.option) { model.copy(.table) }
                else { model.copy(flags.contains(.shift) ? .detail : .value) }
            case "z":
                cancelDraft()
                if flags.contains(.shift) { board.redo() } else { board.undo() }
            case "s" where fullScreen && flags.isDisjoint(with: [.option, .control, .shift]):
                if !event.isARepeat { model.saveMeasurementSet() }
            case "w" where fullScreen: model.capture.finish()
            default: return false
            }
            return true
        }
        if flags.contains(.control) { return false }
        if key == "g", !flags.contains(.option) {
            let position = window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) }
            if !event.isARepeat { setGapHeld(true, at: position, flags: flags) }
            return true
        }
        if event.keyCode == 53 && cancelInteraction() { return true }
        if gapHeld {
            if (event.keyCode == 36 || event.keyCode == 76) && !event.isARepeat { keepGap() }
            return true
        }
        switch event.keyCode {
        case 53:
            if fullScreen { model.capture.dismiss() }
            else { board.select(nil); hideCursorInfo() }
        case 36, 76:
            if anchor != nil { commitDraft() }
            else if fullScreen { model.capture.finish() }
            else { model.sheet = .endpoints }
        case 48:
            guard board.selected != nil, anchor == nil, !flags.contains(.control) else { return false }
            board.activeEnd = board.activeEnd.other
            inspectEndpoint()
        case 51, 117:
            if anchor != nil { cancelDraft() }
            else if let selected = board.selected { board.remove(selected.id) }
            hideCursorInfo()
        case 49:
            guard !fullScreen else { return false }
            spaceDown = true
            NSCursor.openHand.set()
        case 123...126:
            guard let distance = event.rulerNudge(step: model.arrowStep) else { return false }
            let x = distance.x, y = distance.y
            if let anchor {
                let last = target?.point ?? anchor
                let point = CGPoint(x: last.x + x, y: last.y + y).clamped(to: picture.raster.size)
                target = SnapResult(point: point)
                keyboardTarget = true
                draft = editing?.end == .start ? Segment(start: point, end: anchor) : Segment(start: anchor, end: point)
                needsDisplay = true
            } else if board.selected != nil {
                board.nudge(dx: x, dy: y)
                inspectEndpoint()
            } else { return false }
        default:
            guard !flags.contains(.option) else { return false }
            switch key {
            case "s": model.snap.toggle()
            case "l": model.loupe.toggle()
            case "h": model.showLabels.toggle()
            case "m":
                if !event.isARepeat { beginLine(at: .midpoint) }
                return true
            case "t" where fullScreen: model.barAtTop.toggle()
            case "r":
                if let selected = board.selected { board.toggleReference(selected.id) }
            case "u": model.cycleUnit()
            case "f" where !fullScreen: fit()
            case "z" where !fullScreen:
                if flags.contains(.shift) && !compact { zoomToAllLines() }
                else { zoomToSelection() }
            default: return false
            }
            if let pointer, !keyboardTarget { updateTarget(at: pointer, flags: flags) }
        }
        needsDisplay = true
        return true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let v = viewport else { return nil }
        let at = convert(event.locationInWindow, from: nil)
        let visible = board.visible
        let label = model.showLabels ? markings.labelID(at: at, in: v, source: picture.id) : nil
        if let hit = visible.first(where: { $0.id == label }) ??
            visible.last(where: { $0.line.distance(to: v.source(at)) * v.scale < 8 }) {
            board.select(hit.id)
        }
        hideCursorInfo()
        let menu = NSMenu()
        func add(_ text: String, _ action: Selector) {
            let item = NSMenuItem(title: text, action: action, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        if let line = board.selected {
            add(model.text("Copy %@", model.display(board.length(line, in: model.unit))), #selector(copyValue))
            add(model.text("Copy Details"), #selector(copyDetails))
            menu.addItem(.separator())
            add(board.journal.fixedID == line.id ? model.text("Compare with Previous") : model.text("Use %@ as Reference", line.tag),
                #selector(pinLine))
            if canBeginLine {
                add(model.text(LineAnchor.midpoint.title), #selector(startAtCenter))
                add(model.text(LineAnchor.end.title), #selector(startAtEnd))
            }
            if !fullScreen {
                add(model.text("Edit Endpoints…"), #selector(editCoordinates))
                add(model.text("Zoom to Line"), #selector(revealLine))
            }
            add(model.text("Delete Line"), #selector(deleteLine))
            menu.addItem(.separator())
        }
        add(model.text(model.snap ? "Turn Off Snap" : "Turn On Snap"), #selector(toggleSnap))
        add(model.text(model.loupe ? "Hide Loupe" : "Show Loupe"), #selector(toggleLoupe))
        if fullScreen { add(model.text("Finish Measuring"), #selector(finishCapture)) }
        return menu
    }

    @objc func copy(_ sender: Any?) { model.copy(.value) }
    @objc func paste(_ sender: Any?) { model.paste() }

    @objc private func copyValue() { model.copy(.value) }
    @objc private func copyDetails() { model.copy(.detail) }
    @objc private func pinLine() { if let line = board.selected { board.toggleReference(line.id) } }
    @objc private func startAtCenter() { beginLine(at: .midpoint) }
    @objc private func startAtEnd() { beginLine(at: .end) }
    @objc private func deleteLine() { if let line = board.selected { board.remove(line.id) } }
    @objc private func editCoordinates() { model.sheet = .endpoints }
    @objc private func revealLine() { zoomToSelection() }
    @objc private func toggleSnap() { model.snap.toggle() }
    @objc private func toggleLoupe() { model.loupe.toggle() }
    @objc private func finishCapture() { model.capture.finish() }
}
