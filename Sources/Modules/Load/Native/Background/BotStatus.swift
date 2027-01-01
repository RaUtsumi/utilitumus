import Foundation

// Защита процессов бота по замеру «Нагрузки»: процессы, дерево и launchd берутся из снимка.

extension BotRegistry {
    /// Главные процессы бота: pid его меток launchd, запущенные .app с его bundle id и процессы из `watch_dir`.
    static func pids(of spec: BotSpec, procs: [Int32: LoadProcess], launchd: [String: Int32?]) -> [Int32] {
        var out = Set<Int32>()
        for label in spec.launchd {
            if let outer = launchd[label], let pid = outer, procs[pid] != nil { out.insert(pid) }
        }
        if !spec.bundleIDs.isEmpty {
            for p in procs.values where p.exe.contains(".app/Contents/MacOS/") {
                if let id = bundleID(ofExe: p.exe), spec.bundleIDs.contains(id) { out.insert(p.pid) }
            }
        }
        if let dir = spec.watchDir {
            for p in procs.values where p.cwd == dir && isRuntime(exe: p.exe, cwd: dir) { out.insert(p.pid) }
        }
        return out.sorted()
    }

    /// pid → причина: защищаем процессы ботов со всеми потомками
    /// (kill агента с KeepAlive — это перезапуск, а не остановка).
    static func fence(_ bots: [BotSpec], procs: [Int32: LoadProcess], tree: ProcessTree, launchd: [String: Int32?]) -> [Int32: String] {
        var out: [Int32: String] = [:]
        for b in bots {
            for main in pids(of: b, procs: procs, launchd: launchd) {
                for q in tree.subtree(of: main) where out[q] == nil { out[q] = "процесс бота \(b.id) защищён" }
            }
        }
        return out
    }
}
