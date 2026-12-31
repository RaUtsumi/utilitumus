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
        case .sound: return localizedUI("Звук")
        case .load: return localizedUI("Нагрузка")
        case .power: return localizedUI("Батарея")
        case .stash: return localizedUI("Стеш программ")
        case .fans: return localizedUI("Вентиляторы")
        case .mixer: return localizedUI("Микшер")
        case .mouse: return localizedUI("Мышь")
        case .browser: return localizedUI("Браузер")
        case .voice: return localizedUI("Голос")
        case .clipboard: return localizedUI("Буфер")
        case .keyboard: return localizedUI("Клавиатура")
        case .brightness: return localizedUI("Яркость")
        case .menubar: return localizedUI("Строка меню")
        case .awake: return localizedUI("Не спать")
        case .bots: return localizedUI("Боты")
        case .speak: return localizedUI("Озвучка")
        case .windows: return localizedUI("Окна")
        case .studio: return localizedUI("Студия")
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
        case .sound: return localizedUI("Держит основной микрофон по приоритету, не даёт Bluetooth-наушникам стать входом")
        case .load: return localizedUI("Куда уходит память, сессии Claude Code, фоновые агенты")
        case .power: return localizedUI("Заряд, износ и история батарей Mac, iPhone и iPad")
        case .stash: return localizedUI("Закрывает отмеченные программы перед игрой и возвращает их с окнами на места")
        case .fans: return localizedUI("Режимы Авто, Константа и По датчику, температура процессора и видеокарты")
        case .mixer: return localizedUI("Громкость каждого приложения отдельно")
        case .mouse: return localizedUI("Своё направление прокрутки для мыши и плавная прокрутка колеса")
        case .browser: return localizedUI("Панель выбора браузера у курсора для каждой ссылки и правила «сайт или приложение — браузер»")
        case .voice: return localizedUI("Голосовой ввод по горячей клавише: надиктовал — текст вставился туда, где курсор. Всё распознаётся на этом Mac")
        case .clipboard: return localizedUI("История буфера обмена и цветные пространства для ссылок и текстов. Панель по горячей клавише, всё зашифровано на этом Mac")
        case .keyboard: return localizedUI("Фишки для клавиатуры: мгновенная смена языка по Fn, раскладка для каждого приложения")
        case .brightness: return localizedUI("Затемняет экраны вместе или по отдельности и запоминает яркость каждого монитора")
        case .menubar: return localizedUI("Меняет порядок значков справа в строке меню и скрывает выбранные за стрелкой")
        case .awake: return localizedUI("Mac не засыпает, пока ты работаешь: на час, на несколько или пока не выключишь")
        case .bots: return localizedUI("Боты на этом Mac одним списком: кто работает, сколько памяти, включить, выключить, перезапустить")
        case .speak: return localizedUI("Читает вслух выделенный текст по сочетанию клавиш, скорость и голос настраиваются. Всё на этом Mac")
        case .windows: return localizedUI("Размещает окна по краям и углам экрана, по сетке и на других мониторах")
        case .studio: return localizedUI("Локальная панель по заданной папке: включил — сервер запущен, выключил — остановлен, страница прямо в окне")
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
