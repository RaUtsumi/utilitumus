import Foundation

struct BrightnessDisplay: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let name: String
    let builtin: Bool
    var level: Int
}

struct BrightnessState: Codable, Equatable, Sendable {
    static let range = 10...100
    var displays: [BrightnessDisplay] = []
    var paused = false

    var summary: String {
        if paused { return "Затемнение на паузе" }
        if displays.isEmpty { return "Нет экранов" }
        return displays.map { "\($0.level)%" }.joined(separator: " · ")
    }

    @discardableResult
    mutating func apply(_ action: BrightnessAction) -> Bool {
        switch action {
        case let .pause(value):
            paused = value
            return true
        case let .set(id, level):
            guard Self.range.contains(level), displays.contains(where: { id == "all" || $0.id == id }) else { return false }
            for i in displays.indices where id == "all" || displays[i].id == id {
                displays[i].level = level
            }
        case .darker, .lighter:
            for i in displays.indices {
                displays[i].level = min(100, max(10, displays[i].level + (action == .darker ? -10 : 10)))
            }
        }
        paused = false
        return true
    }
}

enum BrightnessAction: Codable, Equatable, Sendable {
    case set(id: String, level: Int)
    case pause(value: Bool)
    case darker, lighter

    init(from decoder: Decoder) throws {
        let wire = try LinkActionFields(from: decoder)
        switch wire.name {
        case "set":
            try wire.fields("id", "level")
            let level = try wire.field("level", Int.self)
            guard BrightnessState.range.contains(level) else { throw wire.refuse() }
            self = .set(id: try wire.field("id"), level: level)
        case "pause": try wire.fields("value"); self = .pause(value: try wire.field("value"))
        case "darker": try wire.none(); self = .darker
        case "lighter": try wire.none(); self = .lighter
        default: throw wire.refuse()
        }
    }
}
