import Foundation

struct BatterySample: Codable, Equatable, Sendable, Identifiable {
    var date = Date()
    var id: Date { date }
    var level: Int?
    var current: Int?
    var full: Int?
    var design: Int?
    var cycles: Int?
    var temperature: Double?
    var volts: Double?
    var amps: Double?
    var watts: Double? { guard let volts, let amps else { return nil }; return volts * amps }
    var health: Double? {
        guard let full, let design, design > 0 else { return nil }
        return 100 * Double(full) / Double(design)
    }
    var manual = false
    var day = false
    var alsoAutomatic: Bool?
}

struct BatteryDevice: Codable, Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var sample: BatterySample
    var source: String
    var charging = false
    var plugged = false
    var minutes: Int?
    var details = [String: String]()
    var lifetime = [String: String]()
    var timeText: String {
        guard let minutes else { return "—" }
        return localizedFormat("%@ ч %@ мин", String(minutes / 60), String(minutes % 60))
    }
    var displayName: String { id == "mac" && name == "Этот Mac" ? localizedUI(name) : name }

    // Older snapshots carry preformatted units. Keep the original wire keys and device data.
    private static func displayReading(_ key: String, _ value: String) -> String {
        let unit: String
        switch key {
        case "Адаптер": unit = " Вт"
        case "Напряжение ячеек", "Максимальное напряжение", "Минимальное напряжение": unit = " В"
        case "Пиковый ток зарядки", "Пиковый ток разрядки": unit = " А"
        case "Время работы": unit = " ч"
        case "Номинальная ёмкость": unit = " мА·ч"
        default: return value
        }
        return value.replacingOccurrences(of: unit, with: localizedUI(unit))
    }

    var lifetimeReadings: [String: String] {
        Dictionary(uniqueKeysWithValues: lifetime.map { ($0.key, Self.displayReading($0.key, $0.value)) })
    }

    var menuLine: String { "\(displayName) · \(chargeText) · \(localizedUI(source))" }
    var chargeText: String { sample.level.map { "\($0)%" } ?? "—" }
    var values: [String: String] {
        var rows = Dictionary(uniqueKeysWithValues: details.map { ($0.key, Self.displayReading($0.key, $0.value)) })
        rows["Заряд"] = chargeText
        rows["Питание"] = localizedUI(source)
        if minutes != nil { rows[charging ? "До полной зарядки" : "До разрядки"] = timeText }
        rows["Полных циклов"] = sample.cycles.map(String.init)
        rows["Текущий заряд"] = sample.current.map { localizedFormat("%@ мА·ч", String($0)) }
        rows["Полная ёмкость"] = sample.full.map { localizedFormat("%@ мА·ч", String($0)) }
        rows["Проектная ёмкость"] = sample.design.map { localizedFormat("%@ мА·ч", String($0)) }
        rows["Остаточная ёмкость"] = sample.health.map { String(format: "%.1f%%", $0) }
        rows["Температура"] = sample.temperature.map { String(format: "%.1f °C", $0) }
        rows["Напряжение"] = sample.volts.map { String(format: localizedUI("%.3f В"), $0) }
        rows["Ток"] = sample.amps.map { String(format: localizedUI("%+.3f А"), $0) }
        rows["Мощность батареи"] = sample.watts.map { String(format: "%+.1f", $0) + localizedUI(" Вт") }
        return rows
    }
}

enum BatteryMenu: String, Codable, Sendable, CaseIterable {
    case level = "Заряд", time = "Остаток времени", power = "Мощность", temperature = "Температура", health = "Ёмкость", none = "Только значок"
    func title(_ device: BatteryDevice) -> String {
        switch self {
        case .level: return device.chargeText
        case .time: return device.timeText
        case .power: return device.sample.watts.map { String(format: "%+.1f", $0) + localizedUI(" Вт") } ?? "—"
        case .temperature: return device.sample.temperature.map { String(format: "%.1f°", $0) } ?? "—"
        case .health: return device.sample.health.map { String(format: "%.1f%%", $0) } ?? "—"
        case .none: return ""
        }
    }
}

