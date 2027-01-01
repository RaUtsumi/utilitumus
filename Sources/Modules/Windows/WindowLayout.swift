import Foundation

/// Координаты Accessibility. Ноль находится в левом верхнем углу основного экрана.
enum WindowLayout {
    static func matches(_ actual: CGRect?, _ requested: CGRect) -> Bool {
        guard let actual else { return false }
        return abs(actual.minX - requested.minX) <= 2 && abs(actual.minY - requested.minY) <= 2
            && abs(actual.width - requested.width) <= 2 && abs(actual.height - requested.height) <= 2
    }

    static func flip(_ rect: CGRect, top: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
    }

    static func groupIncludes(_ frame: CGRect, display: CGRect) -> Bool {
        display.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    static func screen(_ rect: CGRect, in screens: [CGRect]) -> Int {
        screens.indices.max { a, b in
            let ra = rect.intersection(screens[a]), rb = rect.intersection(screens[b])
            return ra.width * ra.height < rb.width * rb.height
        } ?? 0
    }

    /// NSScreen начинает с основного монитора, независимо от его положения на столе.
    /// Нумерацию display1…9 оставляем системной.
    static func neighbor(of index: Int, in screens: [CGRect], forward: Bool, wrap: Bool) -> Int? {
        guard screens.count > 1, screens.indices.contains(index) else { return nil }
        let order = screens.indices.sorted {
            let a = screens[$0], b = screens[$1]
            return (a.midX, a.midY, $0) < (b.midX, b.midY, $1)
        }
        guard let current = order.firstIndex(of: index) else { return nil }
        let candidate = current + (forward ? 1 : -1)
        if order.indices.contains(candidate) { return order[candidate] }
        return wrap ? (forward ? order.first : order.last) : nil
    }

    static func repeatTarget(_ id: String, mode: WindowRepeat, index: Int, screens: [CGRect],
                             cycle: Int) -> (index: Int, cycle: Int) {
        let negative = ["left", "moveLeft", "up", "moveUp"].contains(id)
        let positive = ["right", "moveRight", "down", "moveDown"].contains(id)
        if mode == .adjacentOrSizes, negative || positive, screens.indices.contains(index) {
            let current = screens[index]
            let horizontal = ["left", "right", "moveLeft", "moveRight"].contains(id)
            // Сравниваем границы экранов, чтобы разная высота двух соседей
            // не превращала их в пару «сверху — снизу».
            let candidates = screens.indices.filter { other in
                let rect = screens[other]
                if horizontal {
                    return positive ? rect.minX >= current.maxX : rect.maxX <= current.minX
                }
                return positive ? rect.minY >= current.maxY : rect.maxY <= current.minY
            }
            func distance(_ other: Int) -> CGFloat {
                let rect = screens[other]
                return hypot(rect.midX - current.midX, rect.midY - current.midY)
            }
            if let next = candidates.min(by: { distance($0) < distance($1) }) { return (next, 0) }
            // За краем горизонтального ряда продолжаем с противоположного края.
            if id == "left" || id == "right" {
                let opposite = screens.indices.filter {
                    positive ? screens[$0].maxX <= current.minX : screens[$0].minX >= current.maxX
                }
                if let next = opposite.min(by: {
                    positive ? screens[$0].midX < screens[$1].midX : screens[$0].midX > screens[$1].midX
                }) { return (next, 0) }
            }
        }
        if mode == .cycle || mode == .adjacent,
           negative || positive,
           let next = neighbor(of: index, in: screens, forward: positive, wrap: mode == .cycle) {
            return (next, 0)
        }
        return (index, mode == .sizes || mode == .adjacentOrSizes ? (cycle + 1) % 3 : 0)
    }

    /// Учитываем текст заголовка и свободный фон верхней полосы, но не кнопки и вкладки.
    static func isTitle(_ point: CGPoint, in frame: CGRect, isWindowBackground: Bool, isTitleElement: Bool) -> Bool {
        guard frame.contains(point) else { return false }
        if isTitleElement { return true }
        return isWindowBackground && point.y - frame.minY < 24
    }

    static func zone(_ point: CGPoint, screen: CGRect, edge: Int, sixths: Bool = false) -> String? {
        guard screen.contains(point) else { return nil }
        let x = point.x - screen.minX, y = point.y - screen.minY
        let w = screen.width, h = screen.height, d = CGFloat(edge)
        let corner = max(60, d * 2)
        guard min(x, w - x, y, h - y) <= d else { return nil }
        if sixths && (y <= d || y >= h - d) && x >= corner && x < w - corner {
            return "grid-3-2-\((y <= d ? 0 : 3) + min(2, Int(x * 3 / w)))"
        }
        if y < corner || y > h - corner {
            if x < corner { return y < h / 2 ? "nw" : "sw" }
            if x > w - corner { return y < h / 2 ? "ne" : "se" }
        }
        if x <= d || x >= w - d {
            if y < min(h / 4, 2 * corner) { return "nearTop" }
            if y > h - min(h / 4, 2 * corner) { return "nearBottom" }
        }
        if x <= d { return "left" }
        if x >= w - d { return "right" }
        if y <= d { return "up" }
        return x < w / 3 ? "downLeft" : x > 2 * w / 3 ? "downRight" : "down"
    }

    static func fit(_ rect: CGRect, in area: CGRect) -> CGRect {
        let w = min(area.width, max(1, rect.width)), h = min(area.height, max(1, rect.height))
        return CGRect(x: max(area.minX, min(area.maxX - w, rect.minX)),
                      y: max(area.minY, min(area.maxY - h, rect.minY)), width: w, height: h)
    }

    static func tile(_ unit: CGRect, in area: CGRect, gap: Int) -> CGRect {
        let space = CGFloat(gap)
        let x = (unit.minX * (area.width + space)).rounded()
        let y = (unit.minY * (area.height + space)).rounded()
        return fit(CGRect(x: area.minX + x, y: area.minY + y,
                          width: max(1, (unit.maxX * (area.width + space)).rounded() - x - space),
                          height: max(1, (unit.maxY * (area.height + space)).rounded() - y - space)), in: area)
    }

    static func area(_ screen: CGRect, _ settings: WindowsSettings) -> CGRect {
        let inset = min(CGFloat(settings.margin), min(screen.width, screen.height) / 4)
        return screen.insetBy(dx: inset, dy: inset)
    }

    static func reserveStrip(in area: CGRect, settings: WindowsSettings) -> CGRect {
        let width = min(CGFloat(settings.stageStrip ?? 0), area.width / 2)
        return area.divided(atDistance: width, from: settings.stageRight == true ? .maxXEdge : .minXEdge).remainder
    }

    static func sidebar(in area: CGRect, settings: WindowsSettings) -> (panel: CGRect, remaining: CGRect) {
        let width = min(CGFloat(settings.todoWidth), area.width / 2)
        let portion = area.divided(atDistance: width, from: settings.todoRight ? .maxXEdge : .minXEdge)
        let gap = min(CGFloat(settings.gap), portion.remainder.width / 3)
        return (portion.slice, portion.remainder.divided(atDistance: gap, from: settings.todoRight ? .maxXEdge : .minXEdge).remainder)
    }

    static func interpolate(from: CGRect, to: CGRect, progress: CGFloat) -> CGRect {
        let factor = 1 - pow(1 - progress, 3)
        return CGRect(x: from.minX + (to.minX - from.minX) * factor, y: from.minY + (to.minY - from.minY) * factor,
                      width: from.width + (to.width - from.width) * factor, height: from.height + (to.height - from.height) * factor).integral
    }

    static func target(_ id: String, rect: CGRect, screen: CGRect, settings s: WindowsSettings, cycle: Int = 0) -> CGRect? {
        let a = area(screen, s)
        if var unit = WindowCommand.byID[id]?.unit {
            if cycle > 0 && ["left", "right", "up", "down", "nw", "ne", "sw", "se"].contains(id) {
                let ratio = cycle == 1 ? 2.0 / 3 : 1.0 / 3
                if unit.width == 0.5 { unit.origin.x = unit.minX > 0 ? 1 - ratio : 0; unit.size.width = ratio }
                else { unit.origin.y = unit.minY > 0 ? 1 - ratio : 0; unit.size.height = ratio }
            }
            return tile(unit, in: a, gap: s.gap)
        }
        var r = rect
        let step = CGFloat(s.step)
        switch id {
        case "height": r.origin.y = a.minY; r.size.height = a.height
        case "width": r.origin.x = a.minX; r.size.width = a.width
        case "center", "prominent", "almost", "custom":
            if id == "almost" { r.size = CGSize(width: a.width * 0.9, height: a.height * 0.9) }
            if id == "custom" { r.size = CGSize(width: a.width * CGFloat(s.width) / 100, height: a.height * CGFloat(s.height) / 100) }
            r.origin = CGPoint(x: a.midX - r.width / 2, y: a.minY + (a.height - r.height) * (id == "prominent" ? 0.33 : 0.5))
        case "moveLeft": r.origin.x = a.minX
        case "moveRight": r.origin.x = a.maxX - r.width
        case "moveUp": r.origin.y = a.minY
        case "moveDown": r.origin.y = a.maxY - r.height
        case _ where id.hasPrefix("bigger") || id.hasPrefix("smaller"):
            let delta = id.hasPrefix("bigger") ? step : -step
            let w = max(80, r.width + (id.hasSuffix("H") ? 0 : delta))
            let h = max(60, r.height + (id.hasSuffix("W") ? 0 : delta))
            r = CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h)
        case _ where id.hasPrefix("double") || id.hasPrefix("halve"):
            let ratio: CGFloat = id.hasPrefix("double") ? 2 : 0.5
            if id.hasSuffix("Left") || id.hasSuffix("Right") {
                r.size.width *= ratio
                if id.hasSuffix("Left") == (ratio > 1) { r.origin.x = rect.maxX - r.width }
            } else {
                r.size.height *= ratio
                if id.hasSuffix("Up") == (ratio > 1) { r.origin.y = rect.maxY - r.height }
            }
        default: return nil
        }
        return fit(r.integral, in: a)
    }

