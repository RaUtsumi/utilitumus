import Foundation

/// План остановки по цели. У сессий, шеллов и сирот правила и план те же, что у процесса,
/// но подтверждение называет сессию по имени и напоминает, как её продолжить.
@MainActor
extension LoadStore {
    func stopPlan(for target: LoadStopTarget) -> StopPlan? {
        // Запрос может прийти из Центра, когда у службы нет открытого окна.
        let language = InterfaceLanguage(rawValue: Kit.defaults.string(forKey: InterfaceLanguage.key) ?? "") ?? .russian
        if InterfaceStrings.shared.language != language { InterfaceStrings.shared.language = language }
        let d = snapshot?.sessions
        let shells = d?.terminals.flatMap(\.shells) ?? []
        switch target {
        case .process(let id):
            return latest?.stopPlan(process: id.pid)
        case .group(let id):
            return latest?.stopPlan(group: id)
        case .session(let id):
            return d?.claude.first { $0.pid == id.pid }.flatMap { plan(session: $0) }
        case .sessionChild(let owner, let child):
            guard let s = d?.claude.first(where: { $0.pid == owner.pid }),
                  let c = s.children.first(where: { $0.pid == child.pid }) else { return nil }
            return plan(child: c, owner: localizedFormat("сессии «%@»", s.name), note: localizedUI("Сама сессия останется."))
        case .shell(let id):
            return shells.first { $0.pid == id.pid }.flatMap { plan(shell: $0) }
        case .shellChild(let owner, let child):
            guard let sh = shells.first(where: { $0.pid == owner.pid }),
                  let c = sh.children.first(where: { $0.pid == child.pid }) else { return nil }
            return plan(child: c, owner: localizedFormat("во вкладке %@", Self.tab(sh)), note: localizedUI("Шелл останется."))
        case .orphan(let id):
            return d?.orphans.first { $0.pid == id.pid }.flatMap { plan(orphan: $0) }
        }
    }

    // Не ищем переводимые фрагменты внутри имени процесса или команды.
    private func plan(process pid: Int32, title: String, head: String, note: String = "") -> StopPlan? {
        guard var plan = latest?.stopPlan(process: pid, heading: head) else { return nil }
        if !note.isEmpty { plan.message += " " + note }
        plan.title = title
        return plan
    }

    private func plan(session s: ClaudeSession) -> StopPlan? {
        var note = s.resumeCommand.isEmpty ? localizedUI("sessionId неизвестен — продолжить через --resume не выйдет.") : localizedFormat("Продолжить потом: %@.", s.resumeCommand)
        if s.status.isWorking { note += localizedUI(" Сессия сейчас работает — остановка прервёт задачу.") }
        return plan(process: s.pid, title: "Остановить сессию \(s.name)", head: localizedFormat("Остановит сессию Claude «%@»", s.name), note: note)
    }

    private func ageText(_ seconds: Double) -> String {
        let s = Int(seconds)
        if s < 60 { return localizedUI("меньше минуты") }
        if s < 3600 { return localizedFormat("%@ мин", String(s / 60)) }
        if s < 172800 { return localizedFormat("%@ ч", String(s / 3600)) }
        return localizedFormat("%@ д", String(s / 86400))
    }

    private func plan(child c: SessionChild, owner: String, note: String) -> StopPlan? {
        let what = c.kind == .devServer ? localizedUI("dev-сервер") : c.kind == .build ? localizedUI("сборку") : localizedUI("дочерний процесс")
        let age = c.age > 0 ? localizedFormat(", работает %@", ageText(c.age)) : ""
        return plan(process: c.pid, title: "Остановить \(c.name)", head: localizedFormat("Остановит %@ — %@ %@%@", c.name, what, owner, age), note: note)
    }

    private func plan(shell sh: TerminalShell) -> StopPlan? {
        let label = Self.tab(sh) + (sh.project.map { " (\($0))" } ?? "")
        guard !sh.sessions.isEmpty else {
            return plan(process: sh.pid, title: "Закрыть шелл \(label)", head: localizedFormat("Закроет шелл %@", label))
        }
        let names = sh.sessions.map { "«\($0.name)»" }.joined(separator: ", ")
        var note = sh.sessions.first.map { $0.resumeCommand.isEmpty ? localizedUI("sessionId неизвестен — продолжить через --resume не выйдет.") : localizedFormat("Продолжить потом: %@.", $0.resumeCommand) } ?? ""
        note += sh.sessions.contains { $0.status.isWorking } ? localizedUI(" Сессия сейчас работает — остановка прервёт задачу.")
            : localizedFormat(" Вместе с шеллом завершится сессия Claude %@.", names)
        return plan(process: sh.pid, title: "Закрыть шелл \(label)", head: localizedFormat("Закроет шелл %@ и завершит сессию Claude %@", label, names), note: note)
    }

    private func plan(orphan o: Advice.Orphan) -> StopPlan? {
        plan(process: o.pid, title: "Остановить \(o.name)",
             head: localizedFormat("Остановит %@ — родитель завершился, работает %@", o.name, ageText(o.age)))
    }

    private static func tab(_ sh: TerminalShell) -> String { sh.tty ?? String(sh.pid) }
}
