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
        DSPage(module: .brightness, subtitle: "Яркость встроенного экрана и внешних мониторов") {
            DSSection("Экраны") {
                if let enabled = state.syncEnabled {
                    DSRow(icon: "link", title: "Синхронизировать с MacBook",
                          subtitle: enabled && !state.followingMac
                            ? "Встроенный экран недоступен. Пока можно менять яркость вручную."
                            : "Клавиши и автояркость управляют всеми экранами. Ползунок монитора задаёт разницу.") {
                        DSToggle(isOn: Binding(get: { enabled }, set: { model.send(.sync(value: $0)) }))
                    }
                }
                ForEach(state.displays) { display in
                    DSRow(icon: display.builtin ? "laptopcomputer" : "display", title: display.name,
                          subtitle: display.builtin ? (state.followingMac ? "Системная яркость" : "Встроенный экран") : "Внешний монитор", verbatim: .title) {
                        control(display.id, display.level, title: display.name)
                    }
                }
                if state.displays.count > 1 {
                    let mean = state.displays.map(\.level).reduce(0, +) / state.displays.count
                    DSRow(icon: "rectangle.on.rectangle", title: "Все экраны",
                          subtitle: state.followingMac ? "Выровнять яркость и сбросить разницу" : "Задать одинаковую яркость") {
                        control("all", mean, title: localizedUI("Все экраны"), mixed: state.displays.contains { $0.level != mean })
                    }
                }
            }
            DSSection("Затемнение") {
                DSRow(icon: "sun.max", title: state.paused ? "На паузе" : "Настройки сохраняются",
                      subtitle: model.actionError ?? (state.followingMac ? "Пауза убирает затемнение внешних мониторов." : "Пауза сохраняет уровни. Ползунок снова включит затемнение.")) {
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
            Slider(value: Binding(get: { Double(max(10, level)) }, set: { model.send(.set(id: id, level: Int($0.rounded()))) }),
                   in: 10...100, step: 1)
                .accessibilityLabel(title).frame(width: 150)
            Text(mixed ? localizedUI("Разные") : "\(level)%").monospacedDigit().frame(width: 60, alignment: .trailing)
        }
    }
}
