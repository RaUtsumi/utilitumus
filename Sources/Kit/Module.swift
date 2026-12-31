import SwiftUI

/// Модули в боковой панели. Новый модуль = новый case + экран в `ModuleDetail`.
enum Module: String, CaseIterable, Identifiable {
    case sound, load, stash, fans, mixer, mouse, browser, voice, clipboard
    case keyboard
    case awake
    case bots
    case speak
    case studio
    case windows, menubar, power, brightness

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sound: return "Звук"
        case .load: return "Нагрузка"
        case .power: return "Батарея"
        case .stash: return "Стеш программ"
        case .fans: return "Вентиляторы"
        case .mixer: return "Микшер"
        case .mouse: return "Мышь"
        case .browser: return "Браузер"
        case .voice: return "Голос"
        case .clipboard: return "Буфер"
        case .keyboard: return "Клавиатура"
        case .brightness: return "Яркость"
        case .menubar: return "Строка меню"
        case .awake: return "Не спать"
        case .bots: return "Боты"
        case .speak: return "Озвучка"
        case .windows: return "Окна"
        case .studio: return "Студия"
        }
    }

    var icon: String {
        switch self {
        case .sound: return "mic.fill"
        case .load: return "gauge.with.dots.needle.67percent"
        case .power: return "battery.75percent"
        case .stash: return "square.stack.3d.down.right.fill"
        case .fans: return "fan.fill"
        case .mixer: return "slider.vertical.3"
        case .mouse: return "computermouse"
        case .browser: return "globe"
        case .voice: return "waveform"
        case .clipboard: return "doc.on.clipboard.fill"
        case .keyboard: return "keyboard"
        case .brightness: return "sun.max.fill"
        case .menubar: return "menubar.rectangle"
        case .awake: return "cup.and.saucer.fill"
        case .bots: return "paperplane.fill"
        case .speak: return "speaker.wave.2.fill"
        case .windows: return "rectangle.split.2x1.fill"
        case .studio: return "rectangle.on.rectangle.angled"
        }
    }

    /// Цвет плашки значка: у каждого модуля свой, как в Системных настройках.
    /// Системные цвета адаптируются к светлой и тёмной теме.
    var tint: Color {
        switch self {
        case .sound: return .blue
        case .load: return .orange
        case .power: return .green
        case .stash: return .purple
        case .fans: return .teal
        case .mixer: return .pink
        case .mouse: return Color(nsColor: .systemGray)
        case .browser: return .indigo
        case .voice: return .green
        case .clipboard: return .mint
        case .keyboard: return .cyan
        case .brightness: return .yellow
        case .menubar: return .teal
        case .awake: return .brown
        case .bots: return .yellow
        case .speak: return .red
        case .windows: return .indigo
        case .studio: return .orange
        }
    }

    /// Одна строка о модуле — для витрины Стора.
    var summary: String {
        switch self {
        case .sound: return "Держит основной микрофон по приоритету, не даёт Bluetooth-наушникам стать входом"
        case .load: return "Куда уходит память, сессии Claude Code, фоновые агенты"
        case .power: return "Заряд, износ и история батарей Mac, iPhone и iPad"
        case .stash: return "Закрывает отмеченные программы перед игрой и возвращает их с окнами на места"
        case .fans: return "Режимы Авто, Константа и По датчику, температура процессора и видеокарты"
        case .mixer: return "Громкость каждого приложения отдельно"
        case .mouse: return "Своё направление прокрутки для мыши и плавная прокрутка колеса"
        case .browser: return "Панель выбора браузера у курсора для каждой ссылки и правила «сайт или приложение — браузер»"
        case .voice: return "Голосовой ввод по горячей клавише: надиктовал — текст вставился туда, где курсор. Всё распознаётся на этом Mac"
        case .clipboard: return "История буфера обмена и цветные пространства для ссылок и текстов. Панель по горячей клавише, всё зашифровано на этом Mac"
        case .keyboard: return "Фишки для клавиатуры: мгновенная смена языка по Fn, раскладка для каждого приложения"
        case .brightness: return "Затемняет экраны вместе или по отдельности и запоминает яркость каждого монитора"
        case .menubar: return "Меняет порядок значков справа в строке меню и скрывает выбранные за стрелкой"
        case .awake: return "Mac не засыпает, пока ты работаешь: на час, на несколько или пока не выключишь"
        case .bots: return "Боты на этом Mac одним списком: кто работает, сколько памяти, включить, выключить, перезапустить"
        case .speak: return "Читает вслух выделенный текст по сочетанию клавиш, скорость и голос настраиваются. Всё на этом Mac"
        case .windows: return "Размещает окна по краям и углам экрана, по сетке и на других мониторах"
        case .studio: return "Локальная панель по заданной папке: включил — сервер запущен, выключил — остановлен, страница прямо в окне"
        }
    }

    /// Личный модуль: нет в каталоге, и центр показывает его, только пока на диске стоит его бандл (`ModuleScope`).
    /// Устанавливается локально скриптом `scripts/install-personal.sh`, сам центр его не ставит и не обновляет.
    var isPersonal: Bool { self == .studio }
}

/// Белый значок на цветной скруглённой плашке — один вид везде, где показан модуль.
struct ModuleIconBadge: View {
    let module: Module
    var size: CGFloat = 22
    @Environment(\.dsTheme) private var theme

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
            .fill(theme.badge(module).gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: module.icon)
                    .font(.system(size: size * 0.55, weight: .medium))
                    .foregroundStyle(.white)
            }
    }
}
