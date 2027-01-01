import Darwin
import Foundation
import CryptoKit

/// Скачанные модели: статус, загрузка, удаление, выбранная модель.
@MainActor
final class VoiceModelStore: ObservableObject {
    static let shared = VoiceModelStore()

    typealias Status = VoiceModelStatus

    @Published private(set) var statuses: [VoiceModel: Status] = [:]

    /// Выбранная модель: UserDefaults "Voice.Model", по умолчанию GigaAM.
    @Published var selected: VoiceModel {
        didSet { Kit.defaults.set(selected.rawValue, forKey: Self.selectedKey) }
    }

    nonisolated static let selectedKey = VoiceModelFiles.selectedKey

    private var tasks: [VoiceModel: Task<Void, Never>] = [:]

    nonisolated static var modelsRoot: URL { VoiceModelFiles.modelsRoot }
    nonisolated static func folder(of model: VoiceModel) -> URL { VoiceModelFiles.folder(of: model) }
    nonisolated static func isInstalled(_ model: VoiceModel) -> Bool { VoiceModelFiles.isInstalled(model) }

    private init() {
        selected = VoiceModelFiles.selected
        for model in VoiceModel.allCases {
            statuses[model] = Self.isInstalled(model) ? .installed : .notInstalled
        }
    }

    func status(_ model: VoiceModel) -> Status { statuses[model] ?? .notInstalled }

    /// Файлы могли восстановить или удалить с момента запуска утилиты.
    func readyModel() -> VoiceModel? {
        for model in VoiceModel.allCases {
            switch status(model) {
            case .downloading, .verifying: continue
            case .installed:
                if !Self.isInstalled(model) { statuses[model] = .notInstalled }
            case .notInstalled, .failed:
                if Self.isInstalled(model) { statuses[model] = .installed }
            }
        }
        if status(selected) == .installed { return selected }
        return VoiceModel.allCases.first { status($0) == .installed }
    }

    /// Папка модели — только для установленной.
    func modelDirectory(_ model: VoiceModel) -> URL? {
        status(model) == .installed ? Self.folder(of: model) : nil
    }

    // MARK: - Действия

    func download(_ model: VoiceModel) {
        switch status(model) {
        case .downloading, .verifying, .installed: return
        case .notInstalled, .failed: break
        }
        if Self.isInstalled(model) {
            statuses[model] = .installed
            return
        }
        statuses[model] = .downloading(progress: 0)
        tasks[model] = Task { [weak self] in
            do {
                try await Self.install(model) { progress in
                    Task { @MainActor in
                        guard let self, case let .downloading(old) = self.status(model) else { return }
                        // Блоки идут десятками в секунду, а экран и связь показывают целые проценты.
                        guard Int(progress * 100) != Int(old * 100) else { return }
                        self.statuses[model] = .downloading(progress: progress)
                    }
                } onVerifying: {
                    Task { @MainActor in
                        guard let self, case .downloading = self.status(model) else { return }
                        self.statuses[model] = .verifying
                    }
                }
                self?.statuses[model] = .installed
            } catch is CancellationError {
                self?.statuses[model] = Self.isInstalled(model) ? .installed : .notInstalled
            } catch {
                self?.statuses[model] = Self.isInstalled(model) ? .installed : .failed(error.localizedDescription)
            }
            self?.tasks[model] = nil
        }
    }

    func cancel(_ model: VoiceModel) {
        tasks[model]?.cancel()
    }

    /// Модуль остановлен: загрузка не должна идти там, где модуль уже не владелец.
    func cancelAll() {
        for task in tasks.values { task.cancel() }
    }

    var isBusy: Bool {
        statuses.values.contains { if case .downloading = $0 { return true }; if case .verifying = $0 { return true }; return false }
    }

    func delete(_ model: VoiceModel) {
        tasks[model]?.cancel()
        VoiceModelFiles.delete(model)
        statuses[model] = .notInstalled
    }

    // MARK: - Диск

    private var leftoversCleaned = false

