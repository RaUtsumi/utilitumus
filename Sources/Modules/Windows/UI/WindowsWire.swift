import Carbon.HIToolbox
import Foundation

struct WindowShortcut: Codable, Hashable, Sendable {
    var key: UInt32
    var flags: UInt32
    static let mouseBase: UInt32 = 1000
    var isMouse: Bool { (Self.mouseBase + 2...Self.mouseBase + 31).contains(key) }
    var label: String {
        if isMouse {
            return String(VoiceHotKey.label(keyCode: 0, modifiers: flags).dropLast()) + "Мышь " + String(key - Self.mouseBase + 1)
        }
        return VoiceHotKey.label(keyCode: key, modifiers: flags)
    }

    static let spectacle: [String: WindowShortcut] = {
        var keys: [String: WindowShortcut] = [:]
        func assign(_ flags: Int, _ items: [(String, Int)]) {
            for (id, code) in items { keys[id] = Self(key: UInt32(code), flags: UInt32(flags)) }
        }
        assign(cmdKey | optionKey, [("left", 123), ("right", 124), ("up", 126), ("down", 125), ("full", 3), ("center", 8)])
        assign(controlKey | optionKey | shiftKey, [("height", 126), ("bigger", 124), ("smaller", 123)])
        assign(controlKey | optionKey | cmdKey, [("previous", 123), ("next", 124)])
        assign(controlKey | cmdKey, [("nw", 123), ("ne", 124)])
        assign(controlKey | cmdKey | shiftKey, [("sw", 123), ("se", 124)])
        assign(controlKey | optionKey, [("restore", 51)])
        return keys
    }()

    static let defaults: [String: WindowShortcut] = {
        var keys: [String: WindowShortcut] = [:]
        func bind(_ name: String, _ code: Int, _ extra: Int = 0) {
            keys[name] = Self(key: UInt32(code), flags: UInt32(controlKey | optionKey | extra))
        }
        bind("left", 123); bind("right", 124); bind("up", 126); bind("down", 125)
        bind("nw", 32); bind("ne", 34); bind("sw", 38); bind("se", 40)
        bind("first", 2); bind("middle", 3); bind("last", 5)
        bind("twoLeft", 14); bind("twoRight", 17)
        bind("full", 36); bind("almost", 36, cmdKey); bind("height", 126, shiftKey)
        bind("center", 8); bind("restore", 51); bind("bigger", 24); bind("smaller", 27)
        keys["next"] = Self(key: 124, flags: UInt32(optionKey | cmdKey))
        keys["previous"] = Self(key: 123, flags: UInt32(optionKey | cmdKey))
        return keys
    }()
}

struct WindowCommand: Identifiable, Sendable {
    let id: String
    let title: String
    let group: String
    let unit: CGRect?

