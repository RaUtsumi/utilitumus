import SwiftUI

struct AssistantView: View {
    let openStore: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var allCommands = true
    @ObservedObject private var access = AssistantAccess.shared
    @State private var plan: AssistantPlan?
    @State private var job: Task<Void, Never>?
    @State private var applying = false
    @State private var message = ""
    @FocusState private var focused: Bool

    private var ids: [String] { ModuleScope.shown(Module.allCases).map(\.rawValue) }

    @ObservedObject private var registry = SatelliteRegistry.shared
    @ObservedObject private var icons = ModuleMenuIcons.shared
    @AppStorage(DSTheme.storageKey) private var theme = DSTheme.dusk.rawValue

    private struct Suggestion: Identifiable {
        let title: String
        let module: Module?
        let symbol: String
        var id: String { title }
    }

    private var suggestions: [Suggestion] {
        var rows: [Suggestion] = []
        let options: [(Module, String)] = [(.windows, "Открой Windows"), (.mixer, "Открой Mixer"), (.power, "Открой Battery")]
        for (module, title) in options where ids.contains(module.rawValue) && registry.hasBundle(module) {
            rows.append(Suggestion(title: title, module: module, symbol: ""))
            if rows.count == 2 { break }
        }
        if rows.isEmpty { rows.append(Suggestion(title: "Открой Стор", module: nil, symbol: "bag")) }
        if ids.contains("fans") && registry.hasBundle(.fans) && !registry.isOutdated(.fans) {
            rows.append(Suggestion(title: icons.isOn(.fans) ? "Убери значок Fans" : "Покажи значок Fans", module: .fans, symbol: ""))
        }
        rows.append(Suggestion(title: theme == "graphite" ? "Выбери тему Midnight" : "Выбери тему Graphite", module: nil, symbol: "paintpalette"))
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Image(systemName: "sparkles").foregroundStyle(.tint).font(.title2)
                Text("Assistant").font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                Text("Codex · ChatGPT").font(.callout).foregroundStyle(.secondary)
                Button { job?.cancel(); dismiss() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain).accessibilityLabel(localizedUI("Закрыть"))
                .keyboardShortcut(.cancelAction).disabled(applying)
            }.padding(.bottom, 16)

            HStack(spacing: 10) {
                TextField(localizedUI("Что сделать в Utilitumus?"), text: $request)
                    .textFieldStyle(.plain).font(.system(size: 17))
                    .focused($focused).disabled(job != nil)
                    .onChange(of: request) { plan = nil; message = "" }
                    .onSubmit { if canPlan { propose() } }
                if request.count > 500 { Text("\(request.count) / 500").foregroundStyle(.red) }
                if job != nil {
                    ProgressView().controlSize(.small)
                } else if !request.isEmpty {
                    Button { request = ""; focused = true } label: {
                        Image(systemName: "delete.left")
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel(localizedUI("Очистить команду"))
                }
            }
            .padding(14).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(focused ? Color.accentColor : .secondary.opacity(0.3)))

