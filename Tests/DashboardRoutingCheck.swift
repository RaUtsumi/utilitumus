import AppKit
import SwiftUI
import Combine

// Дашборд, меню, чек-лист и остановка при передаче для модулей, которых ведёт утилита. Без утилиты и без подписи:
// статус подставной, окно за экраном. Запуск: Tests/run-dashboard-routing-check.sh. Аргументы: рабочая папка, папка PNG.

let workRoot = URL(fileURLWithPath: CommandLine.arguments[1])
let pngDir = URL(fileURLWithPath: CommandLine.arguments[2])
nonisolated(unsafe) var failures = 0
func check(_ ok: Bool, _ name: String) {
    print((ok ? "ok   " : "FAIL ") + name)
    if !ok { failures += 1 }
}

final class Journal: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [String] = []
    func add(_ item: String) { lock.lock(); items.append(item); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return items }
    func clear() { lock.lock(); items = []; lock.unlock() }
}
let journal = Journal()

final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private var _status: [String: LinkStatus] = [:]
    func status(_ id: String) -> LinkStatus? { lock.lock(); defer { lock.unlock() }; return _status[id] }
    func set(_ id: String, _ status: LinkStatus?) { lock.lock(); _status[id] = status; lock.unlock() }
}
let box = Box()

@MainActor func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

func bundle(_ name: String, in dir: URL) {
    let app = dir.appendingPathComponent(name + ".app/Contents")
    try! FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
    let info: [String: Any] = ["CFBundleShortVersionString": "1.0.0"]
    (info as NSDictionary).write(to: app.appendingPathComponent("Info.plist"), atomically: true)
}

@MainActor func snapshot(_ name: String, _ view: some View, width: CGFloat = 760, height: CGFloat = 420) async -> NSBitmapImageRep {
    let root = ZStack { DSBackground(module: .sound, neutral: true); view }
        .environment(\.pageActive, true)
        .environment(\.moduleControls, DSModuleControls.forEnvironment)
        .dsThemed()
        .frame(width: width, height: height)
    let host = NSHostingView(rootView: root)
    let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: width, height: height),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = host
    window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
    window.orderBack(nil)
    await pause(0.5)
    host.layoutSubtreeIfNeeded()
    if name.hasPrefix("fans-layout-") {
        var modes: [CGRect] = []
        func inspect(_ v: NSView) {
            if let picker = v as? NSSegmentedControl, picker.segmentCount == 3, !picker.isHiddenOrHasHiddenAncestor {
                modes.append(picker.convert(picker.bounds, to: host))
            }
            v.subviews.forEach { inspect($0) }
        }
        inspect(host)
        print(name, modes)
        check(modes.count == 2 && !modes[0].intersects(modes[1]) && modes.allSatisfy { host.bounds.contains($0) },
              "режимы обоих вентиляторов видны и не пересекаются: \(name)")
    }
    let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: pngDir.appendingPathComponent(name + ".png"))
    window.orderOut(nil)
    window.contentView = nil
    return rep
}

func differing(_ a: NSBitmapImageRep, _ b: NSBitmapImageRep, fromRow: Int = 0) -> Int {
    guard a.pixelsWide == b.pixelsWide, a.pixelsHigh == b.pixelsHigh, let x = a.bitmapData, let y = b.bitmapData else { return Int.max }
    var count = 0
    for i in (fromRow * a.pixelsWide)..<(a.pixelsWide * a.pixelsHigh) where memcmp(x + i * 4, y + i * 4, 4) != 0 { count += 1 }
    return count
}

final class FakeAwake: AwakeModel {
    var isActive = false
    var endDate: Date?
    var keepDisplay: Bool
    var duration: AwakeDuration
    var canStart = true
    init(keepDisplay: Bool, duration: AwakeDuration) {
        self.keepDisplay = keepDisplay
        self.duration = duration
    }
    func toggle() {}
}

final class WireBox: @unchecked Sendable {
    var data = Data()
    var refusal = Data()
    var watches: [LinkWatch] = []
}

