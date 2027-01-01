import AppKit
import Combine
import SwiftUI

/// launchd придерживает перезапуск процесса, прожившего меньше 10 с: столько копия может не отвечать.
private let forwardRetryWindow: TimeInterval = 12

/// Точка входа утилиты: `SatelliteMain.run(МойМодуль())` в `main.swift`. При наличии агента Finder
/// передаёт ему открытие окна. Без агента окно и модуль принадлежат самой скачанной копии.
enum SatelliteMain {
    @MainActor private static var delegate: SatelliteAppDelegate?

    @MainActor static func run(_ module: @autoclosure @escaping @MainActor () -> SatelliteModule) {
        let host = SatelliteHost(makeModule: module)
        #if KIT_DEV_ALONE
        // Дев-копия одна на свои настройки и ни с кем не связана: пересылать окно некому. Отказ без подставного дома здесь.
        _ = Kit.defaults
        let app = NSApplication.shared
        app.setActivationPolicy(Kit.standWindowHidden ? .accessory : .regular)
        #else
        if host.launch == .forward { host.forwardOpenWindowAndExit() }
        #if !KIT_TEST_DEFAULTS
        if host.launch == .standalone { host.reserveStandalone() }
        #endif
        let app = NSApplication.shared
        app.setActivationPolicy(host.launch == .standalone ? .regular : .accessory)
        if host.launch == .standalone {
            let menu = NSMenu()
            let appMenu = NSMenu()
            menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
            appMenu.delegate = host.hubMenu
            appMenu.addItem(host.hubMenu.makeItem())
            appMenu.addItem(.separator())
            appMenu.addItem(withTitle: localizedFormat("Завершить «%@»", host.module.module.title), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
            app.mainMenu = menu
        }
        #endif
        delegate = SatelliteAppDelegate(host)
        app.delegate = delegate
        app.run()
    }
}

private final class SatelliteAppDelegate: NSObject, NSApplicationDelegate {
    private let host: SatelliteHost
    init(_ host: SatelliteHost) { self.host = host }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { host.startWhenAvailable() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard host.launch == .standalone else { return true }
        host.linkOpenWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { host.terminating() }
    }

