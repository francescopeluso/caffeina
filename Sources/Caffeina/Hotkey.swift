import Carbon.HIToolbox

@MainActor
final class Hotkey {
    static let shared = Hotkey()
    static let label = "⌃⌥⌘C"

    var onPress: () -> Void = {}
    var isEnabled = false { didSet { isEnabled ? register() : unregister() } }

    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    private func register() {
        guard ref == nil else { return }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                MainActor.assumeIsolated { Hotkey.shared.onPress() }
                return noErr
            }, 1, &spec, nil, &handler)
        }
        let id = EventHotKeyID(signature: OSType(0x4346_4E41), id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey | cmdKey), id, GetApplicationEventTarget(), 0, &ref)
    }

    private func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