    static let all: [Self] = {
        var commands: [Self] = []
        var group = "Основные"
        func add(_ id: String, _ title: String, _ unit: CGRect? = nil) {
            commands.append(Self(id: id, title: title, group: group, unit: unit))
        }
        func grid(_ columns: Int, _ rows: Int, _ names: [(String, String)] = []) {
            for index in 0..<(columns * rows) {
                let x = index % columns, y = index / columns
                let name = names.isEmpty ? ("grid-\(columns)-\(rows)-\(index)", "Ряд \(y + 1) · столбец \(x + 1)") : names[index]
                add(name.0, name.1, CGRect(x: Double(x) / Double(columns), y: Double(y) / Double(rows),
                                          width: 1 / Double(columns), height: 1 / Double(rows)))
            }
        }
        grid(2, 1, [("left", "Левая половина"), ("right", "Правая половина")])
        grid(1, 2, [("up", "Верхняя половина"), ("down", "Нижняя половина")])
        grid(2, 2, [("nw", "Слева сверху"), ("ne", "Справа сверху"), ("sw", "Слева снизу"), ("se", "Справа снизу")])
        add("full", "Развернуть", CGRect(x: 0, y: 0, width: 1, height: 1))
        add("almost", "Почти на весь экран"); add("height", "Во всю высоту"); add("width", "Во всю ширину")
        add("center", "По центру"); add("prominent", "Чуть выше центра"); add("restore", "Восстановить")
        add("custom", "Свой размер по центру")
        group = "Доли"
        grid(3, 1, [("first", "Левая треть"), ("middle", "Средняя треть"), ("last", "Правая треть")])
        grid(1, 3, [("top", "Верхняя треть"), ("mid", "Средняя треть по высоте"), ("bottom", "Нижняя треть")])
        for (id, title, fraction) in [("two", "Две трети", 2.0 / 3), ("three", "Три четверти", 0.75), ("half", "Половина", 0.5)] {
            for (side, suffix, position) in [("Left", "слева", 0.0), ("Center", "в центре", 0.5), ("Right", "справа", 1.0)] where id != "half" || side == "Center" {
                add(id + side, title + " " + suffix, CGRect(x: (1 - fraction) * position, y: 0, width: fraction, height: 1))
            }
        }
        add("twoTop", "Верхние две трети", CGRect(x: 0, y: 0, width: 1, height: 2.0 / 3))
        add("twoBottom", "Нижние две трети", CGRect(x: 0, y: 1.0 / 3, width: 1, height: 2.0 / 3))
        for (c, r) in [(4, 1), (3, 2), (2, 3), (4, 2), (2, 4), (3, 3), (4, 3), (4, 4), (6, 1), (8, 1), (1, 6), (1, 8)] {
            group = "Сетка \(c) × \(r)"
            grid(c, r)
        }
        group = "Размер и положение"
        for (id, title) in [("bigger", "Увеличить"), ("smaller", "Уменьшить")] {
            add(id, title); add(id + "W", title + " ширину"); add(id + "H", title + " высоту")
        }
        for (side, title) in [("Left", "влево"), ("Right", "вправо"), ("Up", "вверх"), ("Down", "вниз")] {
            add("move" + side, "Сдвинуть " + title)
            add("double" + side, "Удвоить " + title)
            add("halve" + side, "Уменьшить вдвое " + title)
        }
        group = "Мониторы"
        add("next", "Следующий монитор"); add("previous", "Предыдущий монитор")
        for i in 1...9 { add("display\(i)", "Монитор \(i)") }
        group = "Группы окон"
        add("tile", "Плиткой"); add("rows", "Рядами"); add("columns", "Столбцами")
        add("cascade", "Каскадом"); add("stack", "Стопкой"); add("cycle", "Следующее в стопке")
        add("back", "Предыдущее в стопке"); add("tileApp", "Плиткой в программе")
        add("cascadeApp", "Каскадом в программе"); add("undoAll", "Восстановить все окна")
        add("todoLeft", "Закрепить программу слева"); add("todoRight", "Закрепить программу справа")
        return commands
    }()
    static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

enum WindowRepeat: String, Codable, CaseIterable, Sendable {
    case none, sizes, adjacent, adjacentOrSizes, cycle

    var title: String {
        switch self {
        case .none: return "Ничего"
        case .sizes: return "Менять долю окна"
        case .adjacent: return "На соседний монитор"
        case .adjacentOrSizes: return "На соседний или менять долю"
        case .cycle: return "По кругу между мониторами"
        }
    }
}

struct WindowsSettings: Codable, Equatable, Sendable {
    var keys = WindowShortcut.defaults
    var snap = true
    var repeatSizes = true
    // В старых файлах и ответах XPC есть только repeatSizes.
    var repeatMode: WindowRepeat?
    var repetition: WindowRepeat {
        get { repeatMode ?? (repeatSizes ? .sizes : .none) }
        set {
            repeatSizes = newValue == .sizes || newValue == .adjacentOrSizes
            repeatMode = newValue
        }
    }
    var stageStrip: Int?
    var stageRight: Bool?
    var snapSixths: Bool?
    var preserveSize: Bool?
    var haptics: Bool?
    var animatePreview: Bool?
    var todoPaused: Bool?
    var doubleClickTitle: Bool?
    var holdOption = false
    var restoreDrag = true
    var pointer = false
    var follow = false
    var animate = false
    var todoApp: String?
    var todoRight = false
    var todoWidth = 300
    var gap = 0
    var margin = 0
    var edge = 14
    var step = 40
    var width = 80
    var height = 80
    var ignored: [String] = []
    static let zones = ["nw", "up", "ne", "left", "right", "sw", "downLeft", "down", "downRight", "se", "nearTop", "nearBottom", "fromLeft", "fromRight"]
    var zones = ["nw": "nw", "up": "full", "ne": "ne", "left": "left", "right": "right", "sw": "sw",
                 "downLeft": "first", "down": "middle", "downRight": "last", "se": "se", "nearTop": "up", "nearBottom": "down",
                 "fromLeft": "twoLeft", "fromRight": "twoRight"]