    #if KIT_DEV_ALONE
    /// Значка в строке меню и центра нет: окно не открыть заново, закрыли его — значит, закончили.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    #endif
}

#if KIT_TEST_DEFAULTS
/// Система возвращает окно с заголовком на экран: стенду нужно, чтобы оно осталось за ним.
private final class SatelliteWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
#else
private typealias SatelliteWindow = NSWindow
#endif

/// Единственный источник действия для главного меню, значка и ссылки под статусом.
@MainActor
fileprivate final class SatelliteHubMenu: NSObject, NSMenuDelegate {
    private let module: Module
    private let update: (Bool) -> Void

    init(module: Module, update: @escaping (Bool) -> Void) {
        self.module = module
        self.update = update
        super.init()
    }

    func current() -> MenuBarIcon.HubAction {
        #if KIT_TEST_DEFAULTS
        return .download
        #else
        let action = MenuBarIcon.HubAction.resolve(running: SatelliteHub.bundleURL,
            registered: NSWorkspace.shared.urlForApplication(withBundleIdentifier: Kit.hubBundleID))
        update(action == .download)
        return action
        #endif
    }

    func makeItem() -> NSMenuItem {
        let item = NSMenuItem(title: current().title, action: #selector(selectHub(_:)), keyEquivalent: "")
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items.first(where: { $0.target === self })?.title = current().title
    }

    @objc private func selectHub(_ item: NSMenuItem) {
        #if !KIT_TEST_DEFAULTS
        let action = current()
        // Если центр появился или исчез за время показа меню, не подменять выбранное действие.
        guard item.title == action.title else { NSSound.beep(); return }
        switch action {
        case .download:
            NSWorkspace.shared.open(MenuBarIcon.HubAction.downloadURL)
        case .open(let url):
            if SatelliteHub.bundleURL == url {
                MenuBarIcon.requestOpen(module, hub: url)
                return
            }
            // Регистрация в Launch Services сама по себе не подтверждает подпись.
            let identifier = Kit.hubBundleID
            Task {
                do {
                    try await Task.detached { try KitSigning.verifyApp(url, identifier: identifier) }.value
                    guard current() == .open(url) else { return }
                    MenuBarIcon.requestOpen(module, hub: url)
                } catch {
                    NSAlert(error: error).runModal()
                }
            }
        }
        #endif
    }
}

/// Всё в утилите, кроме самого модуля: роль, связь, значок, окно, статус, обновление.
@MainActor
final class SatelliteHost: ObservableObject, LinkHandler {
    // Служба может ждать работающую копию. Контроллеры должны прочитать её последние
    // настройки только после получения блокировки, иначе они затрут новые данные.
    private let makeModule: @MainActor () -> SatelliteModule
    private(set) lazy var module = makeModule()
    let launch: SatelliteRole.Launch
    @Published private(set) var recommendHub = false
    @Published private(set) var mode: SatelliteRole.Mode = .active
    @Published private(set) var enabled = false

    private var id: String { LinkIdentity.id(module.linkName) }
    private let label: String
    private var title: String { module.module.title }

    private var server: LinkServer?
    private var window: NSWindow?
    private var statusItem: MenuBarIconItem?
    fileprivate lazy var hubMenu = SatelliteHubMenu(module: module.module) { [weak self] show in
        guard let self, self.recommendHub != show else { return }
        self.recommendHub = show
    }
    private var reportHotkeyMonitor: ReportHotkeyMonitor?
    /// Что показывает переключатель «Значок в строке меню»: явное «да» (пока ключа нет, он выключен).
    @Published private(set) var menuIconOn = false
    @Published private(set) var menuIconNotice: String?
    private var subscriptions: Set<AnyCancellable> = []
    private var observers: [NSObjectProtocol] = []
    private var runningApps: NSKeyValueObservation?
    private var hubRunning = false
    /// Между `start` и остановкой.
    private var working = false
    private var quitting = false
    private var screenLeased = false
    private var windowOpen = false
    @Published fileprivate(set) var windowStep: LinkSetupStep?
    private var screenForwarded = false
    private var announcedStatus: LinkStatus?

    /// Склейка: подписчикам не чаще 4 раз в секунду, последнее изменение не теряется.
    private lazy var statePing = LinkThrottle(interval: 0.25) { [weak self] in
        if self?.module.module == .power { self?.refreshMenuReading() }
        self?.server?.pingState()
        self?.statusPing.fire()
    }
    /// Уведомление видно всем, поэтому только при смене самого статуса и не чаще раза в секунду.
    private lazy var statusPing = LinkThrottle(interval: 1) { [weak self] in self?.announceStatus() }

    init(makeModule: @escaping @MainActor () -> SatelliteModule) {
        #if KIT_TEST_DEFAULTS
        // Имена служб стенда могут отличаться от bundle id.
        let stand = makeModule()
        label = LinkIdentity.label(stand.linkName)
        self.makeModule = { stand }
        #else
        guard let identifier = Bundle.main.bundleIdentifier else { fatalError("Нет идентификатора утилиты") }
        label = identifier
        self.makeModule = makeModule
        #endif
        launch = .current(label: label)
    }

    func currentMode() -> SatelliteRole.Mode {
        return SatelliteRole.decide(
            launch: launch,
            hubRunning: SatelliteHub.isRunning,
            hubVersion: SatelliteHub.version,
            hubModuleOn: Kit.defaults.bool(forKey: SatelliteRole.hubModuleOnKey(id)),
            handedOver: Kit.defaults.bool(forKey: SatelliteRole.handedOverKey(id)))
    }

    private var ownership: SatelliteOwnership?
    private var standaloneOwnership: SatelliteOwnership?
    private var handingOver = false

    #if !KIT_TEST_DEFAULTS
    fileprivate func reserveStandalone() {
        do {
            let reservation = try SatelliteOwnership.standalone(label: label)
            guard try reservation.acquire() else { exit(0) }
            standaloneOwnership = reservation
            // Установка могла завершиться после определения роли, но до блокировки.
            if SatelliteRole.Launch.agentInstalled(label: label) { forwardOpenWindowAndExit() }
        } catch {
            fputs("\(label): не удалось получить блокировку установки: \(error)\n", stderr)
            exit(1)
        }
    }
    #endif

    fileprivate func startWhenAvailable() {
        #if !KIT_TEST_DEFAULTS
        do {
            // Finder и launchd могут унаследовать разные TMPDIR.
            let directory = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true)
            let file = directory.appendingPathComponent("\(label).lock")
            let owner = try SatelliteOwnership(at: file)
            guard try owner.acquire() else {
                // Отдельная копия уступит место, как только завершит текущую операцию.
                // До этого не запускаем модуль и не публикуем его XPC.
                guard launch == .service else { exit(0) }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { self.startWhenAvailable() }
                return
            }
            ownership = owner
            Kit.defaults.synchronize()
        } catch {
            fputs("\(title): не удалось получить блокировку: \(error)\n", stderr)
            exit(1)
        }
        #endif
        run()
    }

    private func run() {
        module.bindOpenWindow { [weak self] in self?.showWindow() }
        #if !KIT_TEST_DEFAULTS
        statusItem = MenuBarIconItem(
            module: module.module,
            content: { [weak self] in
                guard let self else { return .init(status: "", actions: []) }
                guard self.working else { return .init(status: self.statusLine(), actions: []) }
                return .init(status: self.module.menuDetails ?? self.statusLine(),
                             actions: self.module.quickActions, controls: self.module.makeMenuControls())
            },
            perform: { [weak self] quick in _ = self?.module.handle(quick.action) },
            hubItem: { [hubMenu] in hubMenu.makeItem() },
            hide: { [weak self] in self?.setMenuIcon(false) },
            click: { [weak self] in self?.showWindow() })
        #endif
        refresh()

        module.changes.sink { [weak self] _ in
            self?.objectWillChange.send()
            self?.statePing.fire()
        }.store(in: &subscriptions)

        // Не didLaunch/didTerminate: о приложениях без Dock (утилита сама такая, центр — при выключенной настройке Dock)
        // они не сообщают, и значок не вернулся бы после выхода центра.
        runningApps = NSWorkspace.shared.observe(\.runningApplications) { [weak self] _, _ in
            Task { @MainActor in self?.hubMayHaveChanged() }
        }
        observers.append(NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CustomPaletteStore.shared.reload() }
        })

