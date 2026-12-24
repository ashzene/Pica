import AppKit

/// A quit request never starts a save. If a confirmed save is underway, let
/// its atomic write finish before quitting. Failed writes leave the app open.
@MainActor
final class SaveLifecycle: NSObject, NSApplicationDelegate {
    weak var model: RulerModel?
    private(set) var quitAfterSaving: Task<Void, Never>?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows visible: Bool) -> Bool {
        // Only an explicit reopen of a closed, empty meter starts a new
        // preview. Switching apps after Esc must never resume capture.
        if !visible, let model, model.ready, model.meter.compact,
           model.meter.screen == .stopped, !model.hasDocument {
            model.meter.screen = .opening
        }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model?.live != nil { model?.liveControl.finish() }
        return handleQuit { sender.terminate(nil) }
    }

    func handleQuit(whenSaved quit: @escaping @MainActor () -> Void) -> NSApplication.TerminateReply {
        guard let pending = model?.pendingSave else { return .terminateNow }
        guard quitAfterSaving == nil else { return .terminateCancel }
        // terminateLater runs a nested modal loop. Quitting from a main-queue
        // callback can then block the main actor that completes this very save.
        // Resume the normal event loop and repeat the request only on success.
        quitAfterSaving = Task { @MainActor in
            let saved = await pending.value
            quitAfterSaving = nil
            if saved { quit() }
        }
        return .terminateCancel
    }
}
