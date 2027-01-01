import AppKit
import SwiftUI

/// Свой значок в строке меню появляется только после явного закрепления утилиты.
enum MenuBarIcon {
    // Older utilities send formatted Russian status lines. Translate only the
    // known templates for this module, keeping the original shortcut or count.
    static func statusTitle(_ source: String, module: Module) -> String {
        let formats: [String]
        switch module {
        case .keyboard where source == "Fn · по приложениям":
            return "Fn · " + localizedUI("по приложениям")
        case .speak:
            formats = ["Читает выделенное по %@", "Читает через меню «Службы»; для %@ нужен Универсальный доступ"]
        case .voice:
            formats = ["%@ · модель не скачана"]
        case .windows:
            formats = ["Занято сочетаний — %@", "Сочетаний — %@"]
        default:
            return localizedUI(source)
        }
        for format in formats {
            let parts = format.components(separatedBy: "%@")
            guard parts.count == 2, source.hasPrefix(parts[0]), source.hasSuffix(parts[1]),
                  source.count > parts[0].count + parts[1].count else { continue }
            return localizedFormat(format, String(source.dropFirst(parts[0].count).dropLast(parts[1].count)))
        }
        return localizedUI(source)
    }

    static func key(_ module: Module) -> String { "MenuBarIcon.\(module.rawValue)" }
    /// Куда утилита кладёт просьбу «открой этот модуль» перед тем, как вывести центр вперёд.
    static let openKey = "Hub.OpenModule"

    static func setting(_ module: Module, defaults: UserDefaults = Kit.defaults) -> Bool? {
        defaults.object(forKey: key(module)) as? Bool
    }

    static func set(_ on: Bool, _ module: Module, defaults: UserDefaults = Kit.defaults) {
        defaults.set(on, forKey: key(module))
    }

    /// Снова как до настройки: значка нет. Открепление и удаление снимают ключ, а `false` пишет
    /// только явное «скрыть значок».
    static func clear(_ module: Module, defaults: UserDefaults = Kit.defaults) {
        defaults.removeObject(forKey: key(module))
    }

    /// Больше значков не закрепить: и у центра, и в окне утилиты.
    static let maxPins = 9
    static let limitNotice = "Закреплено девять значков: сначала открепи один"

    /// Переключатель в окнах: включён только явным «да». Пока ключа нет, переключатель выключен у всех, и экраны
    /// не отличаются от прежних.
    static func switchOn(_ setting: Bool?) -> Bool { setting == true }

    /// Рисует ли значок утилита: только закреплённая, открыт центр или нет. Незакреплённая значка не рисует и при
    /// закрытом центре: иначе в строке меню разом появлялись значки всех утилит. `active` — модуль ведёт она.
    static func utilityShows(setting: Bool?, hubRunning: Bool, active: Bool) -> Bool {
        setting == true && (active || !hubRunning)
    }

    /// Без центра утилита может предложить своё меню или открыть своё окно.
    static func utilityUsesMenu(hubRunning: Bool, usesMenuWithoutHub: Bool = false) -> Bool {
        hubRunning || usesMenuWithoutHub
    }

    enum HubAction: Equatable {
        case download
        case open(URL)

        static let downloadURL = URL(string: "https://github.com/RaUtsumi/utilitumus/releases/latest/download/Utilitumus.zip")!

        static func resolve(running: URL?, registered: @autoclosure () -> URL?) -> Self {
            if let url = running ?? registered() { return .open(url) }
            return .download
        }

        @MainActor var title: String {
            switch self {
            case .download: return localizedUI("Скачать Utilitumus")
            case .open: return localizedUI("Открыть в Utilitumus")
            }
        }
    }

    enum Entry: Equatable {
        case status(String)
        case action(LinkQuickAction)
        case separator
        case open
        case hide
    }

