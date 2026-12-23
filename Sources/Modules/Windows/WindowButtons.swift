import AppKit
import Carbon.HIToolbox

/// Дополнительные кнопки мыши. Вызов AX переносим за пределы callback системного перехвата.
@MainActor final class WindowButtons {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var commands: [WindowShortcut: String] = [:]
    private var consumed: Set<UInt32> = []
    private var perform: ((String) -> Void)?

    func install(_ bindings: [String: WindowShortcut], perform: @escaping (String) -> Void) -> Bool {
        stop()
        guard !bindings.isEmpty else { return true }
        self.perform = perform
        for (id, shortcut) in bindings { commands[shortcut] = id }
        let mask = (CGEventMask(1) << CGEventType.otherMouseDown.rawValue) | (CGEventMask(1) << CGEventType.otherMouseUp.rawValue)
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: { _, type, event, pointer in
            guard let pointer else { return Unmanaged.passUnretained(event) }
            return MainActor.assumeIsolated {
                let buttons = Unmanaged<WindowButtons>.fromOpaque(pointer).takeUnretainedValue()
                return buttons.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            }
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
              let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }
        self.port = tap
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let port { CGEvent.tapEnable(tap: port, enable: false); CFMachPortInvalidate(port) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        port = nil
        source = nil
        perform = nil
        commands.removeAll()
        consumed.removeAll()
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        let number = event.getIntegerValueField(.mouseEventButtonNumber)
        guard (2...31).contains(number) else { return false }
        let key = UInt32(number) + WindowShortcut.mouseBase
        if type == .otherMouseUp { return consumed.remove(key) != nil }
        let flags = NSEvent.ModifierFlags(rawValue: UInt(event.flags.rawValue))
        let shortcut = WindowShortcut(key: key, flags: VoiceHotKey.carbonModifiers(flags))
        guard let id = commands[shortcut] else { return false }
        consumed.insert(key)
        DispatchQueue.main.async { [weak self] in self?.perform?(id) }
        return true
    }
}
