import SwiftUI

@MainActor protocol MenubarModel: ObservableObject {
    var state: MenubarState { get }
    var actionError: String? { get }
    func send(_ action: MenubarAction)
}

struct MenubarView<Model: MenubarModel>: View {
    @ObservedObject var model: Model

    var body: some View {
        let state = model.state
        DSPage(module: .menubar, subtitle: "Значки справа в верхней строке Mac") {
            DSSection("Скрытая группа") {
                DSRow(icon: "menubar.rectangle", title: state.collapsed ? "Группа свёрнута" : "Группа раскрыта",
                      subtitle: "Стрелка в строке меню прячет и возвращает значки слева от черты.") {
                    DSButton(state.collapsed ? "Показать все" : "Свернуть", icon: state.collapsed ? "chevron.left" : "chevron.right",
                             style: .primary) { model.send(.toggle) }
                }
                if let delay = state.autoCollapse {
                    DSRow(icon: "timer", title: "Сворачивать группу",
                          subtitle: delay == .manual
                            ? "Группа остаётся открытой, пока ты не свернёшь её."
                            : "После раскрытия значки слева от черты снова скроются через выбранное время.") {
                        Picker(localizedUI("Сворачивать группу"), selection: Binding(get: { delay }, set: {
                            model.send(.setAutoCollapse(delay: $0))
                        })) {
                            ForEach(MenubarDelay.allCases, id: \.self) { option in
                                Text(option == .manual ? localizedUI("Вручную") : String(format: localizedUI("Через %d с"), option.rawValue)).tag(option)
                            }
                        }
                        .labelsHidden().frame(width: 132)
                    }
                }
            }
            DSSection("Значки слева направо") {
                if !state.trusted {
                    DSRow(icon: "lock.shield", title: "Универсальный доступ",
                          subtitle: "Разреши доступ «Строке меню» для управления из списка, затем нажми «Обновить».") {
                        DSButton("Разрешить", icon: "gearshape", style: .secondary, small: true) { model.send(.requestAccess) }
                    }
                }
                DSRow(icon: "list.bullet", title: state.busy ? "Проверяю расположение…" : "Основной экран",
                      subtitle: model.actionError ?? state.notice ?? "При проверке группа ненадолго раскроется. Не двигай мышь во время перестановки.") {
                    DSButton("Обновить", icon: "arrow.clockwise", style: .secondary, small: true) { model.send(.refresh) }
                }
                ForEach(state.entries) { item in
                    DSRow(icon: item.hidden ? "eye.slash" : "eye", title: item.name,
                          subtitle: item.hidden ? "В скрытой группе" : "Всегда на виду", verbatim: .title) {
                        HStack(spacing: 8) {
                            arrow(item, .left)
                            arrow(item, .right)
                            DSButton(item.hidden ? "Показать" : "Скрыть", icon: item.hidden ? "eye" : "eye.slash",
                                     style: .secondary, small: true) {
                                model.send(.move(id: item.id, direction: item.hidden ? .show : .hide))
                            }
                        }
                    }
                }
            }
            Text(localizedUI("Вручную держи ⌘ и перетаскивай значки в строке меню. Оставь стрелку справа от черты. Некоторые системные значки закреплены или недоступны в списке. Если значок за вырезом камеры, сначала освободи место справа."))
                .font(DS.rowSubtitle).foregroundStyle(.white.opacity(0.6)).padding(.horizontal, 6)
        }
        .disabled(state.busy)
    }

    private func arrow(_ item: MenubarEntry, _ direction: MenubarMove) -> some View {
        Button { model.send(.move(id: item.id, direction: direction)) } label: {
            Image(systemName: direction == .left ? "arrow.left" : "arrow.right")
        }
        .help(localizedUI(direction == .left ? "Левее" : "Правее"))
        .disabled(model.state.entries.neighbor(of: item, direction: direction) == nil)
    }
}