    static func half(_ rect: CGRect, in screen: CGRect, settings: WindowsSettings) -> String? {
        for id in ["left", "right"] {
            guard let ideal = target(id, rect: rect, screen: screen, settings: settings) else { continue }
            // AX может округлить границу при смене масштаба Retina.
            if abs(ideal.minX - rect.minX) <= 2, abs(ideal.minY - rect.minY) <= 2,
               abs(ideal.maxX - rect.maxX) <= 2, abs(ideal.maxY - rect.maxY) <= 2 { return id }
        }
        return nil
    }

    static func arrival(_ id: String) -> String {
        switch id {
        case "left", "previous": return "right"
        case "right", "next": return "left"
        default: return id
        }
    }

    static func monitorTransfer(_ id: String, rect: CGRect, from: CGRect, to: CGRect, settings: WindowsSettings) -> CGRect {
        if (id == "previous" || id == "next"), settings.preserveSize != true,
           from.maxX <= to.minX || to.maxX <= from.minX,
           half(rect, in: from, settings: settings) != nil,
           let frame = target(arrival(id), rect: rect, screen: to, settings: settings) {
            return frame
        }
        return transfer(rect, from: from, to: to, preserveSize: settings.preserveSize == true)
    }

    static func transfer(_ rect: CGRect, from: CGRect, to: CGRect, preserveSize: Bool = false) -> CGRect {
        if preserveSize {
            let x = (rect.midX - from.minX) / from.width
            let y = (rect.midY - from.minY) / from.height
            return fit(CGRect(x: (to.minX + x * to.width - rect.width / 2).rounded(),
                              y: (to.minY + y * to.height - rect.height / 2).rounded(),
                              width: rect.width, height: rect.height), in: to)
        }
        return fit(CGRect(x: to.minX + (rect.minX - from.minX) * to.width / from.width,
                   y: to.minY + (rect.minY - from.minY) * to.height / from.height,
                   width: rect.width * to.width / from.width, height: rect.height * to.height).integral, in: to)
    }