    /// Хвосты прерванных загрузок (недокачанные архивы, недораспакованные папки). Не при создании стора: его создаёт
    /// и центр, пока модулем владеет утилита, и стёр бы её идущую загрузку. Зовёт запуск модуля, то есть владелец.
    func cleanLeftoversOnce() {
        guard !leftoversCleaned, tasks.isEmpty else { return }
        leftoversCleaned = true
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: Self.modelsRoot.path)) ?? []
        for name in names where name.hasPrefix(".download-") || name.hasPrefix(".staging-") {
            try? fm.removeItem(at: Self.modelsRoot.appendingPathComponent(name))
        }
    }

    /// Каталог 0700, вне Time Machine и Spotlight.
    nonisolated private static func prepareRoot() throws {
        let fm = FileManager.default
        var dir = modelsRoot
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Voice/ и Utilitumus/ создал createDirectory с обычными правами — подтягиваем и их.
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.deletingLastPathComponent().path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        let marker = dir.appendingPathComponent(".metadata_never_index")
        if !fm.fileExists(atPath: marker.path) {
            fm.createFile(atPath: marker.path, contents: nil)
        }
    }

    // MARK: - Установка (вне главного потока)

    nonisolated private static func install(
        _ model: VoiceModel,
        onProgress: @escaping @Sendable (Double) -> Void,
        onVerifying: @escaping @Sendable () -> Void
    ) async throws {
        let fm = FileManager.default
        try prepareRoot()
        let root = modelsRoot
        let archive = root.appendingPathComponent(".download-\(model.folderName).tar.bz2")
        let staging = root.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? fm.removeItem(at: archive)
            try? fm.removeItem(at: staging)
        }
        try? fm.removeItem(at: archive)

        try await ModelDownloader.download(model.url, to: archive, expectedBytes: model.sizeBytes, onProgress: onProgress)
        try Task.checkCancellation()

        onVerifying()
        let digest = try await Task.detached(priority: .utility) { try sha256Hex(of: archive) }.value
        guard digest == model.sha256 else {
            try? fm.removeItem(at: archive)
            throw VoiceModelError("Файл повреждён или подменён")
        }
        try Task.checkCancellation()

        try fm.createDirectory(at: staging, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try await Task.detached(priority: .utility) {
            try runTar(["-xjf", archive.path, "-C", staging.path])
        }.value
        try Task.checkCancellation()

        let unpacked = staging.appendingPathComponent(model.folderName, isDirectory: true)
        try commitInstallation(model, unpacked: unpacked, target: folder(of: model))
    }

    /// Обе папки на одном томе. При ошибке обмена исходная папка остаётся на месте,
    /// при успехе её уберёт defer вместе с временным каталогом.
    nonisolated static func commitInstallation(_ model: VoiceModel, unpacked: URL, target: URL) throws {
        guard VoiceModelFiles.hasFiles(model, in: unpacked) else {
            throw VoiceModelError("Файл повреждён или подменён")
        }
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath: target.path) {
            guard renamex_np(unpacked.path, target.path, UInt32(RENAME_SWAP)) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        } else {
            try FileManager.default.moveItem(at: unpacked, to: target)
        }
    }

    /// SHA-256 файла потоково: 500 МБ в память не грузим.
    nonisolated static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    nonisolated private static func runTar(_ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = args
        let err = Pipe()
        process.standardError = err
        try process.run()
        // stderr tar'а мал; читаем до конца, чтобы не заблокировать процесс.
        let text = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw VoiceModelError("Не удалось распаковать: \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

struct VoiceModelError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// Для архива с закреплённой SHA-256 известен и точный размер.
/// У ответа без Content-Length ограничиваем только фактически полученные байты.
enum VoiceArchiveSize {
    static func mismatch(expected: Int64, reported: Int64, received: Int64, status: Int?) -> Bool {
        guard status == 200, expected > 0 else { return false }
        return received > expected || (reported > 0 && reported != expected)
    }
}

/// Загрузка одного файла с прогрессом и отменой через отмену задачи.
private final class ModelDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let expectedBytes: Int64
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private var sizeMismatch = false
    private var moveError: Error?
    private var status = 0

    private init(destination: URL, expectedBytes: Int64, onProgress: @escaping @Sendable (Double) -> Void) {
        self.destination = destination
        self.expectedBytes = expectedBytes
        self.onProgress = onProgress
    }

    static func download(_ url: URL, to destination: URL, expectedBytes: Int64,
                         onProgress: @escaping @Sendable (Double) -> Void) async throws {
        let worker = ModelDownloader(destination: destination, expectedBytes: expectedBytes, onProgress: onProgress)
        let session = URLSession(configuration: .ephemeral, delegate: worker, delegateQueue: nil)
        let task = session.downloadTask(with: url)
        defer { session.finishTasksAndInvalidate() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                worker.continuation = c
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard !sizeMismatch else { return }
        if VoiceArchiveSize.mismatch(expected: expectedBytes, reported: totalBytesExpectedToWrite,
                                     received: totalBytesWritten, status: (downloadTask.response as? HTTPURLResponse)?.statusCode) {
            sizeMismatch = true
            downloadTask.cancel()
            return
        }
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedBytes
        onProgress(min(1, Double(totalBytesWritten) / Double(max(total, 1))))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, !sizeMismatch else { return }
        // Файл во временной папке удаляется сразу после возврата из метода — переносим здесь.
        do {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
        } catch {
            moveError = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let c = continuation
        continuation = nil
        if sizeMismatch {
            c?.resume(throwing: VoiceModelError("Размер архива изменился. Загрузка остановлена. Проверь обновления «Голоса»."))
        } else if let error {
            // Отмена приходит как NSURLErrorCancelled — превращаем в отмену задачи.
            if (error as? URLError)?.code == .cancelled { c?.resume(throwing: CancellationError()) }
            else { c?.resume(throwing: error) }
        } else if status != 200 {
            c?.resume(throwing: VoiceModelError("Сервер ответил \(status)"))
        } else if let moveError {
            c?.resume(throwing: moveError)
        } else {
            c?.resume()
        }
    }
}
