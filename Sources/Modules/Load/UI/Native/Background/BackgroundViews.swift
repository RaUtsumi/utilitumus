import AppKit
import SwiftUI

// Строки вкладки «Фоновое»: агент, журнал и подтверждение действия. Только системные цвета и шрифты.

/// Точка состояния: запущен — зелёная, выключен — пустое кольцо, остальное — серая.
private struct StateDot: View {
    enum Kind { case on, warn, off, hollow }
    let kind: Kind

    var body: some View {
        Group {
            switch kind {
            case .on: Circle().fill(.green)
            case .warn: Circle().fill(.orange)
            case .off: Circle().fill(Color.white.opacity(0.18))
            case .hollow: Circle().strokeBorder(.secondary, lineWidth: 1.2)
            }
        }
        .frame(width: 9, height: 9)
    }
}

/// Маленькая метка рядом с именем («автозапуск», «KeepAlive», «root»).
private struct TagLabel: View {
    let text: String
    let help: String

    var body: some View {
        Text(localizedUI(text))
            .font(.caption2)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(Color.white.opacity(0.1), in: Capsule())
            .help(localizedUI(help))
    }
}

extension AgentItem {
    fileprivate var dotKind: StateDot.Kind { disabled ? .hollow : isRunning ? .on : .off }

    /// Что стоит справа: память, если запущен, иначе состояние.
    var stateText: String {
        isRunning ? Fmt.mb(memMB) : disabled ? "выключен" : "не запущен"
    }

    func verbTitle(_ v: AgentVerb) -> String {
        switch v {
        case .stop: return "Остановить"
        case .disable: return "Не запускать при входе"
        case .enable: return "Вернуть"
        }
    }
}

// Translate known legacy messages at display time. Leave log contents and identifiers intact.
enum BackgroundCopy {
    static func text(_ source: String) -> String {
        let protected = "Не трогаю: "
        if source.hasPrefix(protected) {
            return localizedFormat("Не трогаю: %@", localizedUI(String(source.dropFirst(protected.count))))
        }
        for prefix in ["Остановлен до следующего входа", "Убран из автозапуска",
                       "Остановлен и убран из автозапуска", "Возвращён в автозапуск",
                       "Агент не остановился: launchctl list всё ещё показывает pid"] {
            let separator = prefix.hasSuffix("pid") ? " " : ": "
            if source.hasPrefix(prefix + separator) {
                return localizedUI(prefix) + String(source.dropFirst(prefix.count))
            }
        }
        if source.hasPrefix("Остановлено "),
           let split = source.range(of: ", освобождено ≈"),
           let count = source.split(separator: " ").dropFirst().first.flatMap({ Int($0) }) {
            let amount = String(source[split.upperBound...])
            if InterfaceLanguage.stored() == .russian { return source }
            if count == 1 { return localizedFormat("Остановлен один процесс, освобождено ≈%@", amount) }
            return localizedFormat("Остановлено процессов: %@, освобождено ≈%@", String(count), amount)
        }
        return localizedUI(source)
    }
}

// MARK: Агент

struct AgentRow: View {
    let agent: AgentItem
    let busy: Bool
    let onAction: (AgentVerb) -> Void

