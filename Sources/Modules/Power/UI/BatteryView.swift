import SwiftUI
import Charts
import UniformTypeIdentifiers

struct BatteryView: View {
    let state: BatteryState
    let send: (BatteryAction) -> Void
    @Environment(\.dsTint) private var tint
    @State private var tab = "Обзор"
    @State private var selected = "mac"
    @State private var clearID: String?
    @State private var metric = BatteryMetric.health
    @State private var error: String?
    @State private var report = false
    @State private var confirmCalibration = false
    private var names: [String: String] {
        var names = state.history.mapValues(\.name)
        if names["mac"] == "Этот Mac" { names["mac"] = localizedUI("Этот Mac") }
        for device in state.devices { names[device.id] = device.displayName }
        return names
    }
    private var id: String { names[selected] == nil ? state.devices.first?.id ?? names.keys.sorted().first ?? "mac" : selected }
    private var current: BatteryDevice? { state.devices.first { $0.id == id } }

    var body: some View {
        DSPage(module: .power, subtitle: "Состояние аккумуляторов и история замеров",
               primary: DSAction("Обновить", icon: "arrow.clockwise") { send(.refresh) }) {
            DSSegmented(["Обзор", "Датчики", "История", "Настройки"], selection: $tab) { $0 }
            if !names.isEmpty {
                HStack {
                    Picker(localizedUI("Устройство"), selection: Binding(get: { id }, set: { selected = $0 })) {
                        ForEach(names.keys.sorted(), id: \.self) { key in
                            Text((names[key] ?? "") + (state.devices.contains { $0.id == key } ? "" : localizedUI(" · нет связи"))).tag(key)
                        }
                    }.labelsHidden().frame(maxWidth: 260)
                    Spacer()
                    if let device = current {
                        Text(device.sample.date, style: .time).font(DS.rowSubtitle).foregroundStyle(.secondary)
                        DSButton("Сохранить", icon: "plus", small: true) { send(.save(device.id)) }.disabled(device.sample.level == nil)
                        DSButton("Экспорт", icon: "square.and.arrow.up", small: true) { report = true }
                    }
                }
            }
            if let message = error ?? state.notice { Text(localizedUI(message)).font(DS.rowSubtitle) }
            if tab == "История" { history }
            else if tab == "Настройки" { settings }
            else if let device = current {
                if tab == "Обзор" { overview(device) }
                else {
                    rows("Показания", device.values)
                    if !device.lifetime.isEmpty { rows("За срок службы батареи", device.lifetimeReadings) }
                }
            } else {
                DSSection("Устройства") {
                    DSRow(icon: "battery.0percent", title: state.scanned ? "Нет доступной батареи" : "Читаю показания…",
                          subtitle: "Для iPhone и iPad включи поиск в настройках. Прошлые замеры доступны в истории.")
                }
            }
            if !state.mobileStatus.isEmpty { Text(localizedUI(state.mobileStatus)).font(DS.rowSubtitle).foregroundStyle(.secondary) }
        }
        .alert(localizedUI("Удалить все замеры устройства?"), isPresented: Binding(get: { clearID != nil }, set: { if !$0 { clearID = nil } })) {
            Button(localizedUI("Удалить"), role: .destructive) { if let clearID { send(.clear(clearID)) } }
            Button(localizedUI("Отмена"), role: .cancel) {}
        }
        .alert(localizedFormat("Разрядить Mac до %@%?", "\(BatteryCalibrationPhase.floor)"), isPresented: $confirmCalibration) {
            Button(localizedUI("Начать разряд")) { send(.startCalibration) }
            Button(localizedUI("Отмена"), role: .cancel) {}
        } message: {
            Text(localizedUI("Оставь адаптер подключённым. После разряда зарядкой снова будет управлять macOS."))
        }
        .sheet(isPresented: $report) { if let current { BatteryReport(device: current) } }
    }

    @ViewBuilder private func overview(_ device: BatteryDevice) -> some View {
        let sample = device.sample
        DSSection(device.source, trailing: device.minutes == nil ? nil : device.timeText) {
            gauge("Заряд", sample.level.map(Double.init), sample.current, sample.full)
            gauge("От заводской ёмкости", sample.health, sample.full, sample.design)
        }
        DSSection("Сейчас") {
            DSRow(icon: "arrow.triangle.2.circlepath", title: "Полных циклов") {
                Text(sample.cycles.map(String.init) ?? "—")
            }
            DSRow(icon: "thermometer.medium", title: "Температура") { Text(device.values["Температура"] ?? "—") }
            DSRow(icon: "bolt.fill", title: "Мощность батареи", subtitle: "Плюс при зарядке, минус при разрядке") {
                Text(device.values["Мощность батареи"] ?? "—")
            }
        }
        if sample.health == nil { Text(localizedUI("Контроллер не сообщил полную или проектную ёмкость.")).font(DS.rowSubtitle) }
        Text(localizedUI("На графике истории можно сравнить ёмкость за разные дни. Показания контроллера могут отличаться от оценки системы."))
            .font(DS.rowSubtitle).foregroundStyle(.secondary)
    }