        // Только launchd предоставляет именованные службы XPC.
        if launch == .service {
            let server = LinkServer(id: id, handler: self)
            server.resume()
            self.server = server
        }
        installReportHotkeys()
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.refreshWindowStep()
                ReportService.shared.retryPendingOutbox()
            }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { _ = ReportService.shared.flushPendingDraft() }
        })
        // Центр мог спросить раньше, чем сервис поднялся, и теперь показывает «Не отвечает».
        postStatus()

        #if KIT_TEST_DEFAULTS
        installTestSignals()
        #else
        // Самообновление перезапускает агент через launchctl. У скачанной копии его нет.
        if launch == .service { scheduleUpdateChecks() }
        #endif
        if launch == .standalone {
            showWindow()
            hubMayHaveChanged()
        }
    }

    // MARK: - Роль

    /// Роль решается заново: центр мог передать модуль, запуститься или выйти.
    private func refresh() {
        Kit.defaults.synchronize()
        mode = currentMode()
        enabled = SatelliteEnabled.load(id: id, defaults: Kit.defaults)
        applyRole()
        hubRunning = SatelliteHub.isRunning
        applyMenuIcon()
        announceStatus()
    }

    /// Значок по сохранённой настройке: без неё его нет. Читается при запуске и при смене роли.
    private func refreshMenuReading() {
        statusItem?.setReading(mode == .active && enabled ? module.menuReading : "")
    }

    private func applyMenuIcon() {
        refreshMenuReading()
        let setting = MenuBarIcon.setting(module.module)
        let shows = MenuBarIcon.utilityShows(setting: setting, hubRunning: hubRunning, active: mode == .active)
        menuIconOn = MenuBarIcon.switchOn(setting)
        menuIconNotice = nil
        statusItem?.isVisible = shows
        statusItem?.setUsesMenu(MenuBarIcon.utilityUsesMenu(hubRunning: launch == .service && hubRunning,
                                                          usesMenuWithoutHub: module.usesMenuWithoutHub))
        #if KIT_TEST_DEFAULTS
        fputs("\(title): значок \(shows ? "виден" : "скрыт")\n", stderr)
        #endif
    }

    /// Из окна утилиты и из «Скрыть значок»: записать и применить сразу. Центр читает ключ из другого процесса,
    /// поэтому сперва `synchronize`, потом сигнал: по нему он перечитает настройку.
    func setMenuIcon(_ on: Bool) {
        if on, !menuIconOn, Module.allCases.filter({ MenuBarIcon.setting($0) == true }).count >= MenuBarIcon.maxPins {
            menuIconNotice = MenuBarIcon.limitNotice
            return
        }
        MenuBarIcon.set(on, module.module)
        Kit.defaults.synchronize()
        applyMenuIcon()
        postStatus()
    }

    /// Пассивная значит остановленная: рядом со встроенным модулем утилита не работает.
    private func applyRole() {
        if mode == .active && enabled {
            if !working {
                working = true
                module.start()
            }
        } else {
            let wasWorking = working
            working = false
            syncScreen()
            if SatelliteRole.mustRelease(mode: mode, enabled: enabled, hubVersion: SatelliteHub.version) {
                module.stop()
            } else if wasWorking {
                module.enterPassive()
            }
        }
        syncScreen()
    }

    private var waitingToYield = false

    private func hubMayHaveChanged() {
        #if !KIT_TEST_DEFAULTS
        // Если центр установил эту же утилиту, уступаем её подписанной службе.
        if launch == .standalone, !waitingToYield, SatelliteRole.Launch.agentInstalled(label: label),
           NSRunningApplication.runningApplications(withBundleIdentifier: label).contains(where: {
               $0.processIdentifier != getpid() && !$0.isTerminated &&
                   SatelliteHub.verify(pid: $0.processIdentifier, identifier: label) != nil
           }) {
            if module.mayRestart && !ReportService.shared.isEditorPresented && !ReportService.shared.isSubmitting {
                handingOver = true
                NSApp.terminate(nil)
                return
            }
            waitingToYield = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                self.waitingToYield = false
                self.hubMayHaveChanged()
            }
        }
        #endif
        if SatelliteHub.isRunning != hubRunning {
            refresh()
            if windowOpen { updateRecommendation() }
        }
    }

    private func updateRecommendation() {
        #if !KIT_TEST_DEFAULTS
        _ = hubMenu.current()
        #endif
    }

    func setEnabled(_ on: Bool) {
        Kit.defaults.set(on, forKey: SatelliteEnabled.key(id))
        refresh()
        postStatus()
    }

    func statusLine() -> String {
        if case .passive(let reason) = mode { return module.statusLine(passiveReason: reason) }
        return module.statusLine(passiveReason: nil)
    }

    private func announceStatus() {
        let status = linkStatus()
        refreshWindowStep(from: status.setupSteps)
        guard status != announcedStatus else { return }
        postStatus()
    }

    private func postStatus() {
        announcedStatus = linkStatus()
        KitLink.postStatusChanged(id)
    }

    fileprivate func terminating() {
        guard !quitting else { return }
        quitting = true
        #if !KIT_TEST_DEFAULTS
        guard ownership != nil else { return }
        #endif
        let wasWorking = working
        working = false
        module.finishSession(launch: launch, working: wasWorking, handingOver: handingOver)
    }

    // MARK: - Экран открыт

    private func syncScreen() {
        let want = working && (screenLeased || windowOpen)
        guard want != screenForwarded else { return }
        screenForwarded = want
        module.screenOpen(want)
    }

    func linkScreenOpen(_ open: Bool) {
        screenLeased = open
        syncScreen()
    }

    func linkWatcherLost() {
        postStatus()
    }

    // MARK: - LinkHandler

    func linkHello() -> LinkHello {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        return LinkHello(id: id, version: version, protocolVersion: KitLink.protocolVersion,
                         oldestProtocolVersion: KitLink.oldestProtocolVersion)
    }

    func linkStatus() -> LinkStatus {
        let steps = module.setupSteps
        return LinkStatus(enabled: enabled, line: statusLine(), needsSetup: steps.filter { $0.required && !$0.done }.count,
                          attention: module.attention, quickActions: module.quickActions, setupSteps: steps)
    }

    func linkModuleState() -> Data { module.state() }
    func linkModuleAction(_ action: Data) -> Data { module.handle(action) }

    /// Только шаги, которые модуль сам объявил.
    func linkPerformSetupStep(_ id: String) -> Data {
        guard module.setupSteps.contains(where: { $0.id == id }) else {
            return LinkWire.encoded(LinkReply(state: linkStatus(), error: "Такого шага нет"))
        }
        let error = module.performSetupStep(id)
        let status = linkStatus()
        announceStatus()
        return LinkWire.encoded(LinkReply(state: status, error: error))
    }

    func linkSetEnabled(_ enabled: Bool) { setEnabled(enabled) }
    /// Только служба центра: у копии из Finder такого вызова в интерфейсе нет. Настройку центр уже записал или снял,
    /// сама команда значения не несёт: снятый ключ словом `false` не передать.
    func linkSetMenuIcon(_ on: Bool) {
        Kit.defaults.synchronize()
        applyMenuIcon()
    }
    func linkOpenWindow() { showWindow() }

    func linkQuit(_ reason: LinkQuitReason) {
        // Центр получил ответ раньше и уже снимает агента: SIGTERM от launchd оборвал бы возврат настроек
        // посередине. Выходим сами, сразу после остановки модуля.
        signal(SIGTERM, SIG_IGN)
        quitting = true
        working = false
        switch reason {
        case .update: module.stopForUpdate()
        case .uninstall: module.stopForUninstall()
        }
        NSApp.terminate(nil)
    }

    // MARK: - Окно

    fileprivate func refreshWindowStep(from steps: [LinkSetupStep]? = nil) {
        let next = windowOpen && working ? LinkSetupStep.nextRequired(in: steps ?? module.setupSteps) : nil
        if windowStep != next { windowStep = next }
    }

    fileprivate func performWindowStep(_ step: LinkSetupStep) -> String? {
        guard windowOpen, working, step.canPerform(in: module.setupSteps) else {
            refreshWindowStep()
            return nil
        }
        let error = module.performSetupStep(step.id)
        announceStatus()
        return error
    }

    private func showWindow() {
        updateRecommendation()
        CustomPaletteStore.shared.reload()
        let window = self.window ?? makeWindow()
        self.window = window
        #if KIT_TEST_DEFAULTS
        // Стенд: окно не показывается пользователю, картинку снимает cacheDisplay.
        if Kit.standWindowHidden {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.setFrameOrigin(NSPoint(x: -10000, y: 0))
            window.orderBack(nil)
        } else {
            bringToFront(window)
        }
        #else
        bringToFront(window)
        #endif
        windowOpen = true
        syncScreen()
        refreshWindowStep()
        DispatchQueue.main.async { ReportService.shared.retryPendingOutbox() }
        let frame = window.frame
        fputs("\(title): окно показано \(Int(frame.width))x\(Int(frame.height)) x=\(Int(frame.minX))\n", stderr)
    }

    func openReportHistory() {
        let reports = ReportService.shared
        ReportWindowPresenter.shared.bind(service: reports) { [weak self] in self?.openReportEditor() }
        reports.retryPendingOutbox()
        reports.openHistory(targetId: "utility.\(id)")
    }

    func openReportEditor() {
        let reports = ReportService.shared
        guard !reports.isEditorPresented else { return }
        let baseContext = ReportRegistry.resolveStandaloneContext(
            module: module.module,
            utilityVersion: linkHello().version,
            installedLauncherVersion: ReportRegistry.installedLauncherVersionOnDisk()
        )
        let presenter = ReportWindowPresenter.shared
        presenter.bind(service: reports) { [weak self] in self?.openReportEditor() }
        let source = presenter.activeCapturableWindow(fallback: window)
        presenter.noteSourceWindow(source)
        var context = baseContext
        if module.module == .clipboard, let source, source !== window, source is NSPanel {
            context.route = "clipboard/panel"
        }
        let captured = ReportCapture.captureWindow(source)
        reports.openNewDraft(context: context, captured: captured)
    }

    private func installReportHotkeys() {
        guard reportHotkeyMonitor == nil else { return }
        let monitor = ReportHotkeyMonitor(
            isEditorOpen: { ReportService.shared.isEditorPresented },
            isSubmitting: { ReportService.shared.isSubmitting },
            acceptsWindow: { ReportWindowPresenter.shared.acceptsShortcut(in: $0, editorOpen: ReportService.shared.isEditorPresented) },
            onOpenEditor: { [weak self] in self?.openReportEditor() },
            onSubmitReport: { NotificationCenter.default.post(name: .submitActiveReport, object: nil) }
        )
        monitor.start()
        reportHotkeyMonitor = monitor
    }

    /// Активацию система может не дать: окно всё равно должно выйти вперёд.
    private func bringToFront(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeWindow() -> NSWindow {
        let size = module.windowSize
        let window = SatelliteWindow(contentRect: NSRect(origin: .zero, size: size),
                                     styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                     backing: .buffered, defer: false)
        window.title = title
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SatelliteWindowRoot(host: self))
        // Размер окна задан здесь: иначе зона заголовка прибавилась бы к нему сверху.
        host.sizingOptions = []
        window.contentView = host
        window.setContentSize(size)
        // Один раз: при следующих показах окно остаётся там, куда его поставили.
        window.center()
        observers.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.windowOpen = false
                self?.refreshWindowStep()
                self?.syncScreen()
            }
        })
        return window
    }

    // MARK: - Копия из Finder

    /// Подключается к своему сервису, просит показать окно и выходит. Копия не ответила за всё окно ожидания —
    /// говорит об этом и тоже выходит: второй работающей копии быть не должно.
    fileprivate func forwardOpenWindowAndExit() -> Never {
        let id = id, title = title
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(forwardRetryWindow)
            var failure: Error?
            repeat {
                do {
                    try await LinkSelfClient.openWindow(id: id)
                    exit(0)
                } catch {
                    failure = error
                    try? await Task.sleep(for: .seconds(0.5))
                }
            } while Date() < deadline
            fputs("\(title): работающая копия не ответила: \(String(describing: failure))\n", stderr)
            Self.showForwardFailure(title)
            exit(1)
        }
        dispatchMain()
    }

    private static func showForwardFailure(_ title: String) {
        #if KIT_TEST_DEFAULTS
        // Стенд: видимых окон нет.
        fputs("\(title): окно об ошибке запуска\n", stderr)
        #else
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = localizedFormat("«%@» не запускается", title)
        alert.informativeText = "Его фоновая часть не ответила. Поставь приложение заново: в Сторе Utilitumus или через install.sh."
        alert.runModal()
        #endif
    }

    // MARK: - Обновления без центра

    #if !KIT_TEST_DEFAULTS
    private var restartPending = false
    private var updateInFlight = false

    private func scheduleUpdateChecks() {
        // Обновляется только по кнопке в центре: ни таймера, ни обращения к каталогу.
        guard SatelliteSelfUpdate.mayUpdateItself(id: id) else { return }
        // Часовой таймер и дата в настройках: Mac спит, а сутки всё равно считаются по календарю.
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkForUpdate() }
        }
        Task { await checkForUpdate() }
    }

    private func checkForUpdate() async {
        // Перезапуск снял бы то, что пользователь сам включил.
        guard module.mayRestart else { return }
        if restartPending { return restart() }
        let schedule = SatelliteSelfUpdate.Schedule(id: id)
        guard !updateInFlight, SatelliteSelfUpdate.enabled, !SatelliteHub.isRunning, schedule.due() else { return }
        updateInFlight = true
        defer { updateInFlight = false }
        var stopped = false
        var installingVersion: String?
        do {
            let (data, _) = try await URLSession.shared.data(from: SatelliteCatalog.url)
            let catalog = try SatelliteCatalog.decode(data)
            guard SatelliteSelfUpdate.enabled, !SatelliteHub.isRunning, module.mayRestart else { return }
            guard let app = SatelliteSelfUpdate.newer(in: catalog, id: id, than: linkHello().version) else {
                schedule.completed()
                return
            }
            installingVersion = app.version
            try await SatelliteSelfUpdate.install(app, target: Bundle.main.bundleURL) {
                try self.prepareForReplacement()
                stopped = true
            }
            schedule.completed()
            restartPending = true
            if module.mayRestart { restart() }
        } catch is CancellationError where !stopped {
            // Условия изменились во время скачивания. Следующий тик проверит их заново.
            return
        } catch {
            if let installingVersion { schedule.failed(version: installingVersion) }
            fputs("\(title): обновление не вышло: \(error.localizedDescription)\n", stderr)
            if stopped { applyRole() }
        }
    }

    private func prepareForReplacement() throws {
        guard SatelliteSelfUpdate.enabled, !SatelliteHub.isRunning, module.mayRestart else {
            throw CancellationError()
        }
        working = false
        syncScreen()
        module.stopForUpdate()
    }

    private func restart() {
        do {
            try KitSigning.run("/bin/launchctl", ["kickstart", "-k", "gui/\(getuid())/\(label)"])
        } catch {
            fputs("\(title): перезапуск не вышел: \(error.localizedDescription)\n", stderr)
        }
    }
    #endif

    // MARK: - Шов для стенда

    #if KIT_TEST_DEFAULTS
    private var testSignals: [DispatchSourceSignal] = []

    /// USR1 — команда модуля, USR2 — снимок окна в файл из `Test.PNGPath`.
    private func installTestSignals() {
        for (number, action) in [(SIGUSR1, { [weak self] in self?.module.standCommand() }),
                                 (SIGUSR2, { [weak self] in self?.writeWindowPNG() })] as [(Int32, @MainActor () -> Void)] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { action() } }
            source.resume()
            testSignals.append(source)
        }
    }

    private func writeWindowPNG() {
        guard let view = window?.contentView, let path = Kit.defaults.string(forKey: "Test.PNGPath"),
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    #endif
}

