import AppKit

/// Читаем только клавиши из экспортированного RectangleConfig.json. Поля defaults не применяются.
struct RectangleShortcuts {
    private struct Export: Decodable {
        struct Shortcut: Decodable {
            let keyCode: UInt32
            let modifierFlags: UInt
        }
        let bundleId: String
        let version: String
        let shortcuts: [String: Shortcut]
    }

    private static let command: [String: String] = [
        "leftHalf": "left", "rightHalf": "right", "topHalf": "up", "bottomHalf": "down",
        "topLeft": "nw", "topRight": "ne", "bottomLeft": "sw", "bottomRight": "se",
        "maximize": "full", "maximizeHeight": "height", "almostMaximize": "almost",
        "center": "center", "centerHalf": "halfCenter", "restore": "restore",
        "previousDisplay": "previous", "nextDisplay": "next", "larger": "bigger", "smaller": "smaller",
        "moveLeft": "moveLeft", "moveRight": "moveRight", "moveUp": "moveUp", "moveDown": "moveDown",
        "firstThird": "first", "centerThird": "middle", "lastThird": "last",
        "firstTwoThirds": "twoLeft", "centerTwoThirds": "twoCenter", "lastTwoThirds": "twoRight",
        "firstThreeFourths": "threeLeft", "centerThreeFourths": "threeCenter", "lastThreeFourths": "threeRight",
        "firstFourth": "grid-4-1-0", "secondFourth": "grid-4-1-1",
        "thirdFourth": "grid-4-1-2", "lastFourth": "grid-4-1-3",
        "topLeftSixth": "grid-3-2-0", "topCenterSixth": "grid-3-2-1", "topRightSixth": "grid-3-2-2",
        "bottomLeftSixth": "grid-3-2-3", "bottomCenterSixth": "grid-3-2-4", "bottomRightSixth": "grid-3-2-5"
    ]

    let keys: [String: WindowShortcut]
    let skipped: Int

    init?(_ data: Data) {
        guard data.count <= 65536,
              let value = try? JSONDecoder().decode(Export.self, from: data),
              value.bundleId == "com.knollsoft.Rectangle", !value.version.isEmpty else { return nil }
        var imported: [String: WindowShortcut] = [:]
        let allowed: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
        for (name, entry) in value.shortcuts {
            let flags = NSEvent.ModifierFlags(rawValue: entry.modifierFlags)
            guard let id = Self.command[name], flags.subtracting(allowed).isEmpty else { continue }
            let key = WindowShortcut(key: entry.keyCode, flags: VoiceHotKey.carbonModifiers(flags))
            guard VoiceHotKey.isAcceptable(keyCode: key.key, modifiers: key.flags) else { continue }
            imported[id] = key
        }
        guard !imported.isEmpty, Set(imported.values).count == imported.count else { return nil }
        keys = imported
        skipped = value.shortcuts.count - keys.count
    }

    func merging(into settings: WindowsSettings) -> WindowsSettings? {
        var result = settings
        result.keys.merge(keys) { _, imported in imported }
        return result.valid ? result : nil
    }
}
