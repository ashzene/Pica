import SwiftUI

/// A nonactivating source for dragging Pica while System Settings owns the keyboard.
@MainActor
final class RecordingGuide: NSObject, NSWindowDelegate {
    private(set) var panel: NSPanel?
    private var tracking: Task<Void, Never>?
    private weak var loweredMeter: NSWindow?
    private var lastPlacement: CGRect?

    /// Only follow a settings window the user just asked to open. Stop on
    /// close, a change of app, or if Settings never appears.
    func followSettings(host: NSWindow?, text: AppText,
                        window: @escaping @MainActor () -> CGRect? = RecordingGuide.settingsWindow) {
        dismiss()
        let deadline = ContinuousClock.now + .seconds(8)
        if let frame = window() { _ = position(nextTo: frame, host: host, text: text) }
        tracking = Task { @MainActor [weak self, weak host] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                guard let self, !Task.isCancelled else { return }
                if let frame = window(), self.position(nextTo: frame, host: host, text: text) { continue }
                if self.panel != nil || ContinuousClock.now >= deadline {
                    self.dismiss()
                    return
                }
            }
        }
    }

    func dismiss() {
        tracking?.cancel()
        tracking = nil
        panel?.delegate = nil
        panel?.orderOut(nil)
        panel = nil
        lastPlacement = nil
        if let loweredMeter, loweredMeter.level == .normal { loweredMeter.level = .floating }
        loweredMeter = nil
    }

    func windowWillClose(_ notification: Notification) { dismiss() }

    private func position(nextTo window: CGRect, host: NSWindow?, text: AppText) -> Bool {
        let card = panel ?? makePanel(text: text)
        guard let frame = Self.placement(nextTo: window, size: card.frame.size,
                                         screens: NSScreen.screens.map(\.visibleFrame)) else { return false }
        if panel == nil {
            if let host, host.level == .floating {
                loweredMeter = host
                host.level = .normal
            }
            panel = card
        }
        if frame != lastPlacement {
            card.setFrameOrigin(frame.origin)
            lastPlacement = frame
        }
        if !card.isVisible {
            card.layoutIfNeeded()
            card.orderFrontRegardless()
        }
        return true
    }

    private func makePanel(text: AppText) -> NSPanel {
        let content = NSHostingView(rootView: RecordingInstructions(text: text).environment(\.locale, text.locale))
        let panel = NSPanel(contentRect: CGRect(origin: .zero, size: content.fittingSize),
                            styleMask: [.nonactivatingPanel, .titled, .closable],
                            backing: .buffered, defer: false)
        panel.delegate = self
        panel.title = ScreenAccessIcon.versionTitle
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isRestorable = false
        panel.isExcludedFromWindowsMenu = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.contentView = content
        return panel
    }

    // The visible frame needs no access to screen pixels, window titles,
    // accessibility objects or input events.
    private static func settingsWindow() -> CGRect? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.bundleIdentifier == "com.apple.systempreferences",
              let top = NSScreen.screens.first?.frame.maxY,
              let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return nil }
        for row in rows where row[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier {
            guard row[kCGWindowLayer as String] as? Int == 0,
                  let box = row[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: box as CFDictionary),
                  rect.width >= 450, rect.height >= 300 else { continue }
            return CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
        }
        return nil
    }

    /// Use the screen with the most visible settings content. A maximized
    /// window leaves no outside space, so use the leading edge of its sidebar.
    static func placement(nextTo window: CGRect, size: CGSize, screens: [CGRect]) -> CGRect? {
        func area(_ screen: CGRect) -> CGFloat {
            let visible = window.intersection(screen)
            return visible.isEmpty ? 0 : visible.width * visible.height
        }
        guard let screen = screens.max(by: { area($0) < area($1) }), area(screen) > 0 else { return nil }
        let safe = screen.insetBy(dx: 8, dy: 8)
        guard safe.width >= size.width, safe.height >= size.height else { return nil }
        let leading = window.minX - size.width - 12
        let trailing = window.maxX + 12
        let x: CGFloat
        if leading >= safe.minX { x = leading }
        else if trailing + size.width <= safe.maxX { x = trailing }
        else { x = max(safe.minX, min(window.minX + 8, safe.maxX - size.width)) }
        let y = max(safe.minY, min(window.maxY - 60 - size.height, safe.maxY - size.height))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }
}

extension RulerModel {
    func openRecordingSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"),
              NSWorkspace.shared.open(url) else {
            notice = Notice(title: text("Allow Screen Recording"),
                            message: text("Allow this copy of Pica in System Settings → Privacy & Security → Screen & System Audio Recording."))
            return
        }
        recordingGuide.followSettings(host: mainWindow, text: text)
    }
}
