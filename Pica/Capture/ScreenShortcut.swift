import Carbon.HIToolbox

/// A registered shortcut receives only this chord. No key logger, input monitoring
/// or Accessibility permission is required.
@MainActor
final class ScreenShortcut {
    private static weak var owner: ScreenShortcut?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init?(action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let signature: OSType = 0x50494341
        let ident = EventHotKeyID(signature: signature, id: 1)
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            guard let event,
                  GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x50494341, key.id == 1 else { return OSStatus(eventNotHandledErr) }
            Task { @MainActor in ScreenShortcut.owner?.action() }
            return noErr
        }, 1, &type, nil, &handler)
        guard installed == noErr else { return nil }
        let result = RegisterEventHotKey(UInt32(kVK_ANSI_M), UInt32(controlKey | optionKey),
                                         ident, GetApplicationEventTarget(), 0, &hotKey)
        guard result == noErr else { invalidate(); return nil }
        ScreenShortcut.owner = self
    }

    func invalidate() {
        if let hotKey { UnregisterEventHotKey(hotKey); self.hotKey = nil }
        if let handler { RemoveEventHandler(handler); self.handler = nil }
        if ScreenShortcut.owner === self { ScreenShortcut.owner = nil }
    }
}
