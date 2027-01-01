import Foundation
import Carbon.HIToolbox

enum Kit {
    static let domain = "local.utilitumus.test.assistant.\(UUID().uuidString)"
    static let defaults = UserDefaults(suiteName: domain)!
}

@main struct AssistantAccessCheck {
    @MainActor static func main() {
        defer { Kit.defaults.removePersistentDomain(forName: Kit.domain) }
        let access = AssistantAccess.shared
        access.start()
        precondition(!access.enabled && !access.pending)
        access.request()
        precondition(access.pending && access.invocation == 1)
        access.consume()
        precondition(!access.pending)
        access.request()
        precondition(access.pending && access.invocation == 2)
        print("OK — local default and repeat opening requests")

        // Opt in only on an interactive Mac. Never take an existing binding.
        guard CommandLine.arguments.contains("--shortcut") else { return }
        var holder: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_K), UInt32(controlKey | shiftKey),
                                         EventHotKeyID(signature: 0x44554D4D, id: 5), GetApplicationEventTarget(),
                                         UInt32(kEventHotKeyExclusive), &holder)
        guard status == noErr, let holder else {
            print("SKIP — shortcut unavailable for the test")
            return
        }
        access.setEnabled(true)
        precondition(access.conflict && !access.enabled)
        UnregisterEventHotKey(holder)
        access.setEnabled(true)
        precondition(access.enabled && !access.conflict)
        access.setEnabled(false)
        precondition(!access.enabled)
        print("OK — exclusive shortcut conflict, retry and release")
    }
}
