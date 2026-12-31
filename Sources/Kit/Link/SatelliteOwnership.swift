import Foundation

/// Общая для двух способов запуска блокировка. Файл не удаляем: при замене inode
/// новый процесс взял бы другую блокировку. Ядро освободит её и при аварийном выходе.
final class SatelliteOwnership {
    private let descriptor: Int32

    /// Автономная копия и установщик исключают друг друга. Служба в этом
    /// замке не участвует, чтобы установщик мог дождаться её ответа.
    static func standalone(label: String, directory: URL? = nil) throws -> SatelliteOwnership {
        let library = directory ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return try SatelliteOwnership(at: library.appendingPathComponent(".\(label).standalone.lock"))
    }

    init(at file: URL) throws {
        let fd = open(file.path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        descriptor = fd
    }

    func acquire() throws -> Bool {
        if flock(descriptor, LOCK_EX | LOCK_NB) == 0 { return true }
        if errno == EWOULDBLOCK { return false }
        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
    }

    deinit { close(descriptor) }
}
