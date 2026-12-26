import AppKit

/// The system owns the permission prompt. A return from System Settings
/// checks the grant without issuing another request or reading any pixels.
@MainActor
struct DesktopPermission {
    let check: () -> Bool
    let request: () -> Bool

    static let system = DesktopPermission(check: { CGPreflightScreenCaptureAccess() },
                                          request: { CGRequestScreenCaptureAccess() })
}

extension RulerModel {
    /// Give Launch Services time to deliver an open-document event before
    /// interpreting a new window as a request for the desktop.
    func meterBecameActive() {
        guard !Self.isTesting, meter.screen == .opening || meter.screen == .needsAccess else { return }
        meter.pendingActivation?.cancel()
        meter.pendingActivation = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            guard let self, let window = mainWindow, window.isVisible, !window.isMiniaturized,
                  NSApp.isActive, NSApp.modalWindow == nil, window.attachedSheet == nil else { return }
            activateMeter(permission: .system) { liveControl.startDesktop() }
        }
    }

    func activateMeter(permission: DesktopPermission, start: () -> Void) {
        guard ready, meter.compact, meter.screen == .opening || meter.screen == .needsAccess else { return }
        let shouldAsk = meter.screen == .opening && !meter.askedForScreen
        meter.screen = .requesting
        var approved = permission.check()
        if !approved && shouldAsk {
            meter.askedForScreen = true
            approved = permission.request() || permission.check()
        }
        // The request can run a nested event loop. A Finder open or a
        // dismissal that happened during it takes precedence.
        guard meter.screen == .requesting else { return }
        meter.screen = approved ? .stopped : .needsAccess
        if approved {
            recordingGuide.dismiss()
            if ready { start() }
        } else if shouldAsk && !Self.isTesting {
            recordingGuide.followSettings(host: mainWindow, text: text)
        }
    }
}
