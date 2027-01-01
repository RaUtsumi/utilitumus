import Foundation

/// Группы модулей в Сторе, на дашборде и в «О проекте». Боковая панель их не показывает.
///
/// Вся схема — таблица `ModuleCategory.all`: порядок групп, названия, подписи, цвет и состав.
/// Поменять разбиение = поправить эту таблицу, больше нигде ничего не менять.
/// Оттенок модуля считается сам: соседи в гамме категории с шагом `spread`, по порядку в `modules`.
/// Модуль, которого нет в таблице, попадает в последнюю группу.
struct ModuleCategory: Identifiable, Hashable {
    let id: String
    var title: String { localizedUI(titleKey) }
    var subtitle: String { localizedUI(subtitleKey) }
    private let titleKey: String
    private let subtitleKey: String
    /// Значок секции дашборда.
    let icon: String
    /// Средний оттенок гаммы (0…1).
    let hue: Double
    /// Разброс оттенков между соседними модулями категории.
    let spread: Double
    let modules: [Module]

    static let all: [ModuleCategory] = [
        ModuleCategory(id: "workspace", titleKey: "Рабочее пространство",
                       subtitleKey: "Окна, значки и ссылки", icon: "rectangle.split.2x1",
                       hue: 0.57, spread: 0.045, modules: [.windows, .menubar, .browser]),
        ModuleCategory(id: "media", titleKey: "Звук и изображение",
                       subtitleKey: "Громкость, микрофон и экраны", icon: "slider.horizontal.3",
                       hue: 0.78, spread: 0.05, modules: [.mixer, .sound, .brightness]),
        ModuleCategory(id: "input", titleKey: "Ввод и текст",
                       subtitleKey: "Диктовка, чтение и копирование", icon: "text.cursor",
                       hue: 0.39, spread: 0.04, modules: [.clipboard, .voice, .speak, .keyboard]),
        ModuleCategory(id: "system", titleKey: "Система и питание",
                       subtitleKey: "Ресурсы, температура и заряд", icon: "gauge.with.dots.needle.67percent",
                       hue: 0.095, spread: 0.04, modules: [.load, .power, .fans, .awake]),
    ]

    /// Оттенок модуля внутри гаммы категории.
    /// `base` — средний оттенок вместо штатного (у «Своей» темы).
    ///
    /// Личный модуль (`Module.isPersonal`) в счёт не идёт: у остальных людей его нет, и оттенки их модулей не должны
    /// сдвигаться оттого, что он есть в таблице. Он занимает место сразу за общими.
    func hue(of module: Module, base: Double? = nil) -> Double {
        let center = base ?? hue
        guard let index = modules.firstIndex(of: module) else { return center }
        let shared = modules.filter { !$0.isPersonal }.count
        let place = module.isPersonal ? shared : index
        let value = center + (Double(place) - Double(shared - 1) / 2) * spread
        return value - value.rounded(.down)
    }

    /// Категория и оттенок каждого модуля считаются один раз: их спрашивают из каждого `body`.
    fileprivate static let byModule: [Module: ModuleCategory] = {
        var result: [Module: ModuleCategory] = [:]
        for module in Module.allCases {
            result[module] = all.first { $0.modules.contains(module) } ?? all[all.count - 1]
        }
        return result
    }()

    fileprivate static let hueByModule: [Module: Double] = {
        var result: [Module: Double] = [:]
        for module in Module.allCases { result[module] = (byModule[module] ?? all[all.count - 1]).hue(of: module) }
        return result
    }()
}

extension Module {
    var category: ModuleCategory { ModuleCategory.byModule[self] ?? ModuleCategory.all[ModuleCategory.all.count - 1] }

    /// Оттенок модуля (0…1) из кеша.
    var categoryHue: Double { ModuleCategory.hueByModule[self] ?? category.hue }
}