/// Модель с управляемой связью: отвечает заданным состоянием, утилиты нет.
@MainActor func fixtureModel<S: Codable & Equatable & Sendable, A: Codable & Sendable, M: RemoteModuleModel<S, A>>(
    make: (RemoteModuleLink) -> M, edit: (inout S) -> Void) async -> (model: M, wire: WireBox) {
    let wire = WireBox()
    let link = RemoteModuleLink(state: { wire.data }, action: { _ in wire.refusal },
                                setWatch: { wire.watches.append($0) }, onPing: { _ in })
    let model = make(link)
    var state = model.state
    edit(&state)
    wire.data = LinkWire.encoded(state)
    wire.refusal = LinkWire.encoded(LinkReply(state: state, error: "Утилита занята"))
    await model.read()
    return (model, wire)
}

@MainActor func run() async {
    let appsDir = workRoot.appendingPathComponent("Apps")
    try? FileManager.default.createDirectory(at: appsDir, withIntermediateDirectories: true)
    for name in ["Sound", "Load", "Windows", "Keyboard"] { bundle(name, in: appsDir) }
    let paths = SatellitePaths(appsDir: appsDir, agentsDir: workRoot.appendingPathComponent("Agents"))
    SatelliteRegistry.standEnvironment = SatelliteEnvironment(
        paths: paths, defaults: Kit.defaults,
        installer: SatelliteInstaller(paths: paths, launchctl: { _ in }, download: { $0 }, verify: { _, _ in }),
        commands: SatelliteCommands(
            status: { id in
                guard let status = box.status(id) else { throw LinkError.timeout }
                return status
            },
            setEnabled: { id, on in journal.add("enabled \(id) \(on)") },
            openWindow: { _ in },
            action: { id, data in
                journal.add("action \(id) \(String(decoding: data, as: UTF8.self))")
                return Data(#"{"error":"нельзя"}"#.utf8)
            },
            performStep: { id, step in
                journal.add("step \(id) \(step)")
                throw LinkError.timeout
            }),
        loadCatalog: { Data(#"{"schema":1,"apps":[]}"#.utf8) },
        hubVersion: "0.6.0", modules: .shared)
    let modules = ModuleManager.shared
    let registry = SatelliteRegistry.shared

    let (twoFans, _) = await fixtureModel(make: { RemoteFansModel(id: "t.fans.layout", link: $0, canRead: { true }) }) { (s: inout FansState) in
        s.helperStatus = .ready
        s.fans = [2069.0, 2173.0].enumerated().map { FanReading(index: $0.offset, actual: $0.element, min: 1499, max: 4744, isManual: true, target: $0.element) }
        s.configs = Array(repeating: FanConfig(fromTemp: 60, toTemp: 75), count: 2)
        s.cpuSensors = [SensorReading(key: "CPU", value: 62)]
        s.gpuSensors = [SensorReading(key: "GPU", value: 53)]
        s.gameModeEnabled = true
    }
    let language = InterfaceStrings.shared.language
    for lang in InterfaceLanguage.allCases {
        Kit.defaults.set(lang.rawValue, forKey: InterfaceLanguage.key)
        InterfaceStrings.shared.language = lang
        if lang != .russian { check(localizedUI("Процессор") == "CPU", "загружен перевод \(lang)") }
        for width in [622, 540] {
            _ = await snapshot("fans-layout-\(lang.rawValue)-\(width)", FansView(model: twoFans), width: CGFloat(width), height: 740)
        }
    }
    Kit.defaults.set(language.rawValue, forKey: InterfaceLanguage.key)
    InterfaceStrings.shared.language = language

    // MARK: Чистая часть — карточка из статуса
    print("== карточка из статуса")
    let quick = LinkQuickAction(title: "Обновить", icon: nil, action: Data(#"{"refresh":{}}"#.utf8))
    let plain = LinkStatus(enabled: true, line: "память 8 из 16 ГБ", needsSetup: 0, quickActions: [quick])
    var expected = DashState(text: "память 8 из 16 ГБ", actionTitle: "Обновить")
    expected.quick = quick
    check(DashboardLive.externalState(status: plain, model: nil) == expected, "строка и действие из статуса")
    check(DashboardLive.externalState(status: nil, model: nil) == DashState(text: "не отвечает", attention: true), "нет ответа: не отвечает")
    check(DashboardLive.externalState(status: LinkStatus(enabled: false, line: "x", needsSetup: 0), model: nil)
          == DashState(on: false, text: "выключен"), "выключена: «выключен», кнопка «Включить»")
    check(DashboardLive.externalState(status: LinkStatus(enabled: true, line: "x", needsSetup: 2, attention: false), model: nil)
          == DashState(text: "нужен доступ", attention: true), "нужен шаг: «нужен доступ»")
    check(DashboardLive.externalState(status: LinkStatus(enabled: true, line: "перегрев", needsSetup: 0, attention: true), model: nil)
          == DashState(text: "перегрев", attention: true), "оранжевое из статуса")

    // Карточка «Не спать»: модель, а не строка статуса.
    let awakeModel = RemoteAwakeModel(id: "test.awake", canRead: { false })
    let awakeStatus = LinkStatus(enabled: true, line: "Mac не уснёт", needsSetup: 0, quickActions: [quick])
    check(DashboardLive.externalState(status: awakeStatus, model: awakeModel) == DashboardLive.awake(awakeModel),
          "Не спать: карточка из модели, не из статуса")
    check(DashboardLive.awake(awakeModel) == DashboardLive.awake(FakeAwake(keepDisplay: awakeModel.keepDisplay, duration: awakeModel.duration)),
          "Не спать: карточка зависит только от состояния модели")
    check(awakeModel.menuUsesQuickActions == false, "Не спать: меню рисует свой пункт")

    // MARK: Меню
    print("== меню")
    let order = Module.allCases
    for m in [Module.sound, .load, .awake] { modules.setExternal(m, true) }
    let entries: [Module: SatelliteRegistry.Entry] = [
        .load: .init(catalog: nil, installedVersion: "1", status: plain, responding: true),
        .sound: .init(catalog: nil, installedVersion: "1", status: LinkStatus(enabled: true, line: "x", needsSetup: 0), responding: true),
        .awake: .init(catalog: nil, installedVersion: "1", status: awakeStatus, responding: true),
    ]
    let sections = MenuQuickActions.sections(order: order, modules: modules, entries: entries)
    check(sections == [.init(module: .load, actions: [quick])], "секция только у модуля с утилитой и действиями; Не спать и без действий нет")
    var off = entries
    off[.load]?.status = LinkStatus(enabled: false, line: "x", needsSetup: 0, quickActions: [quick])
    check(MenuQuickActions.sections(order: order, modules: modules, entries: off).isEmpty, "выключенного модуля в меню нет")
    for m in [Module.sound, .load, .awake] { modules.setExternal(m, false) }

    // MARK: Сброс
    print("== сброс")
    let snapshotKeys: [String: Any] = ["ModuleOn.keyboard": true, "Keyboard.KeepSystemFnOff": true, "App.keyboard.HandedOver": true]
    let plan = ModuleReset.plan(snapshot: snapshotKeys, moduleIDs: ["keyboard", "sound"], handedOver: { $0 == "keyboard" })
    check(plan?.askUtility == ["keyboard"] && plan?.restoresSystemFn == false, "сброс: ведомая Клавиатура спрашивает утилиту и 🌐 сам не возвращает")
    let plain2 = ModuleReset.plan(snapshot: snapshotKeys, moduleIDs: ["keyboard", "sound"])
    check(plain2?.askUtility == [] && plain2?.restoresSystemFn == true, "сброс: без утилиты как прежде")

    // MARK: Чек-лист утилиты
    print("== чек-лист")
    let steps = [
        LinkSetupStep(id: "windows.ax", title: "Универсальный доступ", why: "зачем", icon: "lock.shield.fill", done: false),
        LinkSetupStep(id: "windows.opt", title: "Рекомендация", why: "зачем", icon: "star", kind: .recommendation, required: false, done: false),
        LinkSetupStep(id: "windows.capture", title: "Запись звука", why: "система спросит", icon: "waveform", verifiable: false, done: true),
    ]
    box.set("windows", LinkStatus(enabled: true, line: "x", needsSetup: 1, setupSteps: steps))
    box.set("load", plain)
    box.set("sound", LinkStatus(enabled: true, line: "слежу за микрофоном", needsSetup: 0))
    box.set("keyboard", nil)
    modules.setOn(.windows, true)
    await registry.update()
    // Утилита стоит, шаг не сделан: передача всё равно состоялась, чек-лист — шаги утилиты.
    check(modules.isExternal(.windows), "шаг не сделан: модуль передан")
    let shown = Module.windows.setupSteps
    check(shown.map(\.id) == ["windows.ax", "windows.opt", "windows.capture"], "чек-лист — шаги утилиты")
    check(shown.map(\.status) == [.needed, .optional, .onDemand], "статусы: нужен, необязательный, непроверяемый не считается готовым")
    check(Module.windows.setupProgress.done == 0 && Module.windows.setupProgress.total == 2, "непроверяемый шаг не идёт в счёт готовых")
    AccessState.shared.refresh()
    check(Module.windows.isBlocked, "модуль заблокирован шагом утилиты")
    let store = StoreModel.shared
    check(store.missingPermissions(.windows).map(\.id) == ["windows.ax"], "в Сторе только обязательный доступ, без рекомендаций и запроса по требованию")
    check(store.missingPermissions(.keyboard).isEmpty, "без ответа утилиты кнопок доступа нет")
    let needsAccess = await snapshot("store-needs-access", StoreDetail(module: .windows).frame(width: 380))
    store.requestPermission(.windows, id: "windows.opt")
    store.requestPermission(.windows, id: "windows.capture")
    await pause(0.1)
    check(!journal.all.contains(where: { $0.hasPrefix("step ") }), "просмотр и неподходящие шаги не запрашивают доступ")
    SetupFlow.shared.doAll(.windows)
    await pause(0.1)
    check(!journal.all.contains("step windows windows.ax"), "автоматическая настройка не просит разрешений")
    store.requestPermission(.windows, id: "windows.ax")
    await pause(0.3)
    check(journal.all.contains("step windows windows.ax"), "шаг уходит утилите, не выполняется в центре: \(journal.all)")
    check(registry.stepErrors["windows.windows.ax"] != nil, "молчание утилиты видно на шаге")
    box.set("windows", plain)
    await registry.update()
    let ready = await snapshot("store-access-ready", StoreDetail(module: .windows).frame(width: 380))
    check(differing(needsAccess, ready) > 0, "карточка меняется после подтверждения утилиты")
    check(store.missingPermissions(.windows).isEmpty, "утилита подтвердила готовность, кнопка исчезает")
    store.requestPermission(.windows, id: "windows.ax")
    await pause(0.1)
    check(journal.all.filter { $0 == "step windows windows.ax" }.count == 1, "устаревшая кнопка не повторяет запрос")
    // Ответа нет: у ведомого модуля шагов «из центра» нет.
    modules.setExternal(.keyboard, true)
    check(Module.keyboard.setupSteps.isEmpty, "ведомый без ответа: шагов центра нет, не «готово» по разрешениям центра")
    modules.setExternal(.keyboard, false)
    // Быстрое действие: идёт утилите как есть, отказ виден.
    journal.clear()
    registry.perform(quick, module: .load)
    await pause(0.3)
    check(journal.all == [#"action load {"refresh":{}}"#], "быстрое действие уходит в moduleAction как есть: \(journal.all)")
    check(registry.actionErrors[.load] == "нельзя", "отказ утилиты виден")

    // MARK: Модуль без утилиты
    print("== модуль без утилиты")
    // Чистый лист: ни бандлов, ни передачи, ни включённых модулей.
    for module in Module.allCases {
        modules.setOn(module, false)
        Kit.defaults.removeObject(forKey: ModuleHandover.handedOverKey(module.rawValue))
    }
    try? FileManager.default.removeItem(at: appsDir)
    await registry.update()
    check(Module.allCases.allSatisfy { !modules.isExternal($0) && !modules.isOn($0) }, "чистый лист перед снимками")
    check(MenuQuickActions.sections(order: order, modules: modules, entries: entries).isEmpty, "без утилит быстрых действий в меню нет, что бы ни лежало в статусах")
    check(AppMenuBarScene.switchable(modules).isEmpty, "без утилит переключателей в меню нет")
    let emptyPage = await snapshot("no-modules", DashboardPage(open: { _ in }))
    for module in Module.allCases {
        modules.setOn(module, true)
        await registry.update()
        check(modules.wantsUtility(module), "\(module.rawValue): модуль включён, утилита нужна")
        let state = DashboardLive.snapshot(module)
        check(state == DashState(text: "утилита не установлена", attention: true) && state.actionTitle == nil && state.on,
              "\(module.rawValue): карточка «утилита не установлена», оранжевая, без действий и без «Включить»")
        check(!AppMenuBarScene.switchable(modules).contains(module), "\(module.rawValue): в меню переключателя нет")
        // Просить некого: ни команды, ни включения, ни установки сама карточка не делает.
        journal.clear()
        DashboardLive.perform(module, ask: { _ in check(false, "\(module.rawValue): вопрос у карточки без действий") })
        await pause(0.05)
        check(journal.all.isEmpty && modules.wantsUtility(module), "\(module.rawValue): действие карточки ничего не делает: \(journal.all)")
        modules.setOn(module, false)
        check(DashboardLive.snapshot(module) == DashState(text: "утилита не установлена", attention: true),
              "\(module.rawValue): и у открытой страницы не установленного модуля та же строка, а не «выключен» с кнопкой")
    }
    modules.setOn(.mixer, true)
    let missingPage = await snapshot("missing-mixer", DashboardPage(open: { _ in }))
    check(differing(emptyPage, missingPage) > 0, "карточка модуля без утилиты видна на дашборде")
    modules.setOn(.mixer, false)

    print("== шапка дашборда")
    check(DashboardPage.summary(on: 2, of: 3, needAccess: [], missing: [.mixer]) == "Нет утилиты: \(Module.mixer.title) · 2 из 3 модулей включены",
          "нет утилиты: шапка говорит об этом, а не «Всё работает»")
    check(DashboardPage.summary(on: 1, of: 3, needAccess: [.windows], missing: [.mixer, .load])
          == "Нужен доступ: \(Module.windows.title) · Нет утилиты: \(Module.mixer.title), \(Module.load.title) · 1 из 3 модулей включён",
          "нужен доступ и нет утилиты: оба")
    check(DashboardPage.summary(on: 2, of: 2, needAccess: [], missing: []).hasPrefix("Всё работает"), "всё на месте: «Всё работает»")
    check(DashboardPage.summary(on: 0, of: 1, needAccess: [], missing: []).hasPrefix("Ничего не включено"), "всё выключено: «Ничего не включено»")

    // MARK: Пиксели — карточка модуля с утилитой
    print("== пиксели")
    // Окна с невыполненным шагом: карточка оранжевая, шапка просит доступ.
    let windowsStatus = LinkStatus(enabled: true, line: "x", needsSetup: 1, setupSteps: [steps[0]])
    bundle(SatelliteRegistry.bundleName(.windows), in: appsDir)
    box.set(Module.windows.rawValue, windowsStatus)
    Kit.defaults.set(true, forKey: ModuleHandover.handedOverKey(Module.windows.rawValue))
    await registry.update()
    AccessState.shared.refresh()
    check(modules.isExternal(.windows), "windows: утилита ведёт модуль")
    check(DashboardLive.snapshot(.windows).text != "утилита не установлена", "windows: карточка больше не про установку")
    let windowsShot = await snapshot("external-windows", DashboardPage(open: { _ in }))
    check(differing(emptyPage, windowsShot) > 0, "карточка Окон снята")
    Kit.defaults.removeObject(forKey: ModuleHandover.handedOverKey(Module.windows.rawValue))
    try? FileManager.default.removeItem(at: appsDir.appendingPathComponent(SatelliteRegistry.bundleName(.windows) + ".app"))
    await registry.update()
    check(!modules.isExternal(.windows), "windows: снято")

    // MARK: Маршрутизация по RemoteModules
    print("== RemoteModules")
    for module in Module.allCases {
        let model = RemoteModules.model(module)
        if module == .browser {
            check(model == nil, "browser: модели нет, экран читает общий домен сам")
            continue
        }
        let expectedType = "Remote\(module.rawValue.prefix(1).uppercased() + module.rawValue.dropFirst())Model"
        check(model.map { String(describing: type(of: $0)) } == expectedType, "\(module.rawValue): модель \(expectedType)")
        check(model != nil && model === RemoteModules.model(module), "\(module.rawValue): модель одна на всех (shared)")
    }
    for m in Module.allCases { modules.setExternal(m, true) }
    check(RemoteModules.external(modules).map(\.0).count == Module.allCases.count - 1, "external: все ведомые, кроме браузера")
    for m in Module.allCases { modules.setExternal(m, false) }

    // MARK: Пиксели — карточка из состояния по связи
    print("== пиксели из состояния утилиты")
    struct Fixture {
        let module: Module
        let model: any RemoteModuleSurface
        /// Что должна показать карточка по этим данным, записано руками.
        let expected: DashState
    }
    var fixtures: [Fixture] = []
    do {
        let (m, _) = await fixtureModel(make: { RemoteFansModel(id: "t.fans", link: $0, canRead: { true }) }) { (s: inout FansState) in
            s.fullPower = true; s.helperStatus = .ready; s.conflict = nil
        }
        fixtures.append(Fixture(module: .fans, model: m, expected: DashState(text: "Макс", actionTitle: "Авто", actionIcon: "arrow.uturn.backward")))
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteMixerModel(id: "t.mixer", link: $0, canRead: { true }) }) { (s: inout MixerState) in
            s.apps = [MixerAppState(id: "a", name: "Музыка", volume: 0.5, muted: false)]
        }
        fixtures.append(Fixture(module: .mixer, model: m, expected: DashState(text: "играет Музыка · 50 %")))
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteKeyboardModel(id: "t.keyboard", link: $0, canRead: { true }) }) { (s: inout KeyboardState) in
            s.features = [KeyboardFeature.fnLanguage.rawValue]; s.tapActive = true; s.systemUsage = 0; s.secureInputApp = nil
            s.currentName = "Русская"
        }
        fixtures.append(Fixture(module: .keyboard, model: m, expected: DashState(text: "Русская", verbatim: true)))
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteSoundModel(id: "t.sound", link: $0, canRead: { true }) }) { (s: inout SoundState) in
            s.currentInputName = "MacBook Pro Microphone"
        }
        fixtures.append(Fixture(module: .sound, model: m, expected: DashState(text: "MacBook Pro Microphone", verbatim: true)))
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteClipboardModel(id: "t.clipboard", link: $0, canRead: { true }) }) { (s: inout ClipboardState) in
            s.totalCount = 7; s.storeError = nil
        }
        fixtures.append(Fixture(module: .clipboard, model: m, expected: DashState(text: "\(m.hotKeyLabel) · 7 записей")))
    }
    do {
        let strings = InterfaceStrings.shared
        let previous = strings.language
        defer { strings.language = previous }
        for lang in [InterfaceLanguage.english, .spanish] {
            strings.language = lang
            check(DashState(text: "Звук", verbatim: true).displayText == "Звук", "Название устройства не переводится")
        }
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteLoadModel(id: "t.load", canRead: { true }, link: $0) }) { (s: inout LoadState) in s.measure = nil }
        fixtures.append(Fixture(module: .load, model: m, expected: DashState(text: "открой для замера", actionTitle: "Обновить")))
    }
    do {
        let (m, _) = await fixtureModel(make: { RemoteVoiceModel(id: "t.voice", link: $0, canRead: { true }) }) { (s: inout VoiceState) in
            s.recording = true
        }
        fixtures.append(Fixture(module: .voice, model: m, expected: DashState(text: "идёт запись…")))
    }
    let plainStatus = LinkStatus(enabled: true, line: "строка статуса", needsSetup: 0)
    for f in fixtures {
        check(DashboardLive.externalState(status: plainStatus, model: f.model) == f.expected,
              "\(f.module.rawValue): карточка из состояния утилиты")
    }
    // Настоящий путь: модуль без утилиты, утилита появилась, реестр передал ей модуль, карточка сменилась; утилиту убрали, карточка вернулась.
    for f in fixtures {
        RemoteModules.testModels[f.module] = f.model
        modules.setOn(f.module, true)
        AccessState.shared.refresh()
        check(DashboardLive.snapshot(f.module) == DashboardLive.missingState, "\(f.module.rawValue): без утилиты модель не читается")
        let missing = await snapshot("fixture-missing-\(f.module.rawValue)", DashboardPage(open: { _ in }))
        modules.setOn(f.module, false)
        bundle(SatelliteRegistry.bundleName(f.module), in: appsDir)
        box.set(f.module.rawValue, plainStatus)
        Kit.defaults.set(true, forKey: ModuleHandover.handedOverKey(f.module.rawValue))
        await registry.update()
        check(modules.isExternal(f.module), "\(f.module.rawValue): утилита ведёт модуль")
        check(DashboardLive.snapshot(f.module) == f.expected, "\(f.module.rawValue): карточка идёт через реестр и модель")
        check(AppMenuBarScene.switchable(modules).contains(f.module), "\(f.module.rawValue): в меню есть переключатель")
        let external = await snapshot("fixture-external-\(f.module.rawValue)", DashboardPage(open: { _ in }))
        check(!f.module.isBlocked, "\(f.module.rawValue): у утилиты без шагов шапка не просит доступ")
        check(differing(missing, external) > 0, "\(f.module.rawValue): карточка на экране сменилась")
        Kit.defaults.removeObject(forKey: ModuleHandover.handedOverKey(f.module.rawValue))
        try? FileManager.default.removeItem(at: appsDir.appendingPathComponent(SatelliteRegistry.bundleName(f.module) + ".app"))
        await registry.update()
        check(!modules.isExternal(f.module), "\(f.module.rawValue): снято")
        RemoteModules.testModels[f.module] = nil
    }

    // MARK: Меню и действия карточки
    print("== меню и действия")
    for f in fixtures where [Module.fans, .clipboard].contains(f.module) {
        check(f.model.menuUsesQuickActions == false, "\(f.module.rawValue): меню рисует модуль, не быстрые действия статуса")
    }
    for f in fixtures where [Module.mixer, .keyboard, .sound, .load, .voice].contains(f.module) {
        check(f.model.menuUsesQuickActions == true, "\(f.module.rawValue): в меню быстрые действия статуса, как раньше")
    }
    // Проверяем ответ на команду через подставную связь, без обращения к помощнику.
    if let fans = fixtures.first(where: { $0.module == .fans })?.model as? RemoteFansModel {
        check(fans.actionError == nil, "вентиляторы: до команды ошибки нет")
        await fans.perform(.setAllAuto)
        check(fans.actionError == "Утилита занята", "вентиляторы: отказ утилиты виден в модели")
    } else {
        check(false, "нет модели вентиляторов для проверки отказа")
    }
    // Слежение за состоянием включено только пока дашборд виден.
    do {
        let (m, wire) = await fixtureModel(make: { RemoteMixerModel(id: "t.mixer2", link: $0, canRead: { true }) }) { (_: inout MixerState) in }
        check(wire.watches == [.none], "микшер: до показа дашборда слежения нет: \(wire.watches)")
        m.setDashboardVisible(true)
        m.setDashboardVisible(false)
        check(wire.watches == [.none, .changes, .none], "микшер: слежение только пока дашборд виден: \(wire.watches)")
        m.setScreenOpen(true)
        m.setDashboardVisible(true)
        m.setDashboardVisible(false)
        check(wire.watches.last == .screen, "аренда экрана сильнее слежения дашборда: \(wire.watches)")
    }
    // Вентиляторы и Нагрузка шлют и меряют только при аренде экрана: пока дашборд виден, карточка живая, скрыт — аренды нет.
    do {
        let wire = WireBox()
        var ping: (@MainActor () -> Void)?
        let link = RemoteModuleLink(state: { wire.data }, action: { _ in wire.refusal },
                                    setWatch: { wire.watches.append($0) }, onPing: { ping = $0 })
        let model = RemoteFansModel(id: "t.fans.live", link: link, canRead: { true })
        func publish(rpm: Double) {
            var state = model.state
            state.helperStatus = .ready
            state.fans = [FanReading(index: 0, actual: rpm, min: 1200, max: 6000, isManual: false, target: 0)]
            wire.data = LinkWire.encoded(state)
        }
        func text() -> String { model.dashboardState(base: DashState(text: "статус"), status: nil).text }
        check(wire.watches == [.none], "вентиляторы: до показа дашборда аренды нет: \(wire.watches)")
        model.setDashboardVisible(true)
        check(wire.watches == [.none, .screen], "вентиляторы: дашборд виден, аренда экрана: \(wire.watches)")
        publish(rpm: 2000)
        ping?()
        await pause(0.3)
        check(text().contains("2000 об/мин"), "вентиляторы: пинг утилиты обновил карточку: \(text())")
        publish(rpm: 3000)
        ping?()
        await pause(0.3)
        check(text().contains("3000 об/мин"), "вентиляторы: следующий пинг тоже: \(text())")
        model.setDashboardVisible(false)
        check(wire.watches == [.none, .screen, .none], "вентиляторы: дашборд скрыт, аренда снята: \(wire.watches)")
    }
    do {
        let (m, wire) = await fixtureModel(make: { RemoteLoadModel(id: "t.load2", canRead: { true }, link: $0) }) { (_: inout LoadState) in }
        check(wire.watches == [.none], "нагрузка: до показа дашборда аренды нет: \(wire.watches)")
        m.setDashboardVisible(true)
        m.setDashboardVisible(false)
        check(wire.watches == [.none, .screen, .none], "нагрузка: аренда экрана только пока дашборд виден: \(wire.watches)")
    }

    // Экраны без настоящих устройств, глобальных сочетаний и перемещения значков.
    let windows = await snapshot("windows", WindowsView(model: PreviewWindows()))
    let brightness = await snapshot("brightness", BrightnessView(model: PreviewBrightness()))
    let menubar = await snapshot("menubar", MenubarView(model: PreviewMenubar()))
    let sample = BatterySample(level: 56, current: 2800, full: 5000, design: 5500, cycles: 78,
                               temperature: 31, volts: 12, amps: -1)
    let mac = BatteryDevice(id: "mac", name: "Этот Mac", sample: sample, source: "От батареи")
    let battery = await snapshot("battery", BatteryView(state: BatteryState(devices: [mac], scanned: true), send: { _ in }))
    let blank = await snapshot("empty-content", Color.clear)
    for (module, bitmap) in [(Module.windows, windows), (.menubar, menubar), (.brightness, brightness), (.power, battery)] {
        check(bitmap.pixelsWide == blank.pixelsWide && bitmap.pixelsHigh == blank.pixelsHigh
              && differing(bitmap, blank) > 5000, "\(module.title) открывается в штатной ширине окна")
        check(NSImage(systemSymbolName: module.icon, accessibilityDescription: nil) != nil, "\(module.title) имеет значок")
    }
}

@MainActor final class PreviewWindows: WindowsModel {
    let snapshot = WindowsState()
    func send(_ action: WindowsAction) {}
}

@MainActor final class PreviewBrightness: BrightnessModel {
    var actionError: String? { nil }
    let state = BrightnessState(displays: [
        .init(id: "1", name: "Mi Monitor", builtin: false, level: 60),
        .init(id: "2", name: "Встроенный дисплей Retina", builtin: true, level: 80)
    ], syncEnabled: true, systemLevel: 80)
    func send(_ action: BrightnessAction) {}
}

@MainActor final class PreviewMenubar: MenubarModel {
    var actionError: String? { nil }
    let state = MenubarState(trusted: true, entries: [
        MenubarEntry(id: "1", name: "Плеер", hidden: true),
        MenubarEntry(id: "2", name: "Звук", hidden: false)
    ])
    func send(_ action: MenubarAction) {}
}

await run()
print(failures == 0 ? "ВСЁ ОК" : "ПРОВАЛОВ: \(failures)")
exit(failures == 0 ? 0 : 1)
