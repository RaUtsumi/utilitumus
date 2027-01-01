import CoreGraphics

/// Коррекция применяется к выходу дисплея, включая кадры анимации смены Spaces.
struct BrightnessGamma {
    struct Table {
        let red: [Float]
        let green: [Float]
        let blue: [Float]

        static func read(_ display: CGDirectDisplayID) -> Table? {
            let size = CGDisplayGammaTableCapacity(display)
            guard (2...65536).contains(size) else { return nil }
            var r = [Float](repeating: 0, count: Int(size)), g = r, b = r
            var count: UInt32 = 0
            guard CGGetDisplayTransferByTable(display, size, &r, &g, &b, &count) == .success,
                  count >= 2, count <= size else { return nil }
            let n = Int(count)
            guard [r, g, b].allSatisfy({ $0.prefix(n).allSatisfy { (0...1).contains($0) } }),
                  max(r[n-1], g[n-1], b[n-1]) > 0 else { return nil }
            return Table(red: Array(r.prefix(n)), green: Array(g.prefix(n)), blue: Array(b.prefix(n)))
        }

        func scaled(_ level: Int) -> Table {
            let scale = Float(level) / 100
            return Table(red: red.map { $0 * scale }, green: green.map { $0 * scale }, blue: blue.map { $0 * scale })
        }

        func matches(_ other: Table) -> Bool {
            func close(_ a: [Float], _ b: [Float]) -> Bool {
                a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 0.002 }
            }
            return close(red, other.red) && close(green, other.green) && close(blue, other.blue)
        }

        func write(_ display: CGDirectDisplayID) -> Bool {
            CGSetDisplayTransferByTable(display, UInt32(red.count), red, green, blue) == .success
        }
    }

    let display: CGDirectDisplayID
    private var original: Table?
    private var applied: Table?

    init(display: CGDirectDisplayID) { self.display = display }

    mutating func set(_ level: Int) -> Bool {
        guard let current = Table.read(display) else { return applied != nil }
        // Смена профиля дисплея может заменить таблицу. Не умножаем собственную коррекцию повторно.
        if applied?.matches(current) != true {
            original = current
            applied = nil
        }
        guard let original else { return false }
        let target = original.scaled(level)
        if target.matches(current) { return true }
        guard target.write(display) else { return applied != nil }
        applied = target
        if let actual = Table.read(display) {
            if actual.matches(original) {
                applied = nil
                return false
            }
            applied = actual
        }
        return true
    }

    func restore() {
        // Не затирать более свежую коррекцию другого приложения или смену профиля.
        guard let applied, let current = Table.read(display), current.matches(applied) else { return }
        _ = original?.write(display)
    }
}