            if let plan {
                HStack(spacing: 12) {
                    if let module = Module(rawValue: plan.action == .brightness ? "brightness" : plan.target) {
                        ModuleIconBadge(module: module, size: 30)
                    } else {
                        Image(systemName: "arrow.right.circle").font(.title2).foregroundStyle(.tint)
                    }
                    Text(preview(plan)).font(.headline).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }.padding(.vertical, 22)
            } else if job != nil {
                Text(localizedUI("Жду ответ Codex…")).foregroundStyle(.secondary).padding(.vertical, 24)
            } else if !message.isEmpty {
                Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled).padding(.vertical, 20)
            } else {
                Picker("Assistant", selection: $allCommands) {
                    Text(localizedUI("Все команды")).tag(true)
                    Text(localizedUI("Примеры команд")).tag(false)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.vertical, 12)
                if allCommands {
                    AssistantCatalog { text in
                        request = text
                        focused = true
                    }
                } else {
                    ForEach(suggestions) { row in
                        Button {
                            request = localizedUI(row.title)
                            focused = true
                        } label: {
                            HStack(spacing: 12) {
                                if let module = row.module {
                                    ModuleIconBadge(module: module, size: 24)
                                } else {
                                    Image(systemName: row.symbol).frame(width: 24, height: 24).foregroundStyle(.secondary)
                                }
                                Text(localizedUI(row.title)).font(.body.weight(.medium))
                                Spacer()
                                Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8).frame(height: 38).contentShape(Rectangle())
                            .hoverFill(RoundedRectangle(cornerRadius: 8), normal: .clear, hovered: .primary.opacity(0.08))
                        }.buttonStyle(.plain).accessibilityLabel(localizedUI(row.title))
                    }
                }
                Divider().padding(.vertical, 10)
                HStack {
                    Text(localizedUI("В Центре") + "  ⌘K")
                    Spacer()
                    Toggle(localizedUI("Из любого приложения") + "  ⌃⇧K",
                           isOn: Binding(get: { access.enabled }, set: access.setEnabled))
                        .toggleStyle(.switch).controlSize(.small)
                }.font(.callout).foregroundStyle(.secondary)
                if access.conflict {
                    Text(localizedUI("Не удалось назначить ⌃⇧K. Открой Assistant из строки меню."))
                        .font(.caption).foregroundStyle(.orange)
                }
            }
            Divider().padding(.vertical, 12)
            HStack(spacing: 12) {
                Text(localizedUI(plan == nil ? "Текст команды получит Codex. Не добавляй личные данные." : "Проверь действие перед подтверждением."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if applying {
                    Text(localizedUI("Применяю…"))
                } else if let plan {
                    Button { confirm(plan) } label: { Text(localizedUI("Подтвердить") + "  ⌘↩") }
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityLabel(localizedUI("Подтвердить"))
                        .buttonStyle(.borderedProminent).controlSize(.large)
                } else {
                    Button { propose() } label: { Text(localizedUI("Отправить в Codex") + "  ↩") }
                        .accessibilityLabel(localizedUI("Отправить в Codex"))
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(!canPlan)
                }
            }
        }
        .padding(22).frame(width: 580)
        .onAppear { focused = true }
        .onDisappear { if !applying { job?.cancel() } }
        .interactiveDismissDisabled(applying)
    }

    private var canPlan: Bool {
        job == nil && plan == nil && !request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && request.count <= 500
    }

    private func preview(_ p: AssistantPlan) -> String {
        let name = Module(rawValue: p.target)?.title ?? p.target
        switch p.action {
        case .open: return localizedUI("Открыть") + " · " + name
        case .enable: return localizedUI("Включить") + " · " + name
        case .disable: return localizedUI("Выключить") + " · " + name
        case .pin: return localizedUI("Добавить в строку меню") + " · " + name
        case .unpin: return localizedUI("Убрать из строки меню") + " · " + name
        case .theme: return localizedUI("Изменить тему") + " · " + p.target.capitalized
        case .settings: return localizedUI("Настройки")
        case .store: return localizedUI("Стор")
        case .brightness: return localizedUI("Все экраны. Пауза и индивидуальные смещения будут сброшены.") + " \(p.target)%"
        case .link: return localizedUI("Открыть ссылку") + "\n" + p.target
        case .unsupported: return ""
        }
    }

    private func propose() {
        guard canPlan else { return }
        message = ""
        job = Task { @MainActor in
            defer { job = nil }
            do {
                let result = try await AssistantPlanner.plan(request, ids: ids)
                try Task.checkCancellation()
                focused = false
                plan = result
            } catch { message = explanation(error) }
        }
    }

    private func confirm(_ p: AssistantPlan) {
        guard job == nil, plan == p else { return }
        applying = true
        job = Task { @MainActor in
            defer { applying = false; job = nil; plan = nil }
            do {
                try p.validate(request: request, ids: ids)
                message = try await apply(p)
                if p.action == .theme { dismiss() }
            } catch { message = explanation(error) }
        }
    }

    private func explanation(_ error: Error) -> String {
        switch error {
        case AssistantError.missing: return localizedUI("Установи Codex CLI и выполни codex login в Терминале.")
        case AssistantError.login: return localizedUI("Выполни codex login в Терминале и выбери ChatGPT.")
        case AssistantError.unsupported: return localizedUI("Уточни одну команду. Можно открыть утилиту, включить её, изменить значок, тему или яркость.")
        case AssistantError.unavailable: return localizedUI("Проверь установку, версию и доступность утилиты в Сторе.")
        case AssistantError.limit: return localizedUI("Сначала освободи место в строке меню.")
        case AssistantError.unconfirmed: return localizedUI("Результат не подтверждён. Проверь настройки утилиты.")
        default: return localizedUI("Проверь подключение, версию Codex CLI и вход через ChatGPT.")
        }
    }

    @MainActor private func apply(_ p: AssistantPlan) async throws -> String {
        let registry = SatelliteRegistry.shared
        let commands = registry.environment.commands
        let done = localizedUI("Готово") + " · " + preview(p)
        switch p.action {
        case .settings:
            dismiss()
            ModuleManager.shared.settingsShown = true
            return ""
        case .store:
            dismiss()
            openStore()
            return ""
        case .link:
            guard let url = URL(string: p.target), NSWorkspace.shared.open(url) else { throw AssistantError.unconfirmed }
            dismiss()
            return ""
        case .theme:
            Kit.defaults.set(p.target, forKey: DSTheme.storageKey)
            Kit.defaults.set(p.target, forKey: CustomPaletteStore.lastPresetKey)
            return done
        default: break
        }
        let id = p.action == .brightness ? "brightness" : p.target
        guard let module = Module(rawValue: id), registry.hasBundle(module),
              !registry.busy.contains(module) else { throw AssistantError.unavailable }
        if p.action == .open {
            dismiss()
            NotificationCenter.default.post(name: .storeOpenModule, object: module)
            return ""
        }
        guard ModuleManager.shared.isExternal(module), !registry.isOutdated(module), let before = try? await commands.status(id),
              !registry.busy.contains(module) else { throw AssistantError.unavailable }
        defer { registry.refresh(module) }
        switch p.action {
        case .pin, .unpin:
            let icons = ModuleMenuIcons.shared
            let on = p.action == .pin
            icons.set(module, on)
            guard icons.isOn(module) == on else { throw AssistantError.limit }
            return localizedUI("Настройка значка сохранена") + " · " + module.title
        case .enable, .disable:
            let on = p.action == .enable
            do {
                if before.enabled != on { try await commands.setEnabled(id, on) }
                let after = try await commands.status(id)
                guard after.enabled == on else { throw AssistantError.unconfirmed }
                if on && after.needsSetup > 0 { return done + "\n" + localizedUI("Открой утилиту и заверши настройку.") }
            } catch { throw AssistantError.unconfirmed }
            return done
        case .brightness:
            guard before.enabled, before.needsSetup == 0, let level = Int(p.target) else { throw AssistantError.unavailable }
            let action = BrightnessAction.set(id: "all", level: level)
            guard let data = try? await commands.action(id, LinkWire.encoded(action)),
                  let reply = try? JSONDecoder().decode(LinkReply<BrightnessState>.self, from: data),
                  reply.error == nil, !reply.state.displays.isEmpty else { throw AssistantError.unconfirmed }
            return reply.state.displays.map { "\($0.name) · \($0.level)%" }.joined(separator: "\n")
        default: throw AssistantError.unsupported
        }
    }
}
