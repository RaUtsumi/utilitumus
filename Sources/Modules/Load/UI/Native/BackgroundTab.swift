import SwiftUI

// Вкладка «Фоновое»: сторонние агенты launchd.
// Данные, действия и защита — в логике модуля.
// Вкладка скрыта в `LoadScreen`, пока показывать нечего.

/// Вкладка «Фоновое». «Просто» — по строке на агента с одной кнопкой; «Подробно» — всё как в lambscape.
struct BackgroundTab<Background: LoadBackgroundModel>: View {
    @ObservedObject var background: Background
    let mode: LoadViewMode
    var openFull: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.blockSpacing) {
            if mode == .full { full } else { simple }
        }
        .onAppear { background.reloadJournal() }
    }

    private var data: BackgroundData { background.data }

    // MARK: Подробно

    @ViewBuilder
    private var full: some View {
        DSSection("Фоновые агенты",
                  trailing: "\(data.agents.count) · " + Fmt.mb(data.agents.filter { !$0.verbs.isEmpty }.reduce(0) { $0 + $1.memMB })) {
            if data.agents.isEmpty {
                LoadEmpty(text: "Сторонних агентов launchd нет.")
            } else {
                ForEach(data.agents) { agent in
                    AgentRow(agent: agent, busy: background.running) { background.request(agent, $0) }
                }
                LoadNote(text: "«Остановить» — до следующего входа. «Не запускать при входе» убирает автозапуск; «Вернуть» — обратно. Память в итоге — только у агентов, которые можно остановить отсюда.")
            }
        }
        if !background.journal.isEmpty { JournalSection(entries: background.journal) }
    }

    // MARK: Просто

    @ViewBuilder
    private var simple: some View {
        DSSection("Фоновые агенты", trailing: String(data.agents.count)) {
            ForEach(data.agents) { agent in
                let verb: AgentVerb = agent.isRunning ? .stop : .enable
                SimpleLine(dot: agent.isRunning ? .green : .secondary, name: agent.title, state: agent.stateText,
                           button: agent.verbs.contains(verb) ? agent.verbTitle(verb) : nil,
                           busy: background.running) { background.request(agent, verb) }
            }
        }
        HStack {
            DSButton("Подробности: описание агентов, команды, журнал", icon: "chevron.right", style: .plain, small: true, action: openFull)
            Spacer()
        }
    }
}

/// Строка «Просто»: точка, имя, состояние и одна кнопка.
private struct SimpleLine: View {
    let dot: Color
    let name: String
    let state: String
    let button: String?
    let busy: Bool
    let action: () -> Void

    var body: some View {
        LoadLine {
            HStack(spacing: 8) {
                Circle().fill(dot.opacity(dot == .secondary ? 0.4 : 1)).frame(width: 9, height: 9)
                Text(name).font(DS.rowTitle).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Text(state).foregroundStyle(.secondary).monospacedDigit()
                if let button {
                    DSButton(button, small: true, action: action).disabled(busy)
                }
            }
        }
    }
}

/// Сводка фонового в «Обзоре»: одна строка про агентов. Нечего показывать — секции нет.
struct BackgroundCompactSection<Background: LoadBackgroundModel>: View {
    @ObservedObject var background: Background
    var open: () -> Void

    var body: some View {
        let agents = background.data.agents
        if !agents.isEmpty {
            DSSection("Фоновое", trailing: String(agents.count)) {
                let live = agents.filter(\.isRunning)
                LoadLine {
                    HStack(spacing: 8) {
                        Circle().fill(live.isEmpty ? Color.secondary.opacity(0.4) : Color.green).frame(width: 9, height: 9)
                        Text(localizedUI("Фоновые агенты")).font(DS.rowTitle)
                        Spacer(minLength: 8)
                        Text(localizedFormat("работают %@ из %@", "\(live.count)", "\(agents.count)")).foregroundStyle(.secondary).monospacedDigit()
                        Text(Fmt.mb(agents.filter { !$0.verbs.isEmpty }.reduce(0) { $0 + $1.memMB }))
                            .foregroundStyle(.secondary).monospacedDigit()
                            .help(localizedUI("Память агентов, которые можно остановить отсюда"))
                        DSButton("Разобрать", small: true, action: open)
                    }
                }
            }
        }
    }
}