    // Отсутствующие поля файла означают стандартные настройки, а не обновление старым центром.
    mutating func prepareImport(current: Self) {
        repeatMode = repetition
        stageStrip = stageStrip ?? 0
        stageRight = stageRight ?? false
        snapSixths = snapSixths ?? false
        preserveSize = preserveSize ?? false
        haptics = haptics ?? false
        animatePreview = animatePreview ?? false
        todoPaused = todoPaused ?? false
        // Разрешение на двойной щелчок меняется только вручную.
        doubleClickTitle = current.doubleClickTitle
    }

    // Старый центр пересылает весь объект без новых полей при любом изменении.
    mutating func keepLayoutOptions(from old: Self) {
        if repeatSizes == old.repeatSizes { repeatMode = repeatMode ?? old.repeatMode }
        stageStrip = stageStrip ?? old.stageStrip
        stageRight = stageRight ?? old.stageRight
        snapSixths = snapSixths ?? old.snapSixths
        preserveSize = preserveSize ?? old.preserveSize
        doubleClickTitle = doubleClickTitle ?? old.doubleClickTitle
        haptics = haptics ?? old.haptics
        animatePreview = animatePreview ?? old.animatePreview
        if todoApp == old.todoApp { todoPaused = todoPaused ?? old.todoPaused }
    }

    // Только при чтении старого домена. Удалённые и переназначенные клавиши не возвращаем.
    mutating func migrateMonitorKeys() {
        for id in ["previous", "next"] {
            guard let hot = WindowShortcut.defaults[id],
                  keys[id] == WindowShortcut(key: hot.key, flags: hot.flags | UInt32(controlKey)),
                  !keys.values.contains(hot) else { continue }
            keys[id] = hot
        }
    }

    var valid: Bool {
        (0...400).contains(stageStrip ?? 0) && (0...64).contains(gap) && (0...100).contains(margin) && (2...80).contains(edge)
        && (5...200).contains(step) && (10...100).contains(width) && (10...100).contains(height)
        && (120...800).contains(todoWidth) && (todoApp.map { !$0.isEmpty && $0.utf8.count <= 255 } ?? true)
        && ignored.count <= 128 && ignored.allSatisfy { !$0.isEmpty && $0.utf8.count <= 255 }
        && Set(keys.values).count == keys.count && keys.allSatisfy { id, key in
            WindowCommand.byID[id] != nil && (key.isMouse || VoiceHotKey.isAcceptable(keyCode: key.key, modifiers: key.flags))
            && key.flags & ~UInt32(cmdKey | optionKey | controlKey | shiftKey) == 0
        } && zones.allSatisfy { Self.zones.contains($0.key) && WindowCommand.byID[$0.value]?.unit != nil }
    }
}

struct WindowsState: Codable, Equatable, Sendable {
    var settings = WindowsSettings()
    var extendedLayout: Bool?
    var trusted = false
    var conflicts: [String] = []
    var message: String?
}

enum WindowsAction: Codable, Sendable {
    case configure(WindowsSettings)
    case execute(String)
    case access
    case suspend(Bool)
}
