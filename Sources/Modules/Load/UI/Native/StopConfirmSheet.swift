import SwiftUI

/// Подтверждение остановки: что именно будет остановлено, что не тронем, и сколько это освободит.
struct StopConfirmSheet<Model: LoadModel>: View {
    @ObservedObject var store: Model
    let plan: LoadStopPrompt

    private var processCount: String {
        let count = plan.targets.count
        if InterfaceStrings.shared.language == .russian {
            return Fmt.plural(count, "процесс", "процесса", "процессов")
        }
        return "\(count) " + localizedUI(count == 1 ? "процесс" : "процессов")
    }

    // Заголовок приходит готовым по XPC. Имена и команды оставляем дословно.
    private var title: String {
        let source = plan.title
        let group = "Остановить группу «"
        if source.hasPrefix(group), source.hasSuffix("»") {
            return localizedFormat("Остановить группу «%@»", String(source.dropFirst(group.count).dropLast()))
        }
        for (prefix, format) in [("Остановить сессию ", "Остановить сессию %@"),
                                 ("Закрыть шелл ", "Закрыть шелл %@"), ("Остановить ", "Остановить %@")] {
            if source.hasPrefix(prefix) {
                return localizedFormat(format, String(source.dropFirst(prefix.count)))
            }
        }
        return source
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(title).font(.title3.weight(.semibold))
                Spacer()
                Text("\(processCount) · ≈\(Fmt.mb(plan.totalMB))")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            Text(plan.message + localizedUI(" Сначала SIGTERM, через 5 с — SIGKILL."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)

            Text(localizedUI("Остановится:")).font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(plan.targets.sorted { $0.memMB > $1.memMB }) { t in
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
            .frame(maxHeight: 220)

            if !plan.kept.isEmpty {
                Text(localizedUI("Не тронем: ") + plan.kept.prefix(5).map { "\($0.name) (\(localizedUI($0.why)))" }.joined(separator: ", "))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if store.stopRunning {
                    ProgressView().controlSize(.small)
                    Text(localizedUI("Останавливаю… до 5 с")).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                // Enter по умолчанию отменяет: случайное нажатие ничего не остановит.
                Button(localizedUI("Отмена")) { store.cancelStop() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(store.stopRunning)
                Button(localizedUI("Остановить"), role: .destructive) { store.confirmStop(plan.id) }
                    .disabled(store.stopRunning)
            }
        }
        .padding(20)
        .frame(width: 520)
        .interactiveDismissDisabled(store.stopRunning)
    }
}
