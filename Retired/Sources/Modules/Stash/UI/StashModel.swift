import AppKit

/// Программа на экране Стеша. Значок здесь только для рисования: по связи он не ходит.
struct StashProgram: Identifiable {
    let bundleID: String
    let name: String
    let icon: NSImage?
    /// Сколько окон вернётся; нужно только плашкам «Вернуть».
    var windowCount = 0
    var instance: UUID?
    var id: String { instance?.uuidString ?? bundleID }
}

/// Всё, что экран Стеша берёт у своей модели. Работает ли модуль здесь же
/// или в утилите, экран не знает.
@MainActor
protocol StashModel: ObservableObject {
    /// Порядок как в списке программ: по имени.
    var runningPrograms: [StashProgram] { get }
    var stubbornPrograms: [StashProgram] { get }
    var stashedPrograms: [StashProgram] { get }
    var usage: [String: AppUsage] { get }
    var scenarios: [StashScenario] { get }
    var busy: String? { get }
    var report: RestoreReport? { get }
    /// Отмеченные запущенные программы — то, что закроет «Спрятать выбранные».
    var selectedBundleIDs: [String] { get }
    /// Что перечислит подтверждение перед закрытием.
    var selectedNames: [String] { get }
    func isClosing(_ bundleID: String) -> Bool
    func icon(forBundleID id: String) -> NSImage?

    func start()
    func refreshAccess()
    func refreshUsage() async
    func setClosing(_ bundleID: String, _ closing: Bool)
    var protectedBundleIDs: Set<String>? { get }
    var hasTemporarySelection: Bool { get }
    func setSelected(_ bundleID: String, _ selected: Bool)
    func resetSelection()
    func selectOnlyHeavy()
    func stashConfirmed(_ instances: [UUID]) async
    func restore() async
    func forceTerminate(_ instance: UUID)
    func forceTerminateAll()
    @discardableResult func addScenario(name: String) -> Bool
    func updateScenario(_ id: UUID)
    func renameScenario(_ id: UUID, to name: String)
    func deleteScenario(_ id: UUID)
    func select(_ scenario: StashScenario)
}

/// Имена и цели создаются из одного списка до показа вопроса.
struct StashConfirmation {
    let names: [String]
    let instances: [UUID]

    init?(_ programs: [StashProgram]) {
        names = programs.map(\.name)
        instances = programs.compactMap(\.instance)
        guard !names.isEmpty, instances.count == names.count else { return nil }
    }
}

extension StashModel {
    var canConfirm: Bool {
        protectedBundleIDs != nil && runningPrograms.allSatisfy { $0.instance != nil }
    }

    var selectedConfirmation: StashConfirmation? {
        guard busy == nil, canConfirm else { return nil }
        return StashConfirmation(runningPrograms.filter { isClosing($0.bundleID) })
    }

    /// Самые тяжёлые сверху; пока замеров нет — по имени.
    var programsByWeight: [StashProgram] {
        runningPrograms.sorted { (usage[$0.bundleID]?.memoryMB ?? 0) > (usage[$1.bundleID]?.memoryMB ?? 0) }
    }

    /// Запущенные сейчас программы сценария.
    func runningPrograms(of scenario: StashScenario) -> [StashProgram] {
        let protected = protectedBundleIDs ?? []
        return runningPrograms.filter { !protected.contains($0.bundleID) && scenario.bundleIDs.contains($0.bundleID) }
    }
}
