import Foundation

/// Драйвер сам проверяет адаптер, порог и срок даже после сбоя или сна.
/// Откат затрагивает только его изменения. Запрет зарядки не гарантирует разряд.
/// В штатной сборке драйвера нет.
protocol BatteryDischargeControl {
    func discharge(until deadline: Date, floor: Int) -> Bool
    func restore() -> Bool
}

struct BatteryCalibration {
    private let control: BatteryDischargeControl?
    private(set) var phase: BatteryCalibrationPhase
    private var started = Date.distantPast
    private var lastSample = Date.distantPast
    private var deadline = Date.distantPast
    private var restoredAt = Date.distantPast

    init(control: BatteryDischargeControl? = nil) {
        self.control = control
        phase = control == nil ? .unavailable : .ready
    }

    private func safeLevel(_ device: BatteryDevice?, now: Date) -> Int? {
        guard let device, device.id == "mac", device.plugged,
              (0...65).contains(now.timeIntervalSince(device.sample.date)),
              let level = device.sample.level, (0...100).contains(level),
              let temperature = device.sample.temperature, (5...40).contains(temperature) else { return nil }
        return level
    }

    mutating func start(_ device: BatteryDevice?, now: Date) -> String? {
        guard let control else { return BatteryCalibrationPhase.unavailable.message }
        guard !phase.active else { return "Сначала останови текущий цикл." }
        guard let device, let level = safeLevel(device, now: now), level > BatteryCalibrationPhase.floor else {
            return "Проверь питание, заряд и температуру Mac. Обнови показания."
        }
        started = now
        lastSample = device.sample.date
        deadline = now.addingTimeInterval(90)
        phase = .discharging
        guard control.discharge(until: deadline, floor: BatteryCalibrationPhase.floor) else {
            cancel()
            return "Не удалось включить разряд."
        }
        return nil
    }

    mutating func observe(_ device: BatteryDevice?, now: Date) {
        guard phase.active else { return }
        if phase == .restoreFailed { cancel(); return }
        guard let device, let level = safeLevel(device, now: now), device.sample.date > lastSample else {
            cancel()
            return
        }
        lastSample = device.sample.date
        if phase == .waitingForCharge {
            if !(0..<300).contains(now.timeIntervalSince(restoredAt)) {
                phase = .unconfirmed
            } else if device.sample.date > restoredAt, device.charging, let amps = device.sample.amps, amps > 0 {
                phase = .charging
            }
            return
        }
        guard now < deadline, (0..<12 * 3600).contains(now.timeIntervalSince(started)) else {
            cancel()
            return
        }
        if level <= BatteryCalibrationPhase.floor {
            restoredAt = now
            phase = control?.restore() == true ? .waitingForCharge : .restoreFailed
            return
        }
        guard !device.charging, let amps = device.sample.amps, amps < 0 else {
            cancel()
            return
        }
        deadline = now.addingTimeInterval(90)
        if control?.discharge(until: deadline, floor: BatteryCalibrationPhase.floor) != true { cancel() }
    }

    mutating func cancel() {
        guard phase.active else { return }
        if phase == .waitingForCharge { phase = .unconfirmed; return }
        phase = control?.restore() == true ? .stopped : .restoreFailed
    }
}
