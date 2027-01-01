import SwiftUI
import UniformTypeIdentifiers

@MainActor protocol WindowsModel: ObservableObject {
    var snapshot: WindowsState { get }
    func send(_ action: WindowsAction)
}

@MainActor private final class WindowsRecorder: ObservableObject, HotKeyTarget {
    let recorder = HotKeyRecorder()
    var send: ((WindowsAction) -> Void)?
    var assign: ((WindowShortcut?) -> Void)?
    func setHotKey(keyCode: UInt32, modifiers: UInt32) { assign?(WindowShortcut(key: keyCode, flags: modifiers)) }
    func resetHotKey() { assign?(nil) }
    private var mouse: Any?
    func suspendHotKey() {
        send?(.suspend(true))
        mouse = NSEvent.addLocalMonitorForEvents(matching: .otherMouseDown) { [weak self] event in
            guard (2...31).contains(event.buttonNumber) else { return event }
            MainActor.assumeIsolated {
                self?.assign?(WindowShortcut(key: WindowShortcut.mouseBase + UInt32(event.buttonNumber),
                                             flags: VoiceHotKey.carbonModifiers(event.modifierFlags)))
                self?.recorder.stop()
            }
            return nil
        }
    }
    func resumeHotKey() {
        if let mouse { NSEvent.removeMonitor(mouse); self.mouse = nil }
        send?(.suspend(false))
    }
}

struct WindowsView<Model: WindowsModel>: View {
    @ObservedObject var model: Model
    @Environment(\.visibleSetupStepID) private var visibleSetupStepID
    @StateObject private var target = WindowsRecorder()
    @State private var section = "Команды"
    @State private var group = "Основные"
    @State private var recording: String?
    @State private var query = ""
    @State private var fileStatus: String?
    @State private var confirmSpectacle = false
    @State private var profile = ""
    @State private var bindingIssue: String?
    @State private var resetBindings = false
    @State private var rectangle: RectangleShortcuts?
    private var settings: WindowsSettings { model.snapshot.settings }

    private var selectedKeys: [String: WindowShortcut] {
        settings.profiles?[profile] ?? settings.keys
    }

    private func hasConflict(_ id: String) -> Bool {
        if let saved = model.snapshot.profileConflicts {
            return saved[settings.profiles?[profile] == nil ? "" : profile]?.contains(id) == true
        }
        return model.snapshot.conflicts.contains(id)
    }

