import Carbon.HIToolbox

/// Register individual shortcuts without monitoring anyone's keyboard.
@MainActor
final class ScreenShortcut {
    enum Command: UInt32, CaseIterable, Sendable {
        case freeze = 1, live

        var keyCode: UInt32 {
            switch self {
            case .freeze: UInt32(kVK_ANSI_F)
            case .live: UInt32(kVK_ANSI_L)
            }
        }

        private var letter: String { self == .live ? "L" : "F" }
        var keyLabel: String { "⌥" + letter }
        var settingsKey: String { "⌥ Option + " + letter }

        func key(registered: Bool) -> String {
            registered ? keyLabel : (self == .live ? "⇧⌘L" : "⇧⌘M")
        }

        static func enabled(live: Bool, freeze: Bool, voiceOver: Bool) -> [Command] {
            // Keep the existing VoiceOver pause and menu bar alternatives.
            guard !voiceOver else { return [] }
            return allCases.filter { $0 == .live ? live : freeze }
        }
    }

    private static weak var owner: ScreenShortcut?
    private var keys: [Command: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private let action: (Command) -> Void

    init?(_ requested: [Command], action: @escaping (Command) -> Void) {
        guard !requested.isEmpty, Self.owner == nil else { return nil }
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var key = EventHotKeyID()
            guard let event,
                  GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x50494341, let command = Command(rawValue: key.id) else {
                return OSStatus(eventNotHandledErr)
            }
            Task { @MainActor in
                if let owner = ScreenShortcut.owner, owner.contains(command) { owner.action(command) }
            }
            return noErr
        }, 1, &type, nil, &handler)
        guard installed == noErr else { return nil }
        for command in requested where keys[command] == nil {
            var ref: EventHotKeyRef?
            let ident = EventHotKeyID(signature: 0x50494341, id: command.rawValue)
            let result = RegisterEventHotKey(command.keyCode, UInt32(optionKey),
                                             ident, GetApplicationEventTarget(), 0, &ref)
            if result == noErr { keys[command] = ref }
        }
        guard !keys.isEmpty else { invalidate(); return nil }
        Self.owner = self
    }

    func contains(_ command: Command) -> Bool { keys[command] != nil }

    func invalidate() {
        for key in keys.values { UnregisterEventHotKey(key) }
        keys.removeAll()
        if let handler { RemoveEventHandler(handler); self.handler = nil }
        if Self.owner === self { Self.owner = nil }
    }
}
