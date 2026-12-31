import SwiftUI

@MainActor protocol BrightnessModel: ObservableObject {
    var state: BrightnessState { get }
    var actionError: String? { get }
    func send(_ action: BrightnessAction)
}

struct BrightnessView<Model: BrightnessModel>: View {
    @ObservedObject var model: Model

    var body: some View {
        let state = model.state
        DSPage(module: .brightness, subtitle: "Программное затемнение от 10 до 100% яркости") {
            DSSection("Экраны") {
                ForEach(state.displays) { display in
                    DSRow(icon: display.builtin ? "laptopcomputer" : "display", title: display.name,
                          subtitle: display.builtin ? "Встроенный экран" : "Внешний монитор", verbatim: .title) {
                        control(display.id, display.level, title: display.name)
                    }
                }
                if state.displays.count > 1 {
                    let mean = state.displays.map(\.level).reduce(0, +) / state.displays.count
                    DSRow(icon: "rectangle.on.rectangle", title: "Все экраны",
                          subtitle: "Задать одинаковую яркость") {
                        control("all", mean, title: "Все экраны", mixed: state.displays.contains { $0.level != mean })
                    }
                }
            }
            DSSection("Затемнение") {
                DSRow(icon: "sun.max", title: state.paused ? "На паузе" : "Настройки сохраняются",
                      subtitle: model.actionError ?? "Пауза сохраняет уровни. Ползунок снова включит затемнение.") {
                    DSButton(state.paused ? "Продолжить" : "Пауза", icon: state.paused ? "play.fill" : "pause.fill",
                             style: .secondary) { model.send(.pause(value: !state.paused)) }
                }
                DSRow(icon: "arrow.counterclockwise", title: "Исходная яркость",
                      subtitle: "Установить 100% на подключённых экранах") {
                    DSButton("Сбросить", icon: "sun.max", style: .secondary) { model.send(.set(id: "all", level: 100)) }
                }
            }
        }
    }

    private func control(_ id: String, _ level: Int, title: String, mixed: Bool = false) -> some View {
        HStack {
            Slider(value: Binding(get: { Double(level) }, set: { model.send(.set(id: id, level: Int($0.rounded()))) }),
                   in: 10...100, step: 1)
                .accessibilityLabel(title).frame(width: 150)
            Text(mixed ? "Разные" : "\(level)%").monospacedDigit().frame(width: 60, alignment: .trailing)
        }
    }
}
