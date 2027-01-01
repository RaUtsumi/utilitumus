import SwiftUI

struct AssistantView: View {
    let openStore: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var request = ""
    @State private var plan: AssistantPlan?
    @State private var job: Task<Void, Never>?
    @State private var applying = false
    @State private var message = ""
    @FocusState private var focused: Bool

    private var ids: [String] { ModuleScope.shown(Module.allCases).map(\.rawValue) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Assistant", systemImage: "sparkles").font(.title2.bold())
                Spacer()
                Text("Codex · ChatGPT").foregroundStyle(.secondary)
            }
            Text(localizedUI("Отправь одну команду в Codex через свой аккаунт ChatGPT. Проверь действие перед подтверждением. Не вводи секретные данные."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField(localizedUI("Что сделать в Utilitumus?"), text: $request)
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($focused)
                .disabled(job != nil).onChange(of: request) { plan = nil; message = "" }
                .onSubmit { if canPlan { propose() } }
            HStack {
                ForEach(["Открой Mixer", "Покажи значок Fans", "Выбери тему Graphite"], id: \.self) { example in
                    Button(localizedUI(example)) { request = localizedUI(example); focused = true }
                }
            }.disabled(job != nil)
            if request.count > 500 { Text("\(request.count) / 500").foregroundStyle(.red) }
            if let plan {
                Label(preview(plan), systemImage: "eye")
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            if !message.isEmpty {
                Text(message).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            HStack {
                Button(localizedUI("Закрыть")) { job?.cancel(); dismiss() }
                    .keyboardShortcut(.cancelAction).disabled(applying)
                Spacer()
                if job != nil {
                    ProgressView().controlSize(.small)
                    Text(localizedUI(applying ? "Применяю…" : "Жду ответ Codex…"))
                } else if let plan {
                    Button(localizedUI("Подтвердить")) { confirm(plan) }.buttonStyle(.borderedProminent)
                } else {
                    Button(localizedUI("Отправить в Codex")) { propose() }
                        .buttonStyle(.borderedProminent).disabled(!canPlan)
                }
            }
        }
        .padding(24).frame(width: 560)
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
