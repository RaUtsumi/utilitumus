import SwiftUI
import UniformTypeIdentifiers

enum BatteryMetric: String, CaseIterable {
    case health = "Ёмкость, %", level = "Заряд, %", full = "Полная ёмкость, мА·ч", cycles = "Циклы"
    case temperature = "Температура, °C", volts = "Напряжение, В", watts = "Мощность, Вт", amps = "Ток, А"
    func value(_ sample: BatterySample) -> Double? {
        switch self {
        case .health: return sample.health
        case .level: return sample.level.map(Double.init)
        case .full: return sample.full.map(Double.init)
        case .cycles: return sample.cycles.map(Double.init)
        case .temperature: return sample.temperature
        case .volts: return sample.volts
        case .watts: return sample.watts
        case .amps: return sample.amps
        }
    }
    func text(_ sample: BatterySample) -> String { value(sample)?.formatted(.number.precision(.fractionLength(0...3))) ?? "—" }
    static func csv(_ samples: [BatterySample]) -> String {
        let header = [localizedUI("Дата")] + allCases.map { "\"\(localizedUI($0.rawValue))\"" }
        return ([header.joined(separator: ",")] + samples.map { sample in
            ([sample.date.ISO8601Format()] + allCases.map { $0.value(sample).map { String($0) } ?? "" }).joined(separator: ",")
        }).joined(separator: "\n")
    }
}

struct BatteryReport: View {
    let device: BatteryDevice
    @Environment(\.dismiss) private var dismiss
    @State private var template = "<!doctype html><meta charset=\"utf-8\"><style>body{font:15px system-ui;margin:3em}pre{font:inherit;line-height:1.6}</style><h1>{{device}}</h1><pre>{{readings}}</pre>"
    @State private var message: String?
    private var readings: String {
        let values = device.values.merging(device.lifetimeReadings) { first, _ in first }
        return ([device.sample.date.formatted(.dateTime.day().month().year().hour().minute().locale(Locale(identifier: InterfaceStrings.shared.language.rawValue)))] + values.keys.sorted().map { "\(localizedUI($0)) — \(values[$0] ?? "")" }).joined(separator: "\n")
    }
    private func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }
    static func save(_ text: String, type: UTType, name: String) throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name
        if panel.runModal() == .OK, let url = panel.url { try text.write(to: url, atomically: true, encoding: .utf8) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(device.displayName).font(.title2.bold())
            ScrollView { Text(readings).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
            Text(localizedUI("Шаблон для экспорта HTML · {{device}} и {{readings}}")).font(.headline)
            TextEditor(text: $template).font(.system(.body, design: .monospaced)).frame(height: 100)
            if let message { Text(message) }
            HStack {
                Button(localizedUI("Закрыть")) { dismiss() }
                Spacer()
                Button(localizedUI("Сохранить HTML")) {
                    let html = template.replacingOccurrences(of: "{{device}}", with: escaped(device.displayName))
                        .replacingOccurrences(of: "{{readings}}", with: escaped(readings))
                    do { try Self.save(html, type: .html, name: "Battery.html") }
                    catch { message = error.localizedDescription }
                }
                Button(localizedUI("Печать")) {
                    let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 500, height: 720))
                    view.string = device.displayName + "\n\n" + readings
                    view.font = .systemFont(ofSize: 12)
                    view.textColor = .black
                    view.drawsBackground = false
                    view.sizeToFit()
                    NSPrintOperation(view: view).run()
                }
            }
        }.padding(24).frame(width: 540, height: 620)
    }
}
