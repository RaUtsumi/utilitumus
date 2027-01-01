import SwiftUI
import Carbon.HIToolbox

/// Only the Center owns the shortcut. A pending request survives a closed main window.
@MainActor final class AssistantAccess: ObservableObject {
    static let shared = AssistantAccess()
    private static let preference = "Assistant.GlobalShortcut"
    @Published private(set) var enabled = false
    @Published private(set) var conflict = false
    @Published private(set) var pending = false
    @Published private(set) var invocation = 0
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private init() {}

    func start() {
        if Kit.defaults.bool(forKey: Self.preference) { setEnabled(true) }
    }

    func request() { pending = true; invocation &+= 1 }
    func consume() { pending = false }

    func setEnabled(_ value: Bool) {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
        conflict = false
        enabled = false
        Kit.defaults.removeObject(forKey: Self.preference)
        guard value else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let id = EventHotKeyID(signature: 0x55544153, id: 1) // UTAS
        guard InstallEventHandler(target, assistantKeyPressed, 1, &type, nil, &handler) == noErr,
              RegisterEventHotKey(UInt32(kVK_ANSI_K), UInt32(controlKey | shiftKey), id, target,
                                  UInt32(kEventHotKeyExclusive), &hotKey) == noErr else {
            if let handler { RemoveEventHandler(handler) }
            handler = nil
            conflict = true
            return
        }
        enabled = true
        Kit.defaults.set(true, forKey: Self.preference)
    }
}

private func assistantKeyPressed(_ next: EventHandlerCallRef?, _ event: EventRef?,
                                 _ context: UnsafeMutableRawPointer?) -> OSStatus {
    var id = EventHotKeyID()
    guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                            nil, MemoryLayout<EventHotKeyID>.size, nil, &id) == noErr,
          id.signature == 0x55544153, id.id == 1 else { return OSStatus(eventNotHandledErr) }
    DispatchQueue.main.async {
        let access = AssistantAccess.shared
        if access.enabled { access.request() }
    }
    return noErr
}