    var body: some View {
        LoadLine { content }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                StateDot(kind: agent.dotKind).help(localizedUI(agent.disabled ? "выключен" : agent.isRunning ? "работает" : "не запущен"))
                Text(agent.title).font(DS.rowTitle).lineLimit(1).truncationMode(.middle)
                if agent.domain == "system" { TagLabel(text: "root", help: "Системный демон: нужен sudo") }
                if agent.runAtLoad, !agent.disabled { TagLabel(text: "автозапуск", help: "Запускается при входе") }
                if agent.keepalive, !agent.disabled {
                    TagLabel(text: "KeepAlive", help: "launchd поднимет его снова, если просто убить процесс")
                }
                Spacer(minLength: 8)
                Text(localizedUI(agent.stateText)).foregroundStyle(.secondary).monospacedDigit()
                    .help(agent.refusal != nil && agent.isRunning ? localizedUI("Не входит в итог: отсюда не остановить") : "")
            }
            if !agent.note.isEmpty {
                Text(BackgroundCopy.text(agent.note)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let place = agent.place { PlaceLabel(place: place, showHome: false) }
            HStack(spacing: 8) {
                Text(agent.label).font(.caption.monospaced()).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle).help(agent.plist ?? agent.label)
                Spacer(minLength: 8)
                ForEach(agent.verbs, id: \.self) { verb in
                    DSButton(agent.verbTitle(verb), small: true) { onAction(verb) }
                }
            }
            .disabled(busy)
            if let hint = agent.sudoHint {
                HStack(spacing: 6) {
                    Text(hint).font(.caption.monospaced()).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    Spacer(minLength: 8)
                    DSButton("", icon: "doc.on.doc", style: .plain, small: true) {
                        Kit.pasteboard.clearContents()
                        Kit.pasteboard.setString(hint, forType: .string)
                    }
                    .help(localizedUI("Скопировать команду")).accessibilityLabel(localizedUI("Скопировать команду"))
                }
            }
        }
    }
}

// MARK: Журнал

struct JournalSection: View {
    let entries: [ActionLog.Entry]

    var body: some View {
        DSSection("Журнал действий") {
            ForEach(entries) { e in
                LoadLine {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: e.ok ? "checkmark.circle" : "xmark.circle")
                            .foregroundStyle(e.ok ? Color.green : Color.orange)
                        Text(BackgroundCopy.text(e.message)).lineLimit(2).truncationMode(.middle)
                        Spacer(minLength: 8)
                        Text(e.time, format: .dateTime.day().month().hour().minute())
                            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.callout)
                }
            }
            LoadNote(text: "Полный журнал — файл ~/Library/Logs/Utilitumus/actions.log")
        }
    }
}

// MARK: Подтверждение

/// Подтверждение действия над агентом: что именно будет сделано, какие процессы остановятся
/// и какая команда запустится.
struct BackgroundConfirmSheet<Background: LoadBackgroundModel>: View {
    @ObservedObject var background: Background
    let plan: LoadBackgroundPrompt

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: plan.destructive ? "exclamationmark.triangle.fill" : "questionmark.circle.fill")
                    .foregroundStyle(plan.destructive ? Color.orange : Color.blue)
                Text(plan.title).font(.title3.weight(.semibold)).lineLimit(2)
                Spacer()
                if !plan.targets.isEmpty {
                    Text("\(Fmt.plural(plan.targets.count, "процесс", "процесса", "процессов")) · ≈\(Fmt.mb(plan.totalMB))")
                        .foregroundStyle(.secondary).monospacedDigit()
                }
            }
            Text(plan.message).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            if !plan.targets.isEmpty {
                Text(localizedUI("Остановится:")).font(.caption).foregroundStyle(.secondary)
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(plan.targets) { t in
                            HStack {
                                Text(t.name).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Text(String(t.pid)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                                Text(Fmt.mb(t.memMB)).monospacedDigit().frame(width: 80, alignment: .trailing)
                            }
                            .padding(.vertical, 3)
                            Divider()
                        }
                    }
                }
                .frame(maxHeight: 160)
            }

            if !plan.command.isEmpty {
                Text(localizedUI("Команда:")).font(.caption).foregroundStyle(.secondary)
                Text(plan.command).font(.caption.monospaced()).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if background.running {
                    ProgressView().controlSize(.small)
                    Text(localizedUI("Выполняю…")).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                // Enter по умолчанию отменяет: случайное нажатие ничего не изменит.
                Button(localizedUI("Отмена")) { background.cancel() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(background.running)
                Button(plan.confirmTitle, role: plan.destructive ? .destructive : nil) { background.confirm(plan.id) }
                    .disabled(background.running)
            }
        }
        .padding(20)
        .frame(width: 520)
        .interactiveDismissDisabled(background.running)
    }
}
