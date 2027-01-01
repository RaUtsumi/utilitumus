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
        if !failures.isEmpty { print(failures.sorted()); exit(1) }
        print("OK: all \(samples.count) utility menus, ru → en → es → en")
    }
}
