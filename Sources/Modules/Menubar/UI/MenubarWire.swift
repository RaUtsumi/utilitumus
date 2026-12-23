import Foundation

struct MenubarEntry: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let hidden: Bool
}

struct MenubarState: Codable, Sendable, Equatable {
    var trusted = false
    var collapsed = false
    var busy = false
    var entries: [MenubarEntry] = []
    var notice: String?
}

enum MenubarMove: String, Codable, Sendable { case left, right, hide, show }

enum MenubarAction: Codable, Sendable, Equatable {
    case requestAccess, refresh, toggle
    case move(id: String, direction: MenubarMove)

    init(from decoder: Decoder) throws {
        let wire = try LinkActionFields(from: decoder)
        switch wire.name {
        case "requestAccess": try wire.none(); self = .requestAccess
        case "refresh": try wire.none(); self = .refresh
        case "toggle": try wire.none(); self = .toggle
        case "move":
            try wire.fields("id", "direction")
            self = .move(id: try wire.field("id"), direction: try wire.field("direction"))
        default: throw wire.refuse()
        }
    }
}

extension Array where Element == MenubarEntry {
    func neighbor(of entry: MenubarEntry, direction: MenubarMove) -> MenubarEntry? {
        guard let index = firstIndex(of: entry), direction == .left || direction == .right else { return nil }
        let next = index + (direction == .left ? -1 : 1)
        guard indices.contains(next), self[next].hidden == entry.hidden else { return nil }
        return self[next]
    }
}
