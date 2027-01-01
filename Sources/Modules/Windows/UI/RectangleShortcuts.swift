import AppKit

/// Explicit, non-system preferences from RectangleConfig.json.
struct RectangleShortcuts {
    private struct Export: Decodable {
        struct Shortcut: Decodable {
            let keyCode: Int
            let modifierFlags: UInt
        }
        let bundleId: String
        let version: String
        let shortcuts: [String: Shortcut]
    }

    static let command: [String: String] = {
        var map = [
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
            "bottomLeftSixth": "grid-3-2-3", "bottomCenterSixth": "grid-3-2-4", "bottomRightSixth": "grid-3-2-5",
            "topLeftNinth": "grid-3-3-0", "topCenterNinth": "grid-3-3-1", "topRightNinth": "grid-3-3-2",
            "middleLeftNinth": "grid-3-3-3", "middleCenterNinth": "grid-3-3-4", "middleRightNinth": "grid-3-3-5",
            "bottomLeftNinth": "grid-3-3-6", "bottomCenterNinth": "grid-3-3-7", "bottomRightNinth": "grid-3-3-8",
            "topLeftEighth": "grid-4-2-0", "topCenterLeftEighth": "grid-4-2-1",
            "topCenterRightEighth": "grid-4-2-2", "topRightEighth": "grid-4-2-3",
            "bottomLeftEighth": "grid-4-2-4", "bottomCenterLeftEighth": "grid-4-2-5",
            "bottomCenterRightEighth": "grid-4-2-6", "bottomRightEighth": "grid-4-2-7",
            "displayOne": "display1", "displayTwo": "display2", "displayThree": "display3",
            "displayFour": "display4", "displayFive": "display5", "displaySix": "display6",
            "displaySeven": "display7", "displayEight": "display8", "displayNine": "display9",
            "tileAll": "tile", "tileRows": "rows", "tileColumns": "columns", "reverseAll": "undoAll",
            "cascadeAll": "cascade", "cascadeActiveApp": "cascadeApp",
            "cycleStackedWindows": "cycle", "cycleStackedWindowsBackward": "back"
        ]
        map.merge([
            "centerProminently": "prominent", "tileActiveApp": "tileApp", "stackAll": "stack",
            "largerWidth": "biggerW", "smallerWidth": "smallerW", "largerHeight": "biggerH", "smallerHeight": "smallerH",
            "topVerticalThird": "top", "middleVerticalThird": "mid", "bottomVerticalThird": "bottom",
            "topVerticalTwoThirds": "twoTop", "bottomVerticalTwoThirds": "twoBottom"
        ]) { old, _ in old }
        for direction in ["Left", "Right", "Up", "Down"] {
            let axis = direction == "Left" || direction == "Right" ? "Width" : "Height"
            for verb in ["double", "halve"] { map[verb + axis + direction] = verb + direction }
        }
        for (suffix, rows) in [("Twelfth", ["top", "middle", "bottom"]),
                               ("Sixteenth", ["top", "upperMiddle", "lowerMiddle", "bottom"])] {
            for (y, row) in rows.enumerated() {
                for (x, column) in ["Left", "CenterLeft", "CenterRight", "Right"].enumerated() {
                    map[row + column + suffix] = "grid-4-\(rows.count)-\(4 * y + x)"
                }
            }
        }
        let order = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh"]
        for (suffix, count) in [("VerticalSixth", 6), ("VerticalEighth", 8)] {
            for i in 0..<count { map[(i == count - 1 ? "last" : order[i]) + suffix] = "grid-1-\(count)-\(i)" }
        }
        return map
    }()

    // A Rectangle URL is accepted as a local CLI argument, never registered
    // as the system handler. Only single-window placement actions are allowed.
    static func placement(_ argument: String) -> String? {
        var id = argument
        if argument.contains(":") {
            guard let parts = URLComponents(string: argument), parts.scheme == "rectangle",
                  parts.host == "execute-action", parts.path.isEmpty, parts.user == nil, parts.password == nil,
                  parts.port == nil, parts.fragment == nil, let query = parts.queryItems, query.count == 1,
                  query[0].name == "name", let name = query[0].value,
                  name.range(of: "^[a-z0-9]+(-[a-z0-9]+)*$", options: .regularExpression) != nil else { return nil }
            let words = name.split(separator: "-")
            guard let first = words.first else { return nil }
            let key = String(first) + words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
            guard let mapped = command[key] else { return nil }
            id = mapped
        }
        guard let action = WindowCommand.byID[id], action.unit != nil ||
                ["next", "previous", "center", "restore", "almost", "height", "width", "bigger", "smaller"].contains(id)
                || ["display", "double", "halve", "bigger", "smaller", "move"].contains(where: { id.hasPrefix($0) }) || id == "prominent" else { return nil }
        return id
    }

    let options: [String: Int]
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
            guard let code = UInt32(exactly: entry.keyCode) else { continue }
            let mouse = (0xffc2...0xffdf).contains(code)
            let key = WindowShortcut(key: mouse ? WindowShortcut.mouseBase + (code - 0xffc0) : code,
                                     flags: VoiceHotKey.carbonModifiers(flags))
            guard mouse || VoiceHotKey.isAcceptable(keyCode: key.key, modifiers: key.flags) else { continue }
            imported[id] = key
        }
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let defaults = root?["defaults"] as? [String: Any] ?? [:]
        var supported: [String: Int] = [:]
        for (key, raw) in defaults {
            guard let fields = raw as? [String: Any], fields.count == 1 else { continue }
            switch key {
            case "windowSnapping", "unsnapRestore", "moveCursor", "experimentalWindowAnimations":
                if let value = fields["bool"] as? NSNumber, CFGetTypeID(value) == CFBooleanGetTypeID() {
                    supported[key] = value.intValue
                }
            case "gapSize", "widthStepSize":
                if let value = fields["float"] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
                   let n = Int(exactly: value.doubleValue), (key == "gapSize" ? 0...64 : 5...200).contains(n) {
                    supported[key] = n
                }
            default: continue
            }
        }
        options = supported
        guard !imported.isEmpty || !options.isEmpty, Set(imported.values).count == imported.count else { return nil }
        keys = imported
        skipped = value.shortcuts.count - keys.count + defaults.count - options.count
    }

    func merging(into settings: WindowsSettings) -> WindowsSettings? {
        var result = settings
        result.keys.merge(keys) { _, imported in imported }
        if let n = options["gapSize"] { result.gap = n }
        if let n = options["widthStepSize"] { result.step = n }
        if let n = options["windowSnapping"] { result.snap = n != 0 }
        if let n = options["unsnapRestore"] { result.restoreDrag = n != 0 }
        if let n = options["moveCursor"] { result.follow = n != 0 }
        if let n = options["experimentalWindowAnimations"] { result.animate = n != 0 }
        return result.valid ? result : nil
    }
}
