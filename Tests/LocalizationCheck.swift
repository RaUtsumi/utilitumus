import Foundation
import Observation

@main
struct LocalizationCheck {
    static func main() {
        let strings = InterfaceStrings.shared
        let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
        defer { Kit.defaults.removePersistentDomain(forName: suite) }
        precondition(InterfaceLanguage.allCases.map(\.rawValue) == ["ru", "en", "es"])
        precondition(strings.language == .russian)
        precondition(localizedUI("Настройки") == "Настройки")
        let change = DispatchSemaphore(value: 0)
        withObservationTracking {
            _ = localizedUI("Настройки")
        } onChange: {
            change.signal()
        }
        for (lang, settings) in [(InterfaceLanguage.english, "Settings"), (.spanish, "Ajustes")] {
            strings.language = lang
            precondition(localizedUI("Настройки") == settings, localizedUI("Настройки"))
            precondition(localizedUI("Windows 🪟") == "Windows 🪟")
            for key in ["Главная", "Магазин", "Оболочка", "О проекте", "Настройки", "Обновления",
                        "Эквалайзер", "Лимитер", "Высота", "Реверб", "Сохранить", "Сбросить", "Ровно",
                        "только что", "вчера", "Нужен файл до 64 КБ", "Как было", "Пока не выключишь",
                        "Записи в пространствах не вытесняются лимитом истории. Закрепляй правым кликом по карточке.",
                        "Громкость до 400 % с мягким ограничением. Микшер работает и без Utilitumus. Выключи модуль или выйди из Микшера, и всё вернётся как было.",
                        "Общие элементы", "Репорты", "Закрываю программы…", "Возвращаю программы…",
                        "Язык интерфейса", "Стор", "по приложениям", "прокрутка обратная"] {
                precondition(localizedUI(key) != key, key)
            }
            precondition(localizedFormat("%@ ГБ", "1.5") == "1.5 GB")
            let formatted = localizedFormat("Включено %@ из %@", "a%@b", "9")
            precondition(formatted.contains("a%@b") && formatted.contains("9"))
            precondition(!formatted.contains("Включено"))
            Kit.defaults.set(lang.rawValue, forKey: InterfaceLanguage.key)
            precondition(InterfaceStrings().language == lang)
        }
        precondition(change.wait(timeout: .now()) == .success)
        Kit.defaults.set("zh-Hans", forKey: InterfaceLanguage.key)
        precondition(InterfaceStrings().language == .russian)
        precondition(Kit.defaults.string(forKey: InterfaceLanguage.key) == "ru")
        precondition(InterfaceLanguage.spanish.translate("a", in: ["a": ["EN", "ES", "legacy"]]) == "ES")
        Kit.defaults.set("unknown", forKey: InterfaceLanguage.key)
        precondition(InterfaceStrings().language == .russian)
        precondition(InterfaceLanguage.english.translate("a", in: ["a": []]) == "a")
        print("OK: language switch, fallback, persistence and substitution")
    }
}
