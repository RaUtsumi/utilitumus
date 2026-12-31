import Foundation

@main
struct PowerCheck {
    private final class SimulatedAdapter: BatteryDischargeControl {
        var deadlines = [Date]()
        var restores = 0
        var canDischarge = true
        var canRestore = true
        func discharge(until deadline: Date, floor: Int) -> Bool {
            precondition(floor == 20)
            deadlines.append(deadline)
            return canDischarge
        }
        func restore() -> Bool {
            restores += 1
            return canRestore
        }
    }

    private static func checkCalibration() {
        let origin = Date(timeIntervalSince1970: 1000)
        func at(_ seconds: Double) -> Date { origin.addingTimeInterval(seconds) }
        func reading(_ seconds: Double, _ level: Int, _ amps: Double = -1) -> BatteryDevice {
            BatteryDevice(id: "mac", name: "Mac",
                          sample: BatterySample(date: at(seconds), level: level, temperature: 31, amps: amps),
                          source: "", charging: amps > 0, plugged: true)
        }
        let adapter = SimulatedAdapter()
        var cycle = BatteryCalibration(control: adapter)
        let initial = reading(0, 55, 1)
        var mobile = initial
        mobile.id = "iphone"
        var disconnected = initial
        disconnected.plugged = false
        var hot = initial
        hot.sample.temperature = 45
        for bad in [mobile, disconnected, hot, reading(0, 20), reading(-66, 80), reading(1, 80)] {
            precondition(cycle.start(bad, now: origin) != nil)
        }
        precondition(adapter.deadlines.isEmpty)
        precondition(cycle.start(initial, now: origin) == nil)
        precondition(cycle.start(initial, now: origin) != nil)
        cycle.observe(reading(60, 21), now: at(60))
        precondition(adapter.deadlines == [at(90), at(150)])
        cycle.observe(reading(120, 20), now: at(120))
        precondition(cycle.phase == .waitingForCharge && adapter.restores == 1)
        cycle.observe(reading(125, 20, 0), now: at(125))
        precondition(cycle.phase == .waitingForCharge)
        cycle.observe(reading(130, 21, 1), now: at(130))
        precondition(cycle.phase == .charging && adapter.deadlines.count == 2)
        cycle.observe(initial, now: origin)
        precondition(adapter.deadlines.count == 2)

        disconnected.sample.date = at(5)
        hot.sample.date = at(5)
        for bad in [nil, disconnected, hot, reading(5, 50, 0), reading(5, 50, 1), initial, reading(90, 40)] {
            let before = adapter.restores
            precondition(cycle.start(initial, now: origin) == nil)
            cycle.observe(bad, now: bad?.sample.date ?? at(5))
            precondition(cycle.phase == .stopped && adapter.restores == before + 1)
        }
        precondition(cycle.start(initial, now: origin) == nil)
        cycle.observe(reading(10, 19), now: at(10))
        cycle.observe(reading(310, 19, 0), now: at(310))
        precondition(cycle.phase == .unconfirmed)
        precondition(cycle.start(initial, now: origin) == nil)
        adapter.canRestore = false
        cycle.cancel()
        precondition(cycle.phase == .restoreFailed && cycle.start(initial, now: origin) != nil)
        adapter.canRestore = true
        cycle.observe(nil, now: at(10))
        precondition(cycle.phase == .stopped)
        adapter.canDischarge = false
        precondition(cycle.start(initial, now: origin) != nil && cycle.phase == .stopped)
    }

    @MainActor static func main() async throws {
        checkCalibration()
        let legacy = try JSONDecoder().decode(BatteryState.self, from: Data(#"{"devices":[],"history":{},"settings":{"mobile":false,"automatic":true,"menu":"Заряд","alerts":{}},"mobileStatus":"","scanned":false}"#.utf8))
        precondition(legacy.calibration == nil)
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
        let denied = try reply(LinkWire.encoded(BatteryAction.startCalibration))
        precondition(denied.error != nil && denied.state.calibration == .unavailable)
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
        module.stop()
        let adapter = SimulatedAdapter()
        let simulated = PowerModule(control: adapter) {
            BatteryDevice(id: "mac", name: "Mac", sample: BatterySample(level: 65, temperature: 30, amps: 1),
                          source: "", charging: true, plugged: true)
        }
        simulated.start() // Старт со скрытым экраном.
        for _ in 0..<100 {
            if try JSONDecoder().decode(BatteryState.self, from: simulated.state()).scanned { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let started = try JSONDecoder().decode(LinkReply<BatteryState>.self,
                                              from: simulated.handle(LinkWire.encoded(BatteryAction.startCalibration)))
        precondition(started.error == nil && started.state.calibration == .discharging)
        simulated.stop()
        precondition(adapter.restores == 1)
        print("Battery: OK")
    }
}