struct BatteryAlerts: Codable, Equatable, Sendable {
    var low = 0
    var high = 0
    var time = 0
    var valid: Bool { (0...100).contains(low) && (0...100).contains(high) && (0...180).contains(time) && (high == 0 || high > low) }
    func active(_ device: BatteryDevice) -> Set<String> {
        var alerts = Set<String>()
        if let level = device.sample.level {
            if low > 0 && !device.plugged && level <= low { alerts.insert(localizedFormat("Заряд снизился до %@% или ниже", String(low))) }
            if high > 0 && device.plugged && level >= high { alerts.insert(localizedFormat("Заряд достиг %@%", String(high))) }
        }
        if time > 0 && !device.plugged, let minutes = device.minutes, minutes <= time {
            alerts.insert(localizedFormat("Осталось не больше %@ мин", String(time)))
        }
        return alerts
    }
}

struct BatterySettings: Codable, Equatable, Sendable {
    var mobile = false
    var automatic = true
    var menu: BatteryMenu = .level
    var alerts = [String: BatteryAlerts]()
}

struct BatteryLog: Codable, Equatable, Sendable {
    var name: String
    var samples = [BatterySample]()
    mutating func add(_ sample: BatterySample, manual: Bool) -> Bool {
        if let last = samples.last, sample.date == last.date {
            guard manual, !last.manual else { return false }
            samples[samples.count - 1].manual = true
            samples[samples.count - 1].alsoAutomatic = true
            return true
        }
        if !manual, let last = samples.last(where: { !$0.manual || $0.alsoAutomatic == true }), (0..<3600).contains(sample.date.timeIntervalSince(last.date)) { return false }
        var next = sample
        next.manual = manual
        next.day = samples.last.map { !Calendar.current.isDate($0.date, inSameDayAs: sample.date) } ?? true
        samples.append(next)
        let cutoff = sample.date.addingTimeInterval(-7 * 86400)
        samples.removeAll { !$0.manual && !$0.day && $0.date < cutoff }
        if samples.count > 1200 { samples.removeFirst(samples.count - 1200) }
        return true
    }
}

enum BatteryCalibrationPhase: String, Codable, Sendable {
    case unavailable, ready, discharging, waitingForCharge, charging, stopped, restoreFailed, unconfirmed
    static let floor = 20

    var active: Bool { self == .discharging || self == .waitingForCharge || self == .restoreFailed }
    var message: String {
        switch self {
        case .unavailable: return "В этой версии нет управления разрядом Mac при подключённом адаптере."
        case .ready: return localizedFormat("Один раз разрядить Mac до %@% и вернуть управление зарядкой системе.", String(Self.floor))
        case .discharging: return localizedFormat("Разряд до %@% при подключённом адаптере.", String(Self.floor))
        case .waitingForCharge: return "Разряд выключен. Жду подтверждения зарядки."
        case .charging: return "После разряда зарядка возобновилась."
        case .stopped: return "Цикл остановлен. Управление зарядкой возвращено системе."
        case .restoreFailed: return "Не удалось отключить разряд. Проверь питание Mac."
        case .unconfirmed: return "Разряд выключен. Возобновление зарядки не подтверждено."
        }
    }
}

struct BatteryState: Codable, Equatable, Sendable {
    var devices = [BatteryDevice]()
    var history = [String: BatteryLog]()
    var settings = BatterySettings()
    var notice: String?
    var mobileStatus = ""
    var scanned = false
    var calibration: BatteryCalibrationPhase?
}

enum BatteryAction: Codable, Sendable {
    case startCalibration, stopCalibration
    case refresh, save(String), clear(String), automatic(Bool), mobile(Bool), menu(BatteryMenu), alerts(String, BatteryAlerts)
}