    /// Состав меню значка: строка статуса, быстрые действия, переход к центру, «Скрыть значок».
    /// Строку статуса модуль отдаёт сам и она не меняется на каждое событие; читается она при открытии меню, а не по таймеру.
    static func entries(status: String, actions: [LinkQuickAction], expanded: Bool = false) -> [Entry] {
        var result: [Entry] = []
        let line = status.trimmingCharacters(in: .whitespacesAndNewlines)
        if !line.isEmpty { result.append(.status(line)) }
        let shown = Array(actions.prefix(expanded ? 16 : 4))
        if !shown.isEmpty {
            if !result.isEmpty { result.append(.separator) }
            result += shown.map { .action($0) }
        }
        if !result.isEmpty { result.append(.separator) }
        result += [.open, .hide]
        return result
    }

    /// Просьба центру открыть страницу модуля: ключ в общем домене и вывод центра вперёд. Центр разбирает ключ
    /// только как id известного модуля. `hub` — бандл центра (у утилиты проверенный), nil — центра не найти.
    @MainActor static func requestOpen(_ module: Module, hub: URL?, defaults: UserDefaults = Kit.defaults) {
        defaults.set(module.rawValue, forKey: openKey)
        defaults.synchronize()
        #if !KIT_TEST_DEFAULTS
        guard let hub else { return }
        NSWorkspace.shared.openApplication(at: hub, configuration: NSWorkspace.OpenConfiguration())
        #endif
    }

    /// Прочитать и снять просьбу. Неизвестный id игнорируется.
    static func takeOpenRequest(defaults: UserDefaults = Kit.defaults) -> Module? {
        defaults.synchronize()
        guard let raw = defaults.string(forKey: openKey) else { return nil }
        defaults.removeObject(forKey: openKey)
        return Module(rawValue: raw)
    }
}

/// В старых ответах XPC имя бота и команда уже склеены с подписью.
/// Переводим только известный префикс, оставляя имя, argv и само действие как есть.
enum QuickActionText {
    static func title(_ source: String, module: Module) -> String {
        localizedUI(source)
    }

    static func botTitle(_ source: String) -> String {
        for verb in ["Включить", "Выключить"] where source.hasPrefix(verb + " ") {
            return localizedUI(verb) + String(source.dropFirst(verb.count))
        }
        return localizedUI(source)
    }

    static func message(_ source: String) -> String {
        let prefix = "Выполнит "
        guard source.hasPrefix(prefix) else { return localizedUI(source) }
        return localizedFormat("Выполнит %@", String(source.dropFirst(prefix.count)))
    }
}

/// Значок одного модуля в строке меню. Изображение статичное: что делает модуль, по значку не видно. Меню собирается
/// при открытии (`menuNeedsUpdate`), своих таймеров и подписок нет.
@MainActor
final class MenuBarIconItem: NSObject, NSMenuDelegate {
    struct Content {
        var status: String
        var actions: [LinkQuickAction]
        var controls: [NSView] = []
    }

    private let item: NSStatusItem
    private let module: Module
    private let content: () -> Content
    private let perform: (LinkQuickAction) -> Void
    private let hubItem: () -> NSMenuItem
    private let hide: () -> Void
    private let click: () -> Void
    private let menu = NSMenu()

