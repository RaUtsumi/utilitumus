import Foundation

@main
struct PowerCheck {
    @MainActor static func main() async throws {
        let fixture: [String: Any] = [
            "CurrentCapacity": 20, "MaxCapacity": 100, "AppleRawCurrentCapacity": 1600,
            "AppleRawMaxCapacity": 8000, "DesignCapacity": 10000, "CycleCount": 220,
            "Voltage": 12000, "InstantAmperage": UInt64.max - 999, "Temperature": 3150,
            "AvgTimeToEmpty": 14, "BatteryData": ["LifetimeData": ["AverageTemperature": 230]]
        ]
        var device = BatteryReader.parse(fixture, id: "mac", name: "Mac")
        let sample = device.sample
        precondition(sample.level == 20 && sample.health == 80 && sample.watts == -12)
        precondition(sample.temperature == 31.5 && sample.cycles == 220 && device.minutes == 14)
        precondition(device.lifetime["Средняя температура"] == "23 °C")
        precondition(BatteryMenu.level.title(device) == "20%")
        let alerts = BatteryAlerts(low: 20, high: 80, time: 15)
        precondition(alerts.active(device).count == 2)
        device.plugged = true
        precondition(alerts.active(device).isEmpty)
        device.sample.level = 80
        precondition(alerts.active(device).count == 1)
        precondition(!BatteryAlerts(low: 80, high: 40).valid)
        let empty = BatteryReader.parse(["MaxCapacity": 100, "AvgTimeToEmpty": 65535], id: "mac", name: "Mac")
        precondition(empty.sample.full == nil && empty.sample.health == nil && empty.minutes == nil)
        let ios = BatteryReader.parse(["BatteryCurrentCapacity": 43, "BatteryIsCharging": true], id: "phone", name: "Phone")
        precondition(ios.sample.level == 43 && ios.charging && ios.plugged && ios.sample.health == nil)
        var log = BatteryLog(name: "Test")
        precondition(log.add(sample, manual: false))
        precondition(!log.add(sample, manual: false))
        precondition(log.add(sample, manual: true))
        precondition(log.samples.count == 1 && log.samples[0].manual)
        precondition(!log.add(sample, manual: true))
        var next = sample
        next.date.addTimeInterval(120)
        precondition(!log.add(next, manual: false))
        precondition(log.add(next, manual: true))
        for hour in 1...240 {
            next.date = sample.date.addingTimeInterval(Double(hour) * 3600)
            precondition(log.add(next, manual: false))
        }
        precondition(log.samples.contains(where: \.manual) && log.samples.count < 180)
        precondition(BatteryMetric.csv([sample]).contains("-12.0"))
        if let mac = BatteryReader.mac() {
            print("Mac · \(mac.chargeText), \(mac.values["Полная ёмкость"] ?? "—"), \(mac.values["Мощность батареи"] ?? "—"), \(mac.lifetime.count) lifetime, SSD \(mac.details["Записано на SSD с запуска"] ?? "—")")
        }
        let module = PowerModule()
        module.start()
        defer { module.stop() }
        func reply(_ data: Data) throws -> LinkReply<BatteryState> {
            try JSONDecoder().decode(LinkReply<BatteryState>.self, from: module.handle(data))
        }
        let bad = try reply(Data(#"{"refresh":{},"extra":1}"#.utf8))
        precondition(bad.error != nil)
        let changed = try reply(LinkWire.encoded(BatteryAction.menu(.temperature)))
        precondition(changed.error == nil && changed.state.settings.menu == .temperature)
        try await Task.sleep(for: .milliseconds(500))
        let state = try JSONDecoder().decode(BatteryState.self, from: module.state())
        precondition(state.scanned)
        module.stop()
        precondition(module.menuReading.isEmpty && module.menuDetails == nil)
        module.start()
        let saved = try JSONDecoder().decode(BatteryState.self, from: module.state())
        precondition(saved.settings.menu == .temperature && saved.history == state.history)
        print("Battery: OK")
    }
}