/// Содержимое окна: страница модуля, фон темы и строка статуса.
private struct SatelliteWindowRoot: View {
    @ObservedObject var host: SatelliteHost

    var body: some View {
        VStack(spacing: 0) {
            if !host.enabled && host.launch == .standalone {
                VStack(spacing: 12) {
                    Text(host.module.module.title).font(DS.pageTitle)
                    DSButton("Включить", style: .primary) { host.setEnabled(true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                if let step = host.windowStep {
                    SatelliteSetupBar(host: host, step: step).id(step.id)
                }
                host.module.windowRoot()
                    .environment(\.visibleSetupStepID, host.windowStep?.id)
            }
            HStack(spacing: 8) {
                if host.launch == .standalone {
                    LanguagePicker().labelsHidden().controlSize(.small)
                }
                VStack(spacing: 3) {
                    Text(localizedUI(host.statusLine()))
                        .font(DS.rowSubtitle).foregroundStyle(.white.opacity(0.6))
                    if host.recommendHub {
                        Link(localizedUI("Скачать Utilitumus — все утилиты в одном окне"),
                             destination: MenuBarIcon.HubAction.downloadURL)
                            .font(DS.rowSubtitle)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, host.recommendHub ? 4 : 10)
        }
        .background(SatelliteBackground(module: host.module.module))
        .environment(\.moduleControls) { _ in AnyView(SatelliteControls(host: host)) }
        .dsThemed()
    }
}

private struct VisibleSetupStepKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// Экран может скрыть дублирующую кнопку, пока этот же шаг виден над ним.
    var visibleSetupStepID: String? {
        get { self[VisibleSetupStepKey.self] }
        set { self[VisibleSetupStepKey.self] = newValue }
    }
}

/// Шаги принадлежат этой утилите и выполняются локально, в том числе без установленного центра.
private struct SatelliteSetupBar: View {
    let host: SatelliteHost
    let step: LinkSetupStep
    @State private var error: String?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: step.icon).foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(localizedUI(step.title)).font(DS.rowTitle)
                Text(localizedUI(step.busy ?? step.why)).font(DS.rowSubtitle)
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let message = step.error ?? error {
                    Text(localizedUI(message)).font(DS.rowSubtitle).foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            DSButton(step.buttonTitle ?? "Разрешить…", style: .primary, small: true) {
                error = host.performWindowStep(step)
            }
            .disabled(step.busy != nil)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color.orange.opacity(0.10))
        .environment(\.dsTint, Color.orange)
        // Внешнее изменение разрешения не всегда меняет модель. Опрос живёт только вместе с полосой.
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                host.refreshWindowStep()
            }
        }
    }
}