    /// - Parameters:
    ///   - click: клик, когда меню не нужно (утилита без центра открывает своё окно).
    init(module: Module, content: @escaping () -> Content, perform: @escaping (LinkQuickAction) -> Void,
         hubItem: @escaping () -> NSMenuItem, hide: @escaping () -> Void, click: @escaping () -> Void = {}) {
        self.module = module
        self.content = content
        self.perform = perform
        self.hubItem = hubItem
        self.hide = hide
        self.click = click
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        item.isVisible = false
        // Берём файл из подписанного пакета, без поиска других копий через Launch Services.
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            icon.size = NSSize(width: 16, height: 16)
            item.button?.image = icon
        } else {
            item.button?.image = NSImage(systemSymbolName: module.icon, accessibilityDescription: module.title)
        }
        item.button?.setAccessibilityLabel("Utilitumus " + module.title)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
    }

    var isVisible: Bool {
        get { item.isVisible }
        set { item.isVisible = newValue }
    }

    func setReading(_ reading: String) {
        guard item.button?.title != reading else { return }
        item.length = reading.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
        item.button?.imagePosition = reading.isEmpty ? .imageOnly : .imageLeading
        item.button?.title = reading
    }

    func setUsesMenu(_ on: Bool) {
        item.menu = on ? menu : nil
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }

    @objc private func clicked() {
        if let event = NSApp.currentEvent, let button = item.button,
           event.type == .rightMouseUp || (event.type == .leftMouseUp && event.modifierFlags.contains(.control)) {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
        } else {
            click()
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        // У фоновой утилиты может не быть окна с DSThemed.
        let language = InterfaceLanguage(rawValue: Kit.defaults.string(forKey: InterfaceLanguage.key) ?? "") ?? .russian
        if InterfaceStrings.shared.language != language { InterfaceStrings.shared.language = language }
        menu.removeAllItems()
        let current = content()
        for control in current.controls {
            let row = NSMenuItem()
            row.view = control
            menu.addItem(row)
        }
        if !current.controls.isEmpty { menu.addItem(.separator()) }
        for entry in MenuBarIcon.entries(status: current.status, actions: current.actions, expanded: module == .windows) {
            switch entry {
            case .status(let line):
                let row = NSMenuItem(title: MenuBarIcon.statusTitle(line, module: module), action: nil, keyEquivalent: "")
                row.isEnabled = false
                menu.addItem(row)
            case .action(let quick):
                let row = NSMenuItem(title: QuickActionText.title(quick.title, module: module), action: #selector(picked(_:)), keyEquivalent: "")
                row.target = self
                row.representedObject = ActionBox(quick)
                if let icon = quick.icon { row.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil) }
                menu.addItem(row)
            case .separator:
                menu.addItem(.separator())
            case .open:
                menu.addItem(hubItem())
            case .hide:
                let row = NSMenuItem(title: localizedUI("Скрыть значок"), action: #selector(hidePicked), keyEquivalent: "")
                row.target = self
                menu.addItem(row)
            }
        }
    }

    private final class ActionBox: NSObject {
        let quick: LinkQuickAction
        init(_ quick: LinkQuickAction) { self.quick = quick }
    }

    @objc private func picked(_ sender: NSMenuItem) {
        guard let quick = (sender.representedObject as? ActionBox)?.quick else { return }
        if let confirm = quick.confirm, !Self.confirmed(confirm) { return }
        perform(quick)
    }

    @objc private func hidePicked() { hide() }

    /// Вопрос перед действием: в меню-баре своего диалога нет.
    static func confirmed(_ confirm: LinkConfirm) -> Bool {
        if Kit.standRefuses("вопрос из меню значка") { return false }
        let alert = NSAlert()
        alert.messageText = QuickActionText.botTitle(confirm.title)
        alert.informativeText = QuickActionText.message(confirm.message)
        alert.addButton(withTitle: localizedUI(confirm.button))
        alert.addButton(withTitle: localizedUI("Отмена"))
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}

/// Переключатель «Значок в строке меню» в шапке страницы модуля: узкая кнопка со значком, чтобы шапка не стала шире
/// заметно. Размер один при любом состоянии: страница не сдвигается.
struct DSMenuIconSwitch: View {
    @Binding var isOn: Bool

    var body: some View {
        DSButton("", icon: "menubar.rectangle", style: isOn ? .secondary : .plain, small: true) { isOn.toggle() }
            .help(isOn ? "Свой значок модуля в строке меню: включён. Нажми, чтобы скрыть" : "Показать свой значок модуля в строке меню")
            .accessibilityLabel(localizedUI("Значок в строке меню"))
            .accessibilityValue(isOn ? "включён" : "выключен")
    }
}
