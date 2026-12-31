import Foundation
import Observation

@main
struct LocalizationCheck {
    static func main() {
        let strings = InterfaceStrings.shared
        let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
        defer { Kit.defaults.removePersistentDomain(forName: suite) }
        precondition(strings.language == .russian)
        precondition(localizedUI("Настройки") == "Настройки")
        let change = DispatchSemaphore(value: 0)
        withObservationTracking {
            _ = localizedUI("Настройки")
        } onChange: {
            change.signal()
        }
        for (lang, settings) in [(InterfaceLanguage.english, "Settings"), (.spanish, "Ajustes"), (.chinese, "设置")] {
            strings.language = lang
            precondition(localizedUI("Настройки") == settings, localizedUI("Настройки"))
            precondition(localizedUI("Windows 🪟") == "Windows 🪟")
            let formatted = localizedFormat("Включено %@ из %@", "a%@b", "9")
            precondition(formatted.contains("a%@b") && formatted.contains("9"))
            precondition(!formatted.contains("Включено"))
            Kit.defaults.set(lang.rawValue, forKey: InterfaceLanguage.key)
            precondition(InterfaceStrings().language == lang)
        }
        precondition(change.wait(timeout: .now()) == .success)
        Kit.defaults.set("unknown", forKey: InterfaceLanguage.key)
        precondition(InterfaceStrings().language == .russian)
        precondition(InterfaceLanguage.english.translate("a", in: ["a": []]) == "a")
        print("OK: language switch, fallback, persistence and substitution")
    }
}
