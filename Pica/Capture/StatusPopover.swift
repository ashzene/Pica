import AppKit

/// Some status items dismiss themselves on any mouse down outside their app.
/// Check only when entering the meter or returning to measurement. Reuse
/// the anonymous shapes from this lookup before the popover can disappear.
@MainActor struct StatusPopover {
    let screen: LiveScreen
    /// Top-left origin in the display's local point coordinates.
    let frame: CGRect
    var outlines: WindowOutlines?
    var pixels: CGRect {
        frame.applying(CGAffineTransform(scaleX: screen.scale, y: screen.scale)).integral
            .intersection(CGRect(origin: .zero, size: screen.pixels))
    }

    struct Snapshot {
        let popup: StatusPopover
        let image: Raster
        let preview: CGImage?
        @MainActor var outlines: WindowOutlines? { popup.outlines }
        var screen: LiveScreen { popup.screen }

        @MainActor init(_ popup: StatusPopover, image: Raster) {
            self.popup = popup
            self.image = image
            preview = image.image.cropping(to: popup.pixels)
        }
    }

    static func display(in screens: [LiveScreen]) -> StatusPopover? {
        let attached = NSScreen.screens
        let desktop = screens.filter { grid in
            !grid.isWindow && attached.contains { $0.screenID == grid.id && $0.frame == grid.frame }
        }
        guard !desktop.isEmpty, let top = attached.first?.frame.maxY,
              let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                     kCGNullWindowID) as? [[String: Any]] else { return nil }
        return locate(in: desktop, top: top, windows: rows, excluding: ProcessInfo.processInfo.processIdentifier)
    }

    static func locate(in screens: [LiveScreen], top: CGFloat, windows: [[String: Any]],
                       excluding pid: pid_t) -> StatusPopover? {
        for row in windows {
            guard let layer = row[kCGWindowLayer as String] as? Int,
                  layer == NSWindow.Level.statusBar.rawValue || layer == NSWindow.Level.popUpMenu.rawValue ||
                    layer == NSWindow.Level.mainMenu.rawValue,
                  let owner = row[kCGWindowOwnerPID as String] as? NSNumber, owner.int32Value != pid,
                  (row[kCGWindowAlpha as String] as? NSNumber)?.doubleValue != 0,
                  let box = row[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: box as CFDictionary),
                  bounds.width >= 60, bounds.height >= 44 else { continue }
            // Quartz uses a top-left origin, while the live screen uses AppKit points.
            // Skip the menu bar itself, its icons and full-display overlays.
            if let grid = screens.first(where: { grid in
                let frame = grid.frame
                let inset = bounds.minY - (top - frame.maxY)
                return !grid.isWindow && (0...72).contains(inset) &&
                    bounds.midX >= frame.minX && bounds.midX < frame.maxX &&
                    bounds.width < frame.width * 0.9 && bounds.height < frame.height
            }) {
                let local = bounds.offsetBy(dx: -grid.frame.minX, dy: grid.frame.maxY - top)
                let outlines = WindowOutlines(screen: grid, top: top, windows: windows, excluding: pid)
                return StatusPopover(screen: grid, frame: local.intersection(CGRect(origin: .zero, size: grid.frame.size)),
                                      outlines: outlines)
            }
        }
        return nil
    }
}
