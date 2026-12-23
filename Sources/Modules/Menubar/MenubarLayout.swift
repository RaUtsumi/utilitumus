import Foundation

/// Координаты Quartz, начало в левом верхнем углу основного дисплея.
struct MenubarIcon: Sendable, Equatable {
    let id: String
    let pid: Int32
    let name: String
    let frame: CGRect
}

struct MenubarLayout: Sendable {
    let rail: CGRect
    let divider: CGRect
    let icons: [MenubarIcon]

    /// Восстановление при запуске проходит ту же проверку, что и кнопка.
    static func canCollapse(divider: CGRect, arrow: CGRect, available: CGRect) -> Bool {
        !divider.isEmpty && !arrow.isEmpty && divider.maxX <= arrow.minX &&
            available.contains(CGPoint(x: divider.midX, y: divider.midY)) &&
            available.contains(CGPoint(x: arrow.midX, y: arrow.midY))
    }

    var entries: [MenubarEntry] {
        icons.map { MenubarEntry(id: $0.id, name: $0.name, hidden: $0.frame.midX < divider.midX) }
    }

    struct Drag {
        let icon: MenubarIcon
        let destination: CGPoint
        let direction: MenubarMove
        let neighborID: String?

        func succeeded(in layout: MenubarLayout) -> Bool {
            let rows = layout.entries
            guard let index = rows.firstIndex(where: { $0.id == icon.id }) else { return false }
            switch direction {
            case .hide: return rows[index].hidden
            case .show: return !rows[index].hidden
            case .left, .right:
                guard let other = rows.firstIndex(where: { $0.id == neighborID }),
                      rows[other].hidden == rows[index].hidden else { return false }
                return direction == .left ? index < other : index > other
            }
        }
    }

    func drag(id: String, direction: MenubarMove) -> Drag? {
        guard let icon = icons.first(where: { $0.id == id }),
              let entry = entries.first(where: { $0.id == id }) else { return nil }
        let neighbor = entries.neighbor(of: entry, direction: direction)
        let target: CGRect
        switch direction {
        case .hide, .show:
            guard entry.hidden == (direction == .show) else { return nil }
            target = divider
        case .left, .right:
            guard let adjacent = icons.first(where: { $0.id == neighbor?.id }) else { return nil }
            target = adjacent.frame
        }
        // Не бросать значок в вырез, за край дисплея или на второй экран.
        let x = direction == .left || direction == .hide ? target.minX + 1 : target.maxX - 1
        let point = CGPoint(x: x, y: icon.frame.midY)
        guard rail.contains(point), rail.contains(CGPoint(x: icon.frame.midX, y: icon.frame.midY)),
              rail.contains(CGPoint(x: divider.midX, y: divider.midY)) else { return nil }
        return Drag(icon: icon, destination: point, direction: direction, neighborID: neighbor?.id)
    }
}
