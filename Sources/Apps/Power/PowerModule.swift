import SwiftUI
import Combine
import UserNotifications

@MainActor
final class PowerModule: SatelliteModule, ObservableObject {
    let module = Module.power
    @Published private var snapshot = BatteryState()
    private var calibration: BatteryCalibration
    private let readMac: @Sendable () -> BatteryDevice?

    private var timer: Timer?
    private var running = false
    private var generation = UUID()
    private var scanning = false
    private var reading = false
    private var lastMobile = Date.distantPast
    private var activeAlerts = [String: Set<String>]()
    private let settingsKey = "Power.Settings"
    private let historyKey = "Power.History"

    init(control: BatteryDischargeControl? = nil,
         readMac: @escaping @Sendable () -> BatteryDevice? = { BatteryReader.mac() }) {
        self.calibration = BatteryCalibration(control: control)
        self.readMac = readMac
    }

    func start() {
        guard !running else { return }
        running = true
        let decoder = PropertyListDecoder()
        snapshot = BatteryState()
        snapshot.calibration = calibration.phase
        if let data = Kit.defaults.data(forKey: settingsKey),
           let settings = try? decoder.decode(BatterySettings.self, from: data) { snapshot.settings = settings }
        if let data = Kit.defaults.data(forKey: historyKey),
           let history = try? decoder.decode([String: BatteryLog].self, from: data) { snapshot.history = history }
        screenOpen(false)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        calibration.cancel()
        running = false
        generation = UUID()
        reading = false
        scanning = false
        lastMobile = .distantPast
        activeAlerts.removeAll()
        snapshot = BatteryState()
    }

    func screenOpen(_ open: Bool) {
        timer?.invalidate()
        guard running else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: open ? 5 : 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh(force: Bool = false) {
        guard running else { return }
        let ticket = generation
        if !reading {
            reading = true
            Task {
                let mac = await Task.detached(priority: .utility) { [readMac] in readMac() }.value
                guard ticket == generation else { return }
                reading = false
                calibration.observe(mac, now: Date())
                snapshot.calibration = calibration.phase
                snapshot.scanned = true
                snapshot.devices.removeAll { $0.id == "mac" }
                if let mac {
                    snapshot.devices.insert(mac, at: 0)
                    record(mac)
                }
            }
        }
        guard snapshot.settings.mobile, !scanning, force || Date().timeIntervalSince(lastMobile) >= 60 else { return }
        scanning = true
        lastMobile = Date()
        snapshot.mobileStatus = "Поиск устройств…"
        Task {
            let devices = await Task.detached(priority: .utility) { BatteryMobile.scan() }.value
            guard ticket == generation else { return }
            scanning = false
            guard snapshot.settings.mobile else { return }
            snapshot.devices.removeAll { $0.id != "mac" }
            guard let devices else {
                snapshot.mobileStatus = "Служба MobileDevice не ответила. Разблокируй устройство и повтори поиск."
                return
            }
            snapshot.mobileStatus = devices.isEmpty ? "Устройства не найдены. Проверь подключение и доверие в Finder." : ""
            snapshot.devices += devices.sorted { $0.name < $1.name }
            for device in devices { record(device) }
        }
    }

    private func record(_ device: BatteryDevice, manual: Bool = false) {
        if (snapshot.settings.automatic || manual) && device.sample.level != nil {
            var log = snapshot.history[device.id] ?? BatteryLog(name: device.name)
            log.name = device.name
            if log.add(device.sample, manual: manual) {
                snapshot.history[device.id] = log
                persistHistory()
            }
        }
        let alerts = snapshot.settings.alerts[device.id]?.active(device) ?? []
        let triggered = alerts.subtracting(activeAlerts[device.id] ?? [])
        activeAlerts[device.id] = alerts
        #if !KIT_TEST_DEFAULTS
        guard !triggered.isEmpty else { return }
        let content = UNMutableNotificationContent()
        content.title = device.name
        content.body = triggered.sorted().joined(separator: " · ")
        content.sound = .default
        UNUserNotificationCenter.current().add(.init(identifier: "power." + device.id, content: content, trigger: nil))
        #endif
    }

    private func persistHistory() {
        if let data = try? PropertyListEncoder().encode(snapshot.history) { Kit.defaults.set(data, forKey: historyKey) }
    }

    private func perform(_ action: BatteryAction) -> String? {
        guard running else { return "Батарея выключена" }
        snapshot.notice = nil
        switch action {
        case .startCalibration:
            let error = calibration.start(snapshot.devices.first { $0.id == "mac" }, now: Date())
            snapshot.calibration = calibration.phase
            return error
        case .stopCalibration:
            calibration.cancel()
            snapshot.calibration = calibration.phase
            return nil
        case .refresh: refresh(force: true)
        case .save(let id):
            guard let device = snapshot.devices.first(where: { $0.id == id }), device.sample.level != nil else { return "Нет показаний" }
            record(device, manual: true)
            snapshot.notice = "Замер сохранён в истории"
        case .clear(let id):
            snapshot.history.removeValue(forKey: id)
            persistHistory()
        case .mobile(let enabled):
            snapshot.settings.mobile = enabled
            if enabled { refresh(force: true) }
            else {
                snapshot.devices.removeAll { $0.id != "mac" }
                snapshot.mobileStatus = ""
            }
        case .automatic(let on): snapshot.settings.automatic = on
        case .menu(let option): snapshot.settings.menu = option
        case .alerts(let id, let alerts):
            guard alerts.valid, let device = snapshot.devices.first(where: { $0.id == id }) else { return "Проверь устройство и границы заряда" }
            snapshot.settings.alerts[id] = alerts
            activeAlerts[id] = alerts.active(device)
            #if !KIT_TEST_DEFAULTS
            if alerts != BatteryAlerts() {
                let ticket = generation
                Task {
                    let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                    if ticket == generation && granted != true { snapshot.notice = "Разреши уведомления для «Батареи» в настройках macOS." }
                }
            }
            #endif
        }
        if let data = try? PropertyListEncoder().encode(snapshot.settings) { Kit.defaults.set(data, forKey: settingsKey) }
        return nil
    }

    func statusLine(passiveReason: String?) -> String { running ? "Следит за зарядом" : passiveReason ?? "Выключена" }
    var menuReading: String { snapshot.devices.first.map(snapshot.settings.menu.title) ?? "" }
    var menuDetails: String? {
        guard !snapshot.devices.isEmpty else { return nil }
        return snapshot.devices.map { "\($0.name) · \($0.chargeText) · \($0.source)" }.joined(separator: "\n")
    }
    var quickActions: [LinkQuickAction] {
        [.init(title: "Обновить показания", icon: "arrow.clockwise", action: LinkWire.encoded(BatteryAction.refresh))]
    }
    func state() -> Data { LinkWire.encoded(snapshot) }
    func handle(_ action: Data) -> Data {
        LinkWire.handle(action, as: BatteryAction.self, limit: 512, state: { snapshot }, perform: perform)
    }
    var changes: AnyPublisher<Void, Never> { objectWillChange.eraseToAnyPublisher() }
    var windowSize: CGSize { CGSize(width: 660, height: 740) }
    func windowRoot() -> AnyView { AnyView(BatteryRoot(module: self)) }

    private struct BatteryRoot: View {
        @ObservedObject var module: PowerModule
        var body: some View {
            BatteryView(state: module.snapshot) { action in
                if let error = module.perform(action) { module.snapshot.notice = error }
            }
        }
    }
}
