import AppKit
import UniformTypeIdentifiers

enum CopyKind { case value, detail, table, color }

@MainActor
extension RulerModel {
    func copy(_ kind: CopyKind, of line: Reading? = nil) {
        let content: String
        let message: String
        switch kind {
        case .table:
            guard !board.journal.readings.isEmpty else { return }
            content = table(separator: "\t")
            message = text("Copied all measurements")
        case .color:
            if let live {
                guard let lens = live.lens else { return }
                content = lens.color
            } else {
                guard let location = canvas?.target?.point ?? board.selected?.line[board.activeEnd] else { return }
                content = board.current.raster.hex(at: location)
            }
            message = text("Copied %@", text.color(content))
        case .value, .detail:
            let active = live == nil ? board.selected : live?.readout?.reading
            guard live?.previewing != true, let selected = line ?? active else { return }
            guard let length = board.length(selected, in: unit) else { show(.calibration); return }
            if kind == .value {
                content = display(length)
                message = text("Copied %@", text.color(content))
            } else {
                content = detail(selected)
                message = text("Copied measurement details")
            }
        }
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        if clipboard.setString(content, forType: .string) { announce(message) }
    }

    func detail(_ reading: Reading) -> String {
        guard let source = board.picture(reading.source) else { return "" }
        let line = reading.line
        let cal = source.calibration
        func point(_ p: CGPoint) -> String { "(" + Input.exact(p.x) + ", " + Input.exact(p.y) + ")" }
        var result = reading.tag + " · " + title(reading) + " — " + lengthText(reading)
        result += "\n" + text.pictureName(source) + " · " + source.sizeLabel + " · " + source.densityLabel
        if source.needsScaleCheck { result += " " + text("(unverified)") }
        if unit.isWeb { result += "\n" + text("Web") + " · " + cal.webScaleLabel + " · " + Readout.number(cal.rootFont) + " CSS px/rem" }
        if unit.isPhysical { result += "\n" + Readout.number(cal.pixelsPerInch, digits: 6) + " " + text("image px/in") }
        result += "\n" + point(line.start) + " → " + point(line.end) + " px"
        result += "\nΔx " + display(cal.convert(line.dx, to: unit))
        result += " · Δy " + display(cal.convert(line.dy, to: unit)) + " · " + number(line.angle) + "°"
        if let delta = board.comparison(reading, in: unit) {
            result += "\n" + text("vs %@", delta.reference) + "   " + differenceText(delta.difference, for: reading)
            if let percentage = delta.percentage { result += " (" + number(percentage, signed: true) + "%)" }
            if let source = board.scaleToVerify(for: reading, in: unit) {
                result += " · " + text("Estimated scale for %@", source.tag)
            }
        }
        return result
    }

    /// Locale-independent numeric fields for spreadsheet round trips. Preserve the raw coordinates.
    func table(separator: String) -> String {
        func escape(_ value: String) -> String {
            var plain = value.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")
            if let first = plain.trimmingCharacters(in: .whitespaces).first, "=+-@".contains(first) {
                plain = "'" + plain
            }
            if separator == "," { return "\"" + plain.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
            return plain
        }
        func raw(_ n: CGFloat?) -> String { n.map { String(Double($0)) } ?? "" }
        var rows = [["Line", "Name", "Source", "Start X (px)", "Start Y (px)", "End X (px)", "End Y (px)",
                     "Length (px)", "px/pt", "px/CSS px", "Root font (CSS px)", "PPI", "Unit", "Length",
                     "Angle (deg)", "Reference", "Delta", "Difference (%)", "Reference length",
                     "Delta X (px)", "Delta Y (px)", "Scale status", "Web input",
                     "Target length", "Target unit"].joined(separator: separator)]
        for item in board.journal.readings {
            guard let source = board.picture(item.source) else { continue }
            let c = source.calibration
            let d = board.comparison(item, in: unit)
            let line = item.line
            let webInput: String
            switch c.webScale {
            case .pageZoom: webInput = "Page zoom"
            case .imagePixelsPerCSSPixel: webInput = "Pixels per CSS px"
            }
            let target = board.journal.target
            let reference = target?.label(for: line) ?? board.journal.reference(for: item.id)?.tag ?? ""
            let fields = [item.tag, escape(item.name), escape(source.name), raw(line.start.x), raw(line.start.y),
                          raw(line.end.x), raw(line.end.y), raw(line.length), raw(c.pixelsPerPoint), raw(c.pixelsPerCSSPixel),
                          raw(c.rootFont), raw(c.pixelsPerInch), unit.rawValue, raw(board.length(item, in: unit)),
                          raw(line.angle), reference, raw(d?.difference), raw(d?.percentage), raw(d?.value),
                          raw(line.dx), raw(line.dy), source.needsScaleCheck ? "Unverified" : "Verified", webInput,
                          raw(target?.amount(for: line)), target?.unit.rawValue ?? ""]
            rows.append(fields.joined(separator: separator))
        }
        return rows.joined(separator: "\n")
    }

    func save(csv: Bool) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [csv ? .commaSeparatedText : .png]
        panel.nameFieldStringValue = text(csv ? "Pica Measurements.csv" : "Pica Markup.png")
        panel.message = text(csv ? "Export all measurements as a table." : "Save this image with its visible measurement lines.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            if csv { try table(separator: ",").write(to: url, atomically: true, encoding: .utf8) }
            else { try markedImage().write(to: url, options: .atomic) }
            announce(text("Saved %@", url.lastPathComponent))
        } catch { notice = Notice(title: text("Couldn’t save file"), message: text.errorMessage(error)) }
    }

    func markedImage() throws -> Data {
        let picture = board.current
        let image = picture.raster
        let factor = min(3, max(1, picture.calibration.pixelsPerPoint))
        let size = CGSize(width: image.size.width / factor, height: image.size.height / factor)
        let bounds = CGRect(origin: .zero, size: size)
        let composed = try Raster(width: image.width, height: image.height) { ctx in
            ctx.draw(image.image, in: CGRect(origin: .zero, size: image.size))
            ctx.translateBy(x: 0, y: image.size.height)
            ctx.scaleBy(x: factor, y: -factor)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
            defer { NSGraphicsContext.restoreGraphicsState() }
            var pen = Annotations(viewport: Viewport(size: image.size, bounds: bounds, scale: 1 / factor, origin: .zero),
                                  bounds: bounds, raster: image)
            let visible = board.visible
            for item in visible {
                let base = item.id == board.journal.fixedID
                pen.line(item.line, tag: item.tag + (base ? " · " + text("Ref") : ""), caption: caption(board.length(item, in: unit)),
                         color: base ? Ink.orange : Ink.blue, handles: false)
            }
            if showLabels, let mark = AngleMark(in: visible, activeID: board.selected?.id, fixedID: board.journal.fixedID) {
                pen.protect(visible)
                pen.angle(mark, model: self)
            }
        }
        let rep = NSBitmapImageRep(cgImage: composed.image)
        rep.size = size
        guard let data = rep.representation(using: .png, properties: [:]) else { throw PictureError.allocation }
        return data
    }
}
