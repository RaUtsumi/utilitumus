import SwiftUI

struct AssistantCatalog: View {
    @ObservedObject private var registry = SatelliteRegistry.shared
    @State private var chosen: Module?
    @State private var theme = "graphite"
    @State private var level = 60.0
    let fill: (String) -> Void

    private var installed: [Module] {
        ModuleScope.shown(Module.allCases).filter(registry.hasBundle)
    }

    private var target: Module? {
        if let chosen, installed.contains(chosen) { return chosen }
        return installed.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                if let target {
                    ModuleIconBadge(module: target, size: 23)
                    Picker(localizedUI("Утилита"), selection: Binding(get: { target }, set: { chosen = $0 })) {
                        ForEach(installed) { module in Text(module.title).tag(module) }
                    }
                    .labelsHidden().frame(width: 154)
                    .accessibilityLabel(localizedUI("Утилита"))
                } else {
                    Text(localizedUI("Сначала установи утилиту в Сторе")).foregroundStyle(.secondary)
                }
                Spacer()
                Text(localizedUI("Выбери действие для подстановки")).font(.caption).foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 3) {
                    row("macwindow", "Открыть") { localizedFormat("Открой %@", target?.title ?? "") }
                    row("power", "Включить") { localizedFormat("Включи %@", target?.title ?? "") }
                    row("power.circle", "Выключить") { localizedFormat("Выключи %@", target?.title ?? "") }
                    row("pin", "Добавить в строку меню") { localizedFormat("Покажи значок %@ в строке меню", target?.title ?? "") }
                    row("pin.slash", "Убрать из строки меню") { localizedFormat("Убери значок %@ из строки меню", target?.title ?? "") }
                }
                .disabled(target == nil)
                Divider()
                VStack(spacing: 3) {
                    row("bag", "Стор") { localizedUI("Открой Стор") }
                    row("gearshape", "Настройки") { localizedUI("Открой настройки Utilitumus") }
                    row("link", "Открыть ссылку") { localizedUI("Открой https://example.com/") }
                    HStack(spacing: 0) {
                        row("paintpalette", "Тема") { localizedFormat("Выбери тему %@", theme.capitalized) }
                        Picker(localizedUI("Тема"), selection: $theme) {
                            ForEach(AssistantPlan.themes, id: \.self) { Text($0.capitalized).tag($0) }
                        }.labelsHidden().frame(width: 112)
                    }
                    HStack(spacing: 0) {
                        row("sun.max", "Яркость") { localizedFormat("Установи яркость всех экранов на %@%", String(Int(level))) }
                        Stepper("\(Int(level))%", value: $level, in: 10...100, step: 1)
                            .monospacedDigit().fixedSize()
                    }
                    .disabled(!installed.contains(.brightness))
                    .help(localizedUI(installed.contains(.brightness) ? "Все экраны" : "Установи Brightness в Сторе"))
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ symbol: String, _ label: String, command: @escaping () -> String) -> some View {
        Button { fill(command()) } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 20).foregroundStyle(.tint)
                Text(localizedUI(label)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).frame(height: 30).contentShape(Rectangle())
            .hoverFill(RoundedRectangle(cornerRadius: 7), normal: .clear, hovered: .primary.opacity(0.08))
        }
        .buttonStyle(.plain).help(command())
    }
}
