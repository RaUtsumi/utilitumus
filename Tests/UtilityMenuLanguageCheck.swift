import AppKit

@main struct UtilityMenuLanguageCheck {
    @MainActor static func main() {
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        let samples: [Module: [String]] = [
            .awake: ["Mac не уснёт", "Mac засыпает как обычно"],
            .brightness: ["Затемнение на паузе", "Нет экранов"],
            .browser: ["Ссылки открывает Utilitumus", "Не браузер по умолчанию"],
            .clipboard: ["Ждёт ключ истории от Utilitumus", "Нет доступа к истории", "Помнит буфер обмена"],
            .fans: ["Вентиляторы по настройкам", "Вентиляторы у macOS", "Максимум в игре", "Перегрев: вентиляторы у macOS"],
            .keyboard: ["Fn · по приложениям", "по приложениям", "нет включённых фишек"],
            .load: ["Следит за нагрузкой", "Выключена"],
            .menubar: ["Группа свёрнута", "Группа раскрыта"],
            .mixer: ["Громкость по программам", "Нет разрешения на запись системного звука"],
            .power: ["Следит за зарядом"],
            .sound: ["слежу за микрофоном"],
            .speak: ["Читает выделенное по ⌃S", "Читает через меню «Службы»; для ⌃S нужен Универсальный доступ"],
            .voice: ["⌥V · модель не скачана"],
            .windows: ["Привязка к краям включена", "Занято сочетаний — 2", "Сочетаний — 17"]
        ]
        let actions: [Module: [String]] = [
            .fans: ["Полная мощность", "Все в режим «Авто»", "Выключить полную мощность"],
            .awake: ["Можно спать", "Не спать"], .clipboard: ["Открыть панель"],
            .power: ["Обновить показания"], .windows: ["Приостановить закрепление", "Возобновить закрепление", "Обновить положение панели"],
            .brightness: ["Синхронизировать с MacBook", "Вернуть затемнение", "Темнее на 10%", "Светлее на 10%"]
        ]
        precondition(Set(samples.keys) == Set(Module.allCases))
        var failures = Set<String>()
        for (module, lines) in samples {
            let menu = NSMenu()
            var status = ""
            let quick = (actions[module] ?? []).map { LinkQuickAction(title: $0, action: Data()) }
            let builder = MenuBarIconItem(module: module, content: { .init(status: status, actions: quick) },
                perform: { _ in fatalError() }, hubItem: {
                    NSMenuItem(title: MenuBarIcon.HubAction.open(URL(fileURLWithPath: "/mock")).title, action: nil, keyEquivalent: "")
                }, hide: { fatalError() })
            defer { builder.remove() }
            precondition(builder.usesTemplateIcon, "Expected a monochrome menu bar icon for \(module.rawValue)")
            for lang in ["ru", "en", "es", "en"] {
                Kit.defaults.set(lang, forKey: InterfaceLanguage.key)
                for line in lines {
                    status = line
                    builder.menuNeedsUpdate(menu)
                    let rows = menu.items.filter { !$0.isSeparatorItem }.map(\.title)
                    precondition(rows.count == quick.count + 3)
                    if lang == "en", module == .fans, line == lines.first {
                        precondition(rows == ["Fans use your settings", "Full Power", "Set All to Auto",
                                              "Turn Off Full Power", "Open in Utilitumus", "Hide Icon"])
                    }
                    if lang == "ru" { precondition(rows.first == line); continue }
                    for text in rows where text.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil {
                        failures.insert(module.rawValue + " " + text)
                    }
                    for token in ["⌃S", "⌥V", "17", "2"] where line.contains(token) {
                        precondition(rows[0].contains(token))
                    }
                }
            }
        }
        let battery = BatteryDevice(id: "mock", name: "Мой Mac", sample: BatterySample(level: 75, full: 5000, volts: 10, amps: 2),
                                    source: "От сети", minutes: 85)
        precondition(battery.menuLine == "Мой Mac · 75% · On AC power")
        precondition(BatteryMenu.power.title(battery) == "+20.0 W")
        precondition(battery.timeText == "1 hr 25 min" && battery.values["Полная ёмкость"] == "5000 mAh")
        precondition(MenuBarIcon.statusTitle("Мой микрофон", module: .sound) == "Мой микрофон")
        var mac = battery
        mac.id = "mac"
        mac.name = "Этот Mac"
        mac.details = ["Адаптер": "140 Вт", "Напряжение ячеек": "4.227 · 4.228 · 4.225 В",
                       "Номинальная ёмкость": "7709 мА·ч · 88.7%", "Контроллер": "bq40z651",
                       "Записано на SSD с запуска": "138,63 GB", "Модель Mac": "MacBookPro18,1"]
        mac.lifetime = ["Максимальное напряжение": "12 В", "Пиковый ток зарядки": "3 А", "Время работы": "10 ч"]
        let original = mac
        for language in ["en", "es", "ru", "en"] {
            Kit.defaults.set(language, forKey: InterfaceLanguage.key)
            InterfaceStrings.shared.language = InterfaceLanguage.stored()
            let readings = mac.values.merging(mac.lifetimeReadings) { first, _ in first }
            if language == "ru" {
                precondition(mac.displayName == "Этот Mac" && readings["Адаптер"] == "140 Вт")
            } else {
                for (key, value) in readings {
                    precondition((localizedUI(key) + value).range(of: "[А-Яа-яЁё]", options: .regularExpression) == nil, key)
                }
                precondition(readings["Номинальная ёмкость"] == "7709 mAh · 88.7%")
                precondition(readings["Напряжение ячеек"] == "4.227 · 4.228 · 4.225 V")
                precondition(readings["Адаптер"] == "140 W" && readings["Контроллер"] == "bq40z651")
                precondition(mac.displayName == (language == "en" ? "This Mac" : "Este Mac"))
            }
            precondition(mac == original)
        }
        mac.id = "phone"
        precondition(mac.displayName == "Этот Mac")
        if !failures.isEmpty { print(failures.sorted()); exit(1) }
        print("OK: all \(samples.count) utility menus, ru → en → es → en")
    }
}