    private func gauge(_ title: String, _ value: Double?, _ current: Int?, _ maximum: Int?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                Text(localizedUI(title)).font(DS.rowTitle)
                Spacer()
                if let current, let maximum { Text(localizedFormat("%@ из %@ мА·ч", "\(current)", "\(maximum)")).font(DS.rowSubtitle).foregroundStyle(.secondary) }
                Text(value.map { String(format: "%.1f%%", $0) } ?? "—").font(.title2.bold()).monospacedDigit()
            }
            ProgressView(value: min(100, max(0, value ?? 0)), total: 100).tint(tint)
        }.padding(14)
    }

    private func rows(_ title: String, _ values: [String: String]) -> some View {
        DSSection(title) {
            ForEach(values.keys.sorted { localizedUI($0).localizedStandardCompare(localizedUI($1)) == .orderedAscending }, id: \.self) { key in
                DSRow(title: key) { Text(values[key] ?? "").monospacedDigit().textSelection(.enabled) }
            }
        }
    }

    @ViewBuilder private var history: some View {
        if let samples = state.history[id]?.samples, let first = samples.first, let last = samples.last {
            DSSection(localizedFormat("Замеры · %@", "\(samples.count)")) {
                Picker(localizedUI("Показатель"), selection: $metric) {
                    ForEach(BatteryMetric.allCases, id: \.self) { Text(localizedUI($0.rawValue)).tag($0) }
                }.padding(12)
                if samples.contains(where: { metric.value($0) != nil }) {
                    Chart(samples) { sample in
                        if let value = metric.value(sample) {
                            LineMark(x: .value(localizedUI("Дата"), sample.date), y: .value(localizedUI(metric.rawValue), value))
                            PointMark(x: .value(localizedUI("Дата"), sample.date), y: .value(localizedUI(metric.rawValue), value)).symbolSize(12)
                        }
                    }.environment(\.locale, Locale(identifier: InterfaceStrings.shared.language.rawValue)).foregroundStyle(tint).frame(height: 165).padding(14)
                    ForEach(first.date == last.date ? [last] : [first, last]) { sample in
                        DSRow(title: sample.date.formatted(.dateTime.day().month().year().hour().minute().locale(Locale(identifier: InterfaceStrings.shared.language.rawValue)))) { Text(metric.text(sample)) }
                    }
                } else { DSRow(title: "Нет показаний выбранного датчика") }
                HStack {
                    DSButton("Экспорт CSV", icon: "square.and.arrow.up") {
                        do { try BatteryReport.save(BatteryMetric.csv(samples), type: .commaSeparatedText, name: "Battery.csv") }
                        catch { self.error = error.localizedDescription }
                    }
                    Spacer()
                    Button(localizedUI("Очистить историю"), role: .destructive) { clearID = id }
                }.padding(12)
            }
            DSSection("Последние замеры") {
                ForEach(samples.suffix(12).reversed()) { sample in
                    DSRow(title: sample.date.formatted(.dateTime.day().month().year().hour().minute().locale(Locale(identifier: InterfaceStrings.shared.language.rawValue)))) { Text(metric.text(sample)) }
                }
            }
        } else { DSRow(title: "Замеров пока нет", subtitle: "Нажми «Сохранить» или включи автоматическую запись.") }
    }

    @ViewBuilder private var settings: some View {
        DSSection("Наблюдение") {
            DSRow(title: "iPhone и iPad", subtitle: "Подтверди доверие в Finder. Для Wi-Fi включи показ устройства по сети в Finder.") {
                DSToggle(isOn: Binding(get: { state.settings.mobile }, set: { send(.mobile($0)) }))
            }
            DSRow(title: "Автоматическая история", subtitle: "Каждый час за неделю, затем один замер в день. До 1200 записей на устройство.") {
                DSToggle(isOn: Binding(get: { state.settings.automatic }, set: { send(.automatic($0)) }))
            }
            DSRow(title: "Строка меню", subtitle: "Закрепи значок «Батареи» в Utilitumus.") {
                Picker("", selection: Binding(get: { state.settings.menu }, set: { send(.menu($0)) })) {
                    ForEach(BatteryMenu.allCases, id: \.self) { Text(localizedUI($0.rawValue)).tag($0) }
                }.labelsHidden().frame(width: 164)
            }
        }
        if let device = current {
            if device.id == "mac", let phase = state.calibration {
                DSSection("Калибровка батареи") {
                    DSRow(title: phase == .unavailable ? "Автоматический разряд недоступен" : "Разряд при подключённом адаптере",
                          subtitle: phase.message) {
                        if phase.active {
                            DSButton("Остановить") { send(.stopCalibration) }
                        } else if phase != .unavailable {
                            DSButton("Начать") { confirmCalibration = true }
                        }
                    }
                }
            }
            BatteryThresholds(device: device, initial: state.settings.alerts[id] ?? BatteryAlerts(), send: send).id(id)
        }
    }
}

private struct BatteryThresholds: View {
    let device: BatteryDevice
    let initial: BatteryAlerts
    let send: (BatteryAction) -> Void
    @State private var alerts = BatteryAlerts()
    var body: some View {
        DSSection(localizedUI("Уведомления · ") + device.displayName, trailing: "0 — выключено") {
            DSRow(title: "Заряд упал до") { Stepper("\(alerts.low)%", value: $alerts.low, in: 0...100, step: 5) }
            DSRow(title: "Заряд достиг") { Stepper("\(alerts.high)%", value: $alerts.high, in: 0...100, step: 5) }
            if device.id == "mac" {
                DSRow(title: "Осталось времени") { Stepper(localizedFormat("%@ мин", "\(alerts.time)"), value: $alerts.time, in: 0...180, step: 5) }
            }
            DSRow(title: alerts.valid ? "При пересечении порога" : "Верхний порог должен быть больше нижнего") {
                DSButton("Применить") { send(.alerts(device.id, alerts)) }.disabled(!alerts.valid || alerts == initial)
            }
        }.onAppear { alerts = initial }
    }
}
