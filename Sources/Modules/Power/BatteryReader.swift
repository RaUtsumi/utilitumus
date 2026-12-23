import Foundation
import IOKit
import IOKit.ps

enum BatteryReader {
    typealias Properties = [String: Any]

    static func entries(_ service: String) -> [Properties] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(service), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result = [Properties]()
        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            defer { IOObjectRelease(entry) }
            var properties: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(entry, &properties, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let values = properties?.takeRetainedValue() as? Properties {
                if service == "IOBlockStorageDriver" {
                    var parent: io_registry_entry_t = 0
                    guard IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent) == KERN_SUCCESS else { continue }
                    defer { IOObjectRelease(parent) }
                    func property(_ key: String) -> Properties? {
                        IORegistryEntryCreateCFProperty(parent, key as CFString, nil, 0)?.takeRetainedValue() as? Properties
                    }
                    guard property("Protocol Characteristics")?["Physical Interconnect Location"] as? String == "Internal",
                          property("Device Characteristics")?["Medium Type"] as? String == "Solid State" else { continue }
                }
                result.append(values)
            }
        }
        return result
    }

    static func mac() -> BatteryDevice? {
        guard let data = entries("AppleSmartBattery").first, data["BatteryInstalled"] as? Bool != false else { return nil }
        var device = parse(data, id: "mac", name: "Этот Mac")
        device.details["Система"] = ProcessInfo.processInfo.operatingSystemVersionString
        if let model = entries("IOPlatformExpertDevice").first?["model"] as? Data {
            device.details["Модель Mac"] = String(decoding: model.prefix { $0 != 0 }, as: UTF8.self)
        }
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] {
            for item in sources {
                guard let values = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? Properties,
                      values["Type"] as? String == "InternalBattery" else { continue }
                device.details["Состояние macOS"] = values["BatteryHealth"] as? String
            }
        }
        for disk in entries("IOBlockStorageDriver") {
            guard let stats = disk["Statistics"] as? Properties else { continue }
            for (key, label) in [("Bytes (Read)", "Прочитано с SSD"), ("Bytes (Write)", "Записано на SSD")] {
                if let bytes = stats[key] as? NSNumber {
                    device.details[label + " с запуска"] = ByteCountFormatter.string(fromByteCount: bytes.int64Value, countStyle: .decimal)
                }
            }
        }
        return device
    }

    static func parse(_ data: Properties, id: String, name: String) -> BatteryDevice {
        let extra = data["BatteryData"] as? Properties ?? [:]
        func number(_ key: String) -> Int? {
            guard let n = (data[key] ?? extra[key]) as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
                  !CFNumberIsFloatType(n) else { return nil }
            return Int(truncatingIfNeeded: n.uint64Value)
        }
        func capacity(_ key: String) -> Int? { number(key).flatMap { (101...100000).contains($0) ? $0 : nil } }
        let design = capacity("DesignCapacity")
        let full = capacity("AppleRawMaxCapacity") ?? capacity("NominalChargeCapacity") ?? capacity("MaxCapacity")
        let raw = number("AppleRawCurrentCapacity") ?? (capacity("MaxCapacity") != nil ? number("CurrentCapacity") : nil)
        let current = raw.flatMap { (0...100000).contains($0) ? $0 : nil }
        var level = number("BatteryCurrentCapacity")
        if level == nil, number("MaxCapacity") == 100 { level = number("CurrentCapacity") }
        if let value = level, !(0...100).contains(value) { level = nil }
        if level == nil, let current, let full { level = Int((100 * Double(current) / Double(full)).rounded()) }
        let milliamps = (number("InstantAmperage") ?? number("Amperage")).flatMap { (-30000...30000).contains($0) ? $0 : nil }
        let sample = BatterySample(level: level.map { min(100, max(0, $0)) }, current: current, full: full, design: design,
                                   cycles: number("CycleCount").flatMap { $0 >= 0 ? $0 : nil },
                                   temperature: number("Temperature").flatMap { (-6000...12000).contains($0) ? Double($0) / 100 : nil },
                                   volts: number("Voltage").flatMap { (1...60000).contains($0) ? Double($0) / 1000 : nil }, amps: milliamps.map { Double($0) / 1000 })
        let charging = (data["IsCharging"] ?? data["BatteryIsCharging"]) as? Bool == true
        let plugged = charging || data["ExternalConnected"] as? Bool == true
        let source = charging ? "Заряжается" : plugged ? "От сети" : "От батареи"
        var device = BatteryDevice(id: id, name: name, sample: sample, source: source, charging: charging, plugged: plugged)
        if charging || !plugged, let mins = number(charging ? "AvgTimeToFull" : "AvgTimeToEmpty"), (1..<65535).contains(mins) {
            device.minutes = mins
        }
        if let nominal = capacity("NominalChargeCapacity"), let design {
            device.details["Номинальная ёмкость"] = String(format: "%d мА·ч · %.1f%%", nominal, Double(nominal) * 100 / Double(design))
        }
        device.details["Производитель"] = data["Manufacturer"] as? String
        device.details["Контроллер"] = data["DeviceName"] as? String
        device.details["Серийный номер батареи"] = data["BatterySerialNumber"] as? String ?? data["Serial"] as? String
        device.details["Ресурс циклов"] = number("DesignCycleCount9C").map(String.init)
        if let date = number("ManufactureDate"), date > 0 && date <= 65535 {
            let parts = DateComponents(year: 1980 + (date >> 9), month: (date >> 5) & 15, day: date & 31)
            let calendar = Calendar(identifier: .gregorian)
            if parts.isValidDate(in: calendar), let made = calendar.date(from: parts) {
                device.details["Дата производства"] = made.formatted(date: .abbreviated, time: .omitted)
            }
        }
        if let cells = extra["CellVoltage"] as? [NSNumber] {
            device.details["Напряжение ячеек"] = cells.map { String(format: "%.3f", $0.doubleValue / 1000) }.joined(separator: " · ") + " В"
        }
        if let adapter = data["AdapterDetails"] as? Properties, let watts = adapter["Watts"] as? NSNumber {
            device.details["Адаптер"] = "\(watts) Вт"
        }
        if let life = extra["LifetimeData"] as? Properties {
            func value(_ key: String, _ label: String, _ unit: String, _ divisor: Double = 1) {
                guard let value = life[key] as? NSNumber else { return }
                device.lifetime[label] = (value.doubleValue / divisor).formatted() + " " + unit
            }
            value("AverageTemperature", "Средняя температура", "°C", 10)
            value("MaximumTemperature", "Максимальная температура", "°C")
            value("MinimumTemperature", "Минимальная температура", "°C")
            value("MaximumPackVoltage", "Максимальное напряжение", "В", 1000)
            value("MinimumPackVoltage", "Минимальное напряжение", "В", 1000)
            value("MaximumChargeCurrent", "Пиковый ток зарядки", "А", 1000)
            value("MaximumDischargeCurrent", "Пиковый ток разрядки", "А", 1000)
            value("TotalOperatingTime", "Время работы", "ч")
        }
        return device
    }
}
