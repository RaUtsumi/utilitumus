import CryptoKit
import Foundation

/// Утилита обновляет себя, пока центра нет. Доверие держится на подписи, как у установщика центра,
/// но ни плист, ни агента здесь не трогаем: меняется только бандл.
enum SatelliteSelfUpdate {
    /// Тот же ключ и значение по умолчанию, что у AutoUpdatePolicy в центре.
    static let enabledKey = "AutoUpdate.Enabled"
    static var enabled: Bool {
        // Центр и служба читают общий домен из разных процессов.
        Kit.defaults.synchronize()
        return Kit.defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Свой график службы. Не изменяет историю центра и не ограничивает обновление по кнопке.
    struct Schedule {
        let id: String
        private var lastKey: String { "App.\(id).LastUpdateCheck" }
        private var retryKey: String { "App.\(id).UpdateRetry" }

        func due(now: Date = Date()) -> Bool {
            if let state = Kit.defaults.dictionary(forKey: retryKey),
               let failed = state["date"] as? Date, let count = state["count"] as? Int {
                let hours = [1, 2, 4, 6][min(4, max(1, count)) - 1]
                let elapsed = now.timeIntervalSince(failed)
                return elapsed < 0 || elapsed >= TimeInterval(hours * 3600)
            }
            guard let last = Kit.defaults.object(forKey: lastKey) as? Date else { return true }
            let elapsed = now.timeIntervalSince(last)
            return elapsed < 0 || elapsed >= 86400
        }

        func failed(version: String, now: Date = Date()) {
            let previous = Kit.defaults.dictionary(forKey: retryKey)
            let count = previous?["version"] as? String == version ? (previous?["count"] as? Int ?? 0) : 0
            Kit.defaults.set(["date": now, "version": version, "count": min(3, max(0, count)) + 1] as [String: Any],
                             forKey: retryKey)
        }

        func completed(now: Date = Date()) {
            Kit.defaults.set(now, forKey: lastKey)
            Kit.defaults.removeObject(forKey: retryKey)
        }
    }

    /// Утилиты из `SatelliteCatalog.personOnly` каталог не читают вовсе: для них в нём нечего искать.
    /// Запрет действует начиная с версии, где есть этот код. Уже выпущенные решают по-старому: ближайший выпуск
    /// Вентиляторов и Буфера они могут поставить себе сами при закрытом центре, `minHub` и `manualUpdate` их не держат.
    static func mayUpdateItself(id: String) -> Bool { !SatelliteCatalog.personOnly.contains(id) }

    /// Отметка `manualUpdate` читается так же, как в автообновлении центра: остаётся кнопка.
    static func newer(in catalog: Catalog, id: String, than current: String) -> CatalogApp? {
        guard mayUpdateItself(id: id) else { return nil }
        return catalog.apps.first { $0.id == id && !$0.manualUpdate && Kit.isNewer($0.version, than: current) }
    }

    /// Пока подпись и версия не проверены, `target` не тронут. Перезапуск — дело вызывающего.
    /// `beforeReplace` идёт после всех проверок и прямо перед заменой. Если он бросил, бандл остаётся прежним.
    static func install(_ app: CatalogApp, target: URL, beforeReplace: () async throws -> Void = {}) async throws {
        let fm = FileManager.default
        let (archive, response) = try await URLSession.shared.download(from: app.url)
        defer { try? fm.removeItem(at: archive) }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw KitSigning.Failure("Не удалось скачать обновление: сервер ответил \(http.statusCode)")
        }
        let digest = SHA256.hash(data: try Data(contentsOf: archive, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
        guard digest == app.sha256.lowercased() else {
            throw KitSigning.Failure("Скачанное обновление повреждено: контрольная сумма не совпала")
        }

        // На томе цели: замена атомарная.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target.deletingLastPathComponent(), create: true)
        defer { try? fm.removeItem(at: work) }
        try KitArchive.extract(archive, to: work)
        let name = target.lastPathComponent
        guard try fm.contentsOfDirectory(atPath: work.path) == [name] else {
            throw KitSigning.Failure("В архиве обновления не только \(name)")
        }
        let staged = work.appendingPathComponent(name)

        try KitSigning.rejectWritableModes(in: staged)

        let identifier = KitLink.bundleID(app.id)
        try KitSigning.verifyApp(staged, identifier: identifier)
        let info = NSDictionary(contentsOf: staged.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == identifier, info?["CFBundleShortVersionString"] as? String == app.version else {
            throw KitSigning.Failure("В архиве обновления не та версия")
        }
        try await beforeReplace()
        _ = try fm.replaceItemAt(target, withItemAt: staged)
    }
}
