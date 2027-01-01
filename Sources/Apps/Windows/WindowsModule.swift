import ApplicationServices
import Carbon.HIToolbox
import Combine
import SwiftUI

@MainActor
final class WindowsModule: SatelliteModule, WindowsModel {
    let module = Module.windows
    @Published private(set) var snapshot = WindowsState()
    private var running = false
    private var suspendedUntil: Date?
    private var timer: Timer?
    private let engine = WindowEngine()
    private let buttons = WindowButtons()
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private let key = "Windows.Settings.1"

    func start() {
        stop()
        running = true
        snapshot.extendedLayout = true
        snapshot.supportsTodoMenu = true
        snapshot.supportsProfiles = true
        if let data = Kit.defaults.data(forKey: key),
           var saved = try? JSONDecoder().decode(WindowsSettings.self, from: data), saved.valid {
            if !Kit.defaults.bool(forKey: "Windows.RectangleKeys.1") {
                saved.migrateMonitorKeys()
                Kit.defaults.set(LinkWire.encoded(saved), forKey: key)
                Kit.defaults.set(true, forKey: "Windows.RectangleKeys.1")
            }
            snapshot.settings = saved
        } else if Kit.defaults.data(forKey: key) == nil {
            // Старые профили без repeatMode сохраняют прежнюю семантику repeatSizes.
            snapshot.settings.repetition = .adjacentOrSizes
        }
        #if !KIT_TEST_DEFAULTS
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), windowsPressed, 1, &spec,
                            Unmanaged.passUnretained(self).toOpaque(), &handler)
        engine.report = { [weak self] in self?.snapshot.message = $0 }
        engine.appChanged = { [weak self] in self?.registerKeys() }
        engine.pin = { [weak self] app, right in
            guard let self else { return }
            var settings = self.snapshot.settings
            settings.todoApp = app
            settings.todoRight = right
            settings.todoPaused = false
            self.send(.configure(settings))
        }
        engine.trackApps()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
        #endif
    }

    func stop() {
        running = false
        timer?.invalidate(); timer = nil
        unregister()
        if let handler { RemoveEventHandler(handler); self.handler = nil }
        engine.stop()
        suspendedUntil = nil
        snapshot.trusted = false
    }

    private func refresh() {
        #if !KIT_TEST_DEFAULTS
        guard running else { return }
        let trusted = AXIsProcessTrusted()
        let expired = suspendedUntil.map { $0 <= Date() } ?? false
        if expired { suspendedUntil = nil }
        if snapshot.trusted != trusted || expired {
            snapshot.trusted = trusted
            register()
        }
        #endif
    }

    private func unregister() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        buttons.stop()
    }

    private func register() {
        engine.configure(snapshot.settings, enabled: running && snapshot.trusted)
        registerKeys()
    }

    private func registerKeys() {
        unregister()
        #if !KIT_TEST_DEFAULTS
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let keys = snapshot.settings.activeKeys(for: app)
        let profile = app.flatMap { snapshot.settings.profiles?[$0] != nil ? $0 : nil } ?? ""
        guard running, suspendedUntil == nil, snapshot.trusted else { return }
        var conflicts: [String] = []
        let mouse = keys.filter { $0.value.isMouse }
        if !buttons.install(mouse, perform: { [weak self] in self?.execute($0, shortcut: true) }) {
            conflicts.append(contentsOf: mouse.keys)
        }
        for (index, item) in WindowCommand.all.enumerated() {
            guard let hot = keys[item.id], !hot.isMouse else { continue }
            let id = EventHotKeyID(signature: 0x5554574E, id: UInt32(index))
            var ref: EventHotKeyRef?
            if handler != nil, RegisterEventHotKey(hot.key, hot.flags, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            } else { conflicts.append(item.id) }
        }
        snapshot.conflicts = conflicts
        if snapshot.profileConflicts == nil { snapshot.profileConflicts = [:] }
        snapshot.profileConflicts?[profile] = conflicts.isEmpty ? nil : conflicts
        #endif
    }

    func execute(_ id: String, shortcut: Bool) {
        #if !KIT_TEST_DEFAULTS
        guard running, snapshot.trusted, snapshot.settings.acceptsCommand(id) else { return }
        switch id {
        case "todoPause", "todoResume":
            var settings = snapshot.settings
            settings.todoPaused = id == "todoPause"
            send(.configure(settings))
        case "todoRefresh":
            engine.refreshSidebar()
        default:
            engine.execute(id, shortcut: shortcut)
        }
        #endif
    }

    func send(_ action: WindowsAction) {
        switch action {
        case .configure(var settings):
            settings.keepLayoutOptions(from: snapshot.settings)
            guard settings.valid else { snapshot.message = "Проверь настройки и сочетания"; return }
            snapshot.profileConflicts = snapshot.profileConflicts?.filter { id, _ in
                if id.isEmpty { return settings.keys == snapshot.settings.keys }
                return settings.profiles?[id] != nil && settings.profiles?[id] == snapshot.settings.profiles?[id]
                    && !settings.ignored.contains(id)
            }
            snapshot.settings = settings
            snapshot.message = nil
            Kit.defaults.set(LinkWire.encoded(settings), forKey: key)
            Kit.defaults.set(true, forKey: "Windows.RectangleKeys.1")
            register()
        case .access:
            #if !KIT_TEST_DEFAULTS
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
            Kit.openAccessSettings(.accessibility) { AXIsProcessTrusted() }
            #endif
        case .suspend(let pause):
            suspendedUntil = pause ? Date().addingTimeInterval(60) : nil
            register()
        case .execute(let id):
            // Ответ XPC не ждёт, пока приложения обработают изменение размера всех своих окон.
            DispatchQueue.main.async { [weak self] in self?.execute(id, shortcut: false) }
        }
    }

    var attention: Bool { !snapshot.trusted || !snapshot.conflicts.isEmpty }
    func statusLine(passiveReason: String?) -> String {
        if let passiveReason { return passiveReason }
        if !snapshot.trusted { return "Нужен Универсальный доступ" }
        if !snapshot.conflicts.isEmpty { return "Занято сочетаний — \(snapshot.conflicts.count)" }
        return snapshot.settings.snap ? "Привязка к краям включена" : "Сочетаний — \(snapshot.settings.keys.count)"
    }

    var setupSteps: [LinkSetupStep] {
        [LinkSetupStep(id: "windows.ax", title: "Универсальный доступ", why: "Чтобы менять положение и размер окон",
                       icon: "lock.shield.fill", done: snapshot.trusted)]
    }
    func performSetupStep(_ id: String) -> String? { send(.access); return nil }
    var quickActions: [LinkQuickAction] {
        guard snapshot.trusted else { return [] }
        return snapshot.settings.statusCommands.compactMap { id in
            let title: String
            switch id {
            case "todoPause": title = "Приостановить закрепление"
            case "todoResume": title = "Возобновить закрепление"
            case "todoRefresh": title = "Обновить положение панели"
            default:
                guard let command = WindowCommand.byID[id] else { return nil }
                title = command.title
            }
            return LinkQuickAction(title: title, action: LinkWire.encoded(WindowsAction.execute(id)))
        }
    }
    func state() -> Data { LinkWire.encoded(snapshot) }
    func handle(_ action: Data) -> Data {
        LinkWire.handle(action, as: WindowsAction.self, limit: 65536, state: { snapshot }) { action in
            if case .configure(let settings) = action, !settings.valid { return "Некорректные настройки" }
            if case .execute(let id) = action, !running || !snapshot.trusted || !snapshot.settings.acceptsCommand(id) {
                return "Команда недоступна"
            }
            send(action)
            return nil
        }
    }
    var changes: AnyPublisher<Void, Never> { objectWillChange.map { _ in }.eraseToAnyPublisher() }
    func windowRoot() -> AnyView { AnyView(WindowsView(model: self)) }
    var windowSize: CGSize { CGSize(width: 610, height: 660) }
}

private func windowsPressed(_ next: EventHandlerCallRef?, _ event: EventRef?, _ data: UnsafeMutableRawPointer?) -> OSStatus {
    var hot = EventHotKeyID()
    guard let data, GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                      nil, MemoryLayout<EventHotKeyID>.size, nil, &hot) == noErr,
          hot.signature == 0x5554574E, Int(hot.id) < WindowCommand.all.count else { return OSStatus(eventNotHandledErr) }
    let id = WindowCommand.all[Int(hot.id)].id
    MainActor.assumeIsolated { Unmanaged<WindowsModule>.fromOpaque(data).takeUnretainedValue().execute(id, shortcut: true) }
    return noErr
}