    private var profileIDs: [String] {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier)
        return Set(running + Array((settings.profiles ?? [:]).keys) + [profile]).subtracting([""]).sorted()
    }

    private func appName(_ id: String) -> String {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id
    }

    private var profilePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker(localizedUI("Программа"), selection: $profile) {
                    Text(localizedUI("Все приложения")).tag("")
                    ForEach(profileIDs, id: \.self) { id in
                        Text((settings.profiles?[id] == nil ? "" : "• ") + appName(id)).tag(id)
                    }
                }.frame(maxWidth: 320).disabled(recording != nil)
                if settings.profiles?[profile] != nil {
                    DSButton("Сбросить профиль", small: true) { resetBindings = true }
                }
            }
            if !profile.isEmpty {
                Text(localizedUI(settings.ignored.contains(profile) ? "Программа в исключениях" :
                    "После первой правки у программы будет своя копия сочетаний."))
                    .font(DS.rowSubtitle).foregroundStyle(.secondary)
            }
        }.onChange(of: profile) { _, _ in bindingIssue = nil }
    }

    private func bind<T>(_ path: WritableKeyPath<WindowsSettings, T>) -> Binding<T> {
        Binding(get: { settings[keyPath: path] }, set: { value in
            var copy = settings
            copy[keyPath: path] = value
            model.send(.configure(copy))
        })
    }

    var body: some View {
        DSPage(module: .windows, subtitle: Module.windows.info.tagline) {
            if !model.snapshot.trusted && visibleSetupStepID != "windows.ax" {
                DSSection("Разрешение") {
                    DSRow(icon: "lock.shield", title: "Универсальный доступ", subtitle: "Нужен для перемещения окон") {
                        DSButton("Разрешить", style: .primary) { model.send(.access) }
                    }
                }
            }
            if let message = model.snapshot.message { Text(localizedUI(message)).foregroundStyle(.orange) }
            DSSegmented(["Команды", "Привязка", "Настройки"], selection: $section) { $0 }
            if section == "Команды" { commands }
            if section == "Привязка" { snapping }
            if section == "Настройки" { preferences }
        }
        .alert(localizedUI("Сбросить сочетания?"), isPresented: $resetBindings) {
            Button(localizedUI("Сбросить"), role: .destructive) {
                var copy = settings
                if profile.isEmpty { copy.keys = WindowShortcut.defaults }
                else { copy.profiles?[profile] = nil }
                bindingIssue = nil
                model.send(.configure(copy))
            }
            Button(localizedUI("Отмена"), role: .cancel) {}
        }
        .alert(localizedUI("Заменить все сочетания на Spectacle?"), isPresented: $confirmSpectacle) {
            Button(localizedUI("Заменить")) {
                var copy = settings
                copy.keys = WindowShortcut.spectacle
                copy.repetition = .sizes
                model.send(.configure(copy))
            }
            Button(localizedUI("Отмена"), role: .cancel) {}
        } message: {
            Text(localizedUI("⌥⌘← и ⌥⌘→ займут половины экрана. Для переноса между мониторами добавь Control. Повтор будет менять долю окна."))
        }
        .alert(localizedUI("Импортировать из Rectangle?"), isPresented: Binding(
            get: { rectangle != nil }, set: { if !$0 { rectangle = nil } }
        ), presenting: rectangle) { value in
            Button(localizedUI("Применить")) {
                guard let copy = value.merging(into: settings) else {
                    fileStatus = "Есть совпадения с текущими сочетаниями. Изменения отменены"
                    return
                }
                model.send(.configure(copy))
                fileStatus = localizedUI("Настройки загружены")
            }
            Button(localizedUI("Отмена"), role: .cancel) {}
        } message: { value in
            Text(localizedFormat("Сочетаний — %@, настроек — %@. Пропущено — %@. Профили программ сохранятся.", String(value.keys.count), String(value.options.count), String(value.skipped)))
        }
        .onReceive(target.recorder.$isRecording) { if !$0 { recording = nil } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in target.recorder.stop() }
        .onDisappear { target.recorder.stop(); target.assign = nil; target.send = nil }
    }

    private var commands: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker(localizedUI("Раздел"), selection: $group) {
                    ForEach(Set(WindowCommand.all.map(\.group)).sorted(), id: \.self) { Text(localizedUI($0)) }
                }.labelsHidden().frame(maxWidth: 200).disabled(!query.isEmpty)
                TextField(localizedUI("Поиск по всем командам"), text: $query)
            }
            Text(localizedUI("▶ применяет команду к последнему окну другой программы. Нажми сочетание и задай клавиши или дополнительную кнопку мыши. В меню «…» можно убрать или вернуть сочетание. Esc отменяет ввод."))
                .font(DS.rowSubtitle).foregroundStyle(.secondary)
            if model.snapshot.supportsProfiles == true { profilePicker }
            if let bindingIssue { Text(bindingIssue).font(DS.rowSubtitle).foregroundStyle(.orange) }
            DSSection("Сочетания") {
                ForEach(WindowCommand.all.filter { query.isEmpty ? $0.group == group : localizedUI($0.title).localizedCaseInsensitiveContains(query) }) { item in
                    DSRow(title: item.title, subtitle: hasConflict(item.id) ? "Сочетание занято" : nil) {
                        if let rect = item.unit {
                            ZStack(alignment: .topLeading) {
                                RoundedRectangle(cornerRadius: 3).stroke(.secondary)
                                Rectangle().fill(Color.accentColor).frame(width: rect.width * 30, height: rect.height * 19)
                                    .offset(x: rect.minX * 30, y: rect.minY * 19)
                            }.frame(width: 30, height: 19).clipShape(RoundedRectangle(cornerRadius: 3))
                        }
                        DSButton(recording == item.id ? "Нажми клавиши…" : selectedKeys[item.id]?.label ?? "Назначить", small: true) {
                            record(item.id)
                        }
                        shortcutMenu(item.id)
                        Button { model.send(.execute(item.id)) } label: { Image(systemName: "play.fill") }
                            .buttonStyle(.plain).help(localizedUI("Применить")).disabled(!model.snapshot.trusted)
                    }
                }
            }
            if profile.isEmpty {
                HStack {
                    DSButton("Вернуть стандартные сочетания") { resetBindings = true }
                    DSButton("Сочетания Spectacle…") { confirmSpectacle = true }
                }
            }
        }
    }

    private func shortcutMenu(_ id: String) -> some View {
        let current = selectedKeys[id]
        let fallback = settings.resetShortcut(for: id, in: profile)
        let resetTitle = profile.isEmpty ? "Вернуть стандартное" : "Взять из общих настроек"
        return Menu {
            Button(localizedUI("Изменить сочетание")) { record(id) }
            Button(localizedUI("Убрать сочетание")) {
                Self.save(nil, id: id, app: profile, model: model, issue: $bindingIssue)
            }.disabled(current == nil)
            if let fallback {
                Button(localizedUI(resetTitle) + "  " + fallback.label) {
                    Self.save(fallback, id: id, app: profile, model: model, issue: $bindingIssue)
                }.disabled(current == fallback)
            }
        } label: {
            Image(systemName: "ellipsis.circle").frame(width: 20, height: 20)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help(localizedUI("Действия с сочетанием"))
        .accessibilityLabel(localizedUI("Действия с сочетанием") + ", " + localizedUI(WindowCommand.byID[id]?.title ?? id))
    }

    private func record(_ id: String) {
        target.recorder.stop()
        target.send = model.send
        bindingIssue = nil
        let app = profile
        let issue = $bindingIssue
        target.assign = { [weak model] shortcut in
            guard let model else { return }
            Self.save(shortcut, id: id, app: app, model: model, issue: issue)
        }
        recording = id
        target.recorder.start(target)
    }

    private static func save(_ shortcut: WindowShortcut?, id: String, app: String,
                             model: Model, issue: Binding<String?>) {
        issue.wrappedValue = nil
        var copy = model.snapshot.settings
        if let owner = copy.assign(shortcut, to: id, in: app) {
            issue.wrappedValue = localizedFormat("Сначала освободи сочетание у команды «%@».", localizedUI(WindowCommand.byID[owner]?.title ?? owner))
            return
        }
        guard copy.valid else {
            issue.wrappedValue = localizedUI("Не удалось сохранить профиль. Проверь сочетания и размер настроек.")
            return
        }
        model.send(.configure(copy))
    }

    private var snapping: some View {
        VStack(spacing: 14) {
            DSSection("Перетаскивание за заголовок") {
                toggle("Привязывать к краям экрана", \.snap)
                toggle("Только с зажатой ⌥", \.holdOption)
                toggle("Возвращать размер при отрыве", \.restoreDrag)
                if model.snapshot.extendedLayout == true {
                    toggle("Сверху и снизу — шестые доли вместо заданных зон", \.snapSixths)
                    toggle("Плавно перемещать рамку", \.animatePreview)
                    toggle("Разворачивать двойным щелчком по заголовку", \.doubleClickTitle)
                    if settings.doubleClickTitle == true {
                        Text(localizedUI("Чтобы избежать двойного действия, выбери «Ничего не делать» для двойного щелчка по заголовку в настройках macOS."))
                            .font(DS.rowSubtitle).foregroundStyle(.secondary)
                    }
                    toggle("Тактильный отклик при привязке", \.haptics)
                }
                step("Ширина зоны", \.edge, 2...80)
            }
            DSSection("Зоны привязки") {
                ForEach(WindowsSettings.zones.indices, id: \.self) { index in
                    let key = WindowsSettings.zones[index]
                    let names = ["Левый верхний угол", "Сверху", "Правый верхний угол", "Слева", "Справа",
                                 "Левый нижний угол", "Снизу слева", "Снизу по центру", "Снизу справа", "Правый нижний угол",
                                 "Сбоку под верхним углом", "Сбоку над нижним углом", "Снизу слева к центру", "Снизу справа к центру"]
                    DSRow(title: names[index]) {
                        Picker("", selection: Binding(get: { settings.zones[key] ?? "" }, set: { value in
                            var zones = settings.zones
                            zones[key] = value.isEmpty ? nil : value
                            bind(\.zones).wrappedValue = zones
                        })) {
                            Text(localizedUI("Выключено")).tag("")
                            ForEach(WindowCommand.all.filter { $0.unit != nil }) { item in
                                Text(localizedUI(item.group) + " · " + localizedUI(item.title)).tag(item.id)
                            }
                        }.labelsHidden().frame(maxWidth: 230)
                    }
                }
            }
        }
    }

    private var preferences: some View {
        VStack(spacing: 14) {
            DSSection("Раскладка") {
                step("Между окнами", \.gap, 0...64)
                step("От края экрана", \.margin, 0...100)
                step("Шаг изменения размера", \.step, 5...200)
                step("Своя ширина", \.width, 10...100, "%")
                step("Своя высота", \.height, 10...100, "%")
                toggle("Плавно менять размер и положение", \.animate)
                if model.snapshot.extendedLayout == true {
                    DSRow(title: "Повтор команды", subtitle: "Для половин экрана и сдвига к краю") {
                        Picker(localizedUI("При повторе"), selection: bind(\.repetition)) {
                            ForEach(WindowRepeat.allCases, id: \.self) { Text(localizedUI($0.title)) }
                        }.labelsHidden().frame(width: 220)
                    }
                    toggle("Сохранять размер на другом мониторе", \.preserveSize)
                    step("Место для Stage Manager", \.stripWidth, 0...400)
                    if settings.stripWidth > 0 { toggle("Оставить место справа", \.stageRight) }
                } else {
                    toggle("Повтор меняет долю окна", \.repeatSizes)
                }
                toggle("Сочетания для окна под курсором", \.pointer)
                toggle("Переносить курсор вместе с окном", \.follow)
            }
            DSSection("Боковая панель") {
                if model.snapshot.supportsTodoMenu == true {
                    toggle("Управлять боковой панелью из меню", \.todoMenu)
                }
                DSRow(title: "Программа", subtitle: "Оставляет место для её главного окна на этом мониторе") {
                    Menu(settings.todoApp.flatMap { id in NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id } ?? "Выключено") {
                        Button(localizedUI("Выключено")) { bind(\.todoApp).wrappedValue = nil }
                        ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                            if let id = app.bundleIdentifier, !settings.ignored.contains(id) {
                                Button(app.localizedName ?? id) { bind(\.todoApp).wrappedValue = id }
                            }
                        }
                    }.frame(width: 165)
                }
                if settings.todoApp != nil {
                    if model.snapshot.extendedLayout == true {
                        toggle("Приостановить закрепление", \.todoPaused)
                    }
                    toggle("Расположить справа", \.todoRight)
                    step("Ширина панели", \.todoWidth, 120...800)
                }
            }
            DSSection("Перенос настроек") {
                DSRow(title: "Файл JSON", subtitle: fileStatus ?? "Настройки «Окон» или сочетания Rectangle") {
                    DSButton("Импорт", small: true) { transfer(false) }
                    DSButton("Экспорт", small: true) { transfer(true) }
                }
            }
            DSSection("Исключения") {
                ForEach(settings.ignored, id: \.self) { id in
                    DSRow(title: id, verbatim: .title) {
                        DSButton("Убрать", small: true) { bind(\.ignored).wrappedValue = settings.ignored.filter { $0 != id } }
                    }
                }
                DSRow(title: "Не управлять окнами программы") {
                    Menu(localizedUI("Добавить")) {
                        ForEach(NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }, id: \.processIdentifier) { app in
                            if let id = app.bundleIdentifier, !settings.ignored.contains(id) {
                                Button(app.localizedName ?? id) { bind(\.ignored).wrappedValue = settings.ignored + [id] }
                            }
                        }
                    }.frame(width: 120)
                }
            }
        }
    }

    private func transfer(_ export: Bool) {
        do {
            if export {
                let panel = NSSavePanel()
                panel.nameFieldStringValue = "Windows.json"
                panel.allowedContentTypes = [.json]
                guard panel.runModal() == .OK, let url = panel.url else { return }
                try LinkWire.encoded(settings).write(to: url, options: .atomic)
                fileStatus = "Настройки сохранены"
            } else {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.json]
                guard panel.runModal() == .OK, let url = panel.url else { return }
                let file = try FileHandle(forReadingFrom: url)
                defer { try? file.close() }
                guard let data = try file.read(upToCount: 65537), data.count <= 65536 else {
                    fileStatus = "Нужен файл до 64 КБ"
                    return
                }
                if let imported = RectangleShortcuts(data) {
                    rectangle = imported
                    return
                }
                guard var value = try? JSONDecoder().decode(WindowsSettings.self, from: data), value.valid else {
                    fileStatus = "Проверь формат файла настроек"
                    return
                }
                value.prepareImport(current: settings)
                model.send(.configure(value))
                fileStatus = "Настройки загружены"
            }
        } catch { fileStatus = error.localizedDescription }
    }

    private func toggle(_ title: String, _ path: WritableKeyPath<WindowsSettings, Bool>) -> some View {
        DSRow(title: title) { DSToggle(title, isOn: bind(path)) }
    }

    private func toggle(_ title: String, _ path: WritableKeyPath<WindowsSettings, Bool?>) -> some View {
        let option = bind(path)
        return DSRow(title: title) {
            DSToggle(title, isOn: Binding(get: { option.wrappedValue ?? false }, set: { option.wrappedValue = $0 }))
        }
    }

    private func step(_ title: String, _ path: WritableKeyPath<WindowsSettings, Int>, _ range: ClosedRange<Int>, _ unit: String = " пт") -> some View {
        DSRow(title: title) {
            Text("\(settings[keyPath: path])" + unit).monospacedDigit()
            Stepper(title, value: bind(path), in: range).labelsHidden()
        }
    }
}

private extension WindowsSettings {
    var stripWidth: Int {
        get { stageStrip ?? 0 }
        set { stageStrip = newValue }
    }
}