    static func group(_ id: String, index: Int, count: Int, screen: CGRect, settings: WindowsSettings) -> CGRect {
        let a = area(screen, settings)
        if id.hasPrefix("cascade") || id == "stack" {
            let step = id == "stack" ? 0 : min(28, min(a.width, a.height) / CGFloat(count * 3))
            let offset = step * CGFloat(index)
            let inset = step * CGFloat(count - 1)
            return CGRect(x: a.minX + offset, y: a.minY + offset, width: a.width - inset, height: a.height - inset)
        }
        let cols = id == "rows" ? 1 : id == "columns" ? count : Int(ceil(sqrt(Double(count))))
        let rows = (count + cols - 1) / cols
        let n = min(cols, count - index / cols * cols)
        let unit = CGRect(x: Double(index % cols) / Double(n), y: Double(index / cols) / Double(rows),
                          width: 1 / Double(n), height: 1 / Double(rows))
        return tile(unit, in: a, gap: settings.gap)
    }
}

/// Снимок для второго двойного щелчка не заменяет историю команды «Восстановить».
struct WindowZoomHistory<Key> {
    let matches: (Key, Key) -> Bool
    private var entries: [(window: Key, before: CGRect, full: CGRect)] = []

    init(matches: @escaping (Key, Key) -> Bool) { self.matches = matches }

    mutating func forget(_ window: Key) {
        entries.removeAll { matches(window, $0.window) }
    }

    mutating func removeAll() { entries.removeAll() }

    mutating func target(for window: Key, current: CGRect, full: CGRect) -> CGRect? {
        let saved = entries.first { matches(window, $0.window) }
        forget(window)
        if current == full {
            return saved?.full == current ? saved?.before : nil
        }
        entries.append((window, current, full))
        if entries.count > 256 { entries.removeFirst() }
        return full
    }
}

/// До первого движения второй щелчок может стать как разворотом, так и перетаскиванием.
struct WindowPress<Window> {
    var window: Window?
    var doubleClick = false

    mutating func dragged(snap: Bool) -> Window? {
        doubleClick = false
        return snap ? window : nil
    }
}