private struct SatelliteBackground: View {
    let module: Module
    @Environment(\.dsTheme) private var theme
    var body: some View {
        LinearGradient(colors: theme.background(module), startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Переключатели `App.<id>.Enabled` и `MenuBarIcon.<id>`.
private struct SatelliteControls: View {
    @ObservedObject var host: SatelliteHost
    var body: some View {
        HStack(spacing: 10) {
            DSButton("Репорт", icon: "exclamationmark.bubble", style: .plain, small: true) {
                host.openReportEditor()
            }
            .help(localizedUI("Создать репорт по текущему окну (⌃↩ или ⌘↩)"))
            DSButton("История", icon: "clock", style: .plain, small: true) {
                host.openReportHistory()
            }
            .help(localizedUI("Локальные репорты этой утилиты"))
            if let notice = host.menuIconNotice {
                Text(notice).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
            }
            DSMenuIconSwitch(isOn: Binding(get: { host.menuIconOn }, set: { host.setMenuIcon($0) }))
            HStack(spacing: 7) {
                Text(localizedUI(host.enabled ? "Включён" : "Выключен"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(host.enabled ? 0.85 : 0.5))
                DSToggle("Модуль включён", isOn: Binding(get: { host.enabled }, set: { host.setEnabled($0) }))
            }
        }
    }
}

// MARK: - Выдача доступа из утилиты

extension Kit {
    enum AccessPane: String {
        case accessibility = "Privacy_Accessibility"
        case input = "Privacy_ListenEvent"

        var title: String {
            switch self {
            case .accessibility: localizedUI("Универсальный доступ")
            case .input: localizedUI("Мониторинг ввода")
            }
        }
    }

    /// И из Центра по XPC, и в отдельном окне сюда приходит процесс самой утилиты.
    /// Системные вызовы остаются в контроллерах, чтобы лаунчер не импортировал API запроса прав.
    @MainActor static func openAccessSettings(_ pane: AccessPane, granted: @escaping @MainActor () -> Bool) {
        guard !standRefuses("системные настройки"),
              let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)") else { return }
        let app = Bundle.main.bundleURL
        guard app.pathExtension == "app", Bundle.main.bundleIdentifier?.hasPrefix(hubBundleID + ".app.") == true else { return }
        _ = NSWorkspace.shared.open(url)
        AccessGuide.show(app: app, title: pane.title, granted: granted)
    }
}

@MainActor
private enum AccessGuide {
    private static var current: NSPanel?

    static func show(app: URL, title: String, granted: @escaping @MainActor () -> Bool) {
        current?.close()
        guard !granted() else { return }
        let panel = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = title
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        let view = NSHostingView(rootView: AccessDragCard(app: app))
        panel.contentView = view
        panel.setContentSize(view.fittingSize)
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            // Слева от списка переключателей. За заголовок можно сдвинуть подсказку.
            panel.setFrameTopLeftPoint(NSPoint(x: area.minX + 12, y: area.maxY - 12))
        }
        current = panel
        panel.orderFrontRegardless()
        Task { @MainActor [weak panel] in
            while let panel, current === panel, panel.isVisible {
                try? await Task.sleep(for: .seconds(1))
                guard current === panel, panel.isVisible else { break }
                if granted() { panel.close() }
            }
            if current === panel { current = nil }
        }
    }
}

private struct AccessDragCard: View {
    let app: URL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localizedUI("Включи утилиту в списке. Если её там нет, перетащи значок в список."))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    .resizable().frame(width: 32, height: 32)
                Text(verbatim: FileManager.default.displayName(atPath: app.path)).font(.headline).lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
            .onDrag { NSItemProvider(object: app as NSURL) }
            .help(app.path)
            Button(localizedUI("Показать в Finder")) {
                NSWorkspace.shared.activateFileViewerSelecting([app])
            }
        }
        .padding(14).frame(width: 252)
    }
}
