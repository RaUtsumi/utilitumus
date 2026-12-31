import Foundation
import SwiftUI
import Carbon.HIToolbox

@main struct WindowsCheck {
    @MainActor static func main() throws {
        let settings = WindowsSettings()
        precondition(settings.valid)
        let previous = WindowShortcut(key: 123, flags: UInt32(cmdKey | optionKey))
        let next = WindowShortcut(key: 124, flags: UInt32(cmdKey | optionKey))
        guard settings.keys["previous"] == previous, settings.keys["next"] == next else {
            print("Expected ⌥⌘← / ⌥⌘→, got", settings.keys["previous"]!.label, settings.keys["next"]!.label)
            exit(1)
        }
        var spectacle = settings
        spectacle.keys = WindowShortcut.spectacle
        precondition(spectacle.valid && spectacle.keys.count == 16)
        precondition(spectacle.keys["left"] == previous && spectacle.keys["right"] == next)
        precondition(spectacle.keys["previous"]?.flags == UInt32(controlKey | optionKey | cmdKey))
        precondition(spectacle.keys["full"] == WindowShortcut(key: 3, flags: UInt32(optionKey | cmdKey)))
        precondition(settings.doubleClickTitle != true)
        let rectangleJSON = """
        {"bundleId":"com.knollsoft.Rectangle","version":"91","defaults":{"doubleClickTitle":true},"shortcuts":{
        "maximize":{"keyCode":3,"modifierFlags":1572864},
        "topLeftSixth":{"keyCode":122,"modifierFlags":0},
        "leftHalf":{"keyCode":8,"modifierFlags":0},
        "topRight":{"keyCode":1003,"modifierFlags":0},
        "bottomRight":{"keyCode":8,"modifierFlags":9437184},
        "unknown":{"keyCode":8,"modifierFlags":1572864}}}
        """
        let imported = RectangleShortcuts(Data(rectangleJSON.utf8))!
        let merged = imported.merging(into: settings)!
        precondition(imported.keys.count == 2 && imported.skipped == 4)
        precondition(merged.keys["full"] == spectacle.keys["full"] && merged.keys["grid-3-2-0"]?.key == 122)
        precondition(merged.keys["previous"] == previous && merged.doubleClickTitle == nil)
        var conflict = settings
        conflict.keys["center"] = spectacle.keys["full"]
        precondition(imported.merging(into: conflict) == nil)
        precondition(RectangleShortcuts(Data(rectangleJSON.replacingOccurrences(of: "com.knollsoft.Rectangle", with: "unknown").utf8)) == nil)
        let duplicate = rectangleJSON.replacingOccurrences(of: "\"unknown\":{\"keyCode\":8", with: "\"bottomHalf\":{\"keyCode\":3")
        precondition(RectangleShortcuts(Data(duplicate.utf8)) == nil)
        precondition(RectangleShortcuts(Data(repeating: 0, count: 65537)) == nil)
        var legacy = settings
        legacy.keys["previous"]!.flags |= UInt32(controlKey)
        legacy.keys["next"]!.flags |= UInt32(controlKey)
        legacy.repeatSizes = false
        precondition(legacy.repetition == .none)
        var custom = legacy
        custom.keys["full"] = previous
        custom.keys["next"] = nil
        custom.migrateMonitorKeys()
        precondition(custom.valid && custom.keys["previous"] == legacy.keys["previous"])
        precondition(custom.keys["next"] == nil && custom.keys["full"] == previous)
        custom.keys["previous"] = WindowShortcut(key: 122, flags: 0)
        custom.migrateMonitorKeys()
        precondition(custom.keys["previous"]?.key == 122)
        let area = CGRect(x: -1440, y: -50, width: 1440, height: 900)
        let other = CGRect(x: 0, y: 25, width: 1920, height: 1080)
        let start = CGRect(x: -1100, y: 50, width: 630, height: 320)
        let topPoint = CGPoint(x: start.midX, y: start.minY + 12)
        precondition(WindowLayout.isTitle(topPoint, in: start, isWindowBackground: true, isTitleElement: false))
        precondition(WindowLayout.isTitle(topPoint, in: start, isWindowBackground: false, isTitleElement: true))
        precondition(!WindowLayout.isTitle(topPoint, in: start, isWindowBackground: false, isTitleElement: false))
        precondition(!WindowLayout.isTitle(CGPoint(x: start.midX, y: start.midY), in: start, isWindowBackground: true, isTitleElement: false))
        precondition(!WindowLayout.isTitle(.zero, in: start, isWindowBackground: true, isTitleElement: true))
        let flipped = WindowLayout.flip(area, top: 900)
        precondition(WindowLayout.flip(flipped, top: 900) == area)
        precondition(WindowLayout.screen(start, in: [other, area]) == 1)
        precondition(WindowLayout.transfer(area, from: area, to: other) == other)
        let rightScreen = CGRect(x: 1920, y: 40, width: 1000, height: 840)
        let screens = [other, area, rightScreen]
        precondition(WindowLayout.neighbor(of: 0, in: screens, forward: false, wrap: true) == 1)
        precondition(WindowLayout.neighbor(of: 0, in: screens, forward: true, wrap: true) == 2)
        precondition(WindowLayout.neighbor(of: 1, in: screens, forward: false, wrap: true) == 2)
        precondition(WindowLayout.neighbor(of: 1, in: screens, forward: false, wrap: false) == nil)
        precondition(WindowLayout.neighbor(of: 0, in: [area], forward: false, wrap: true) == nil)
        precondition(WindowLayout.neighbor(of: 0, in: [area, area.offsetBy(dx: 0, dy: 900)], forward: true, wrap: false) == 1)
        let onB = WindowLayout.transfer(start, from: area, to: other)
        var zoom = WindowZoomHistory<Int>(matches: ==)
        precondition(zoom.target(for: 1, current: onB, full: other) == other)
        precondition(zoom.target(for: 2, current: start, full: area) == area)
        precondition(zoom.target(for: 1, current: other, full: other) == onB)
        precondition(zoom.target(for: 2, current: area, full: area) == start)
        precondition(zoom.target(for: 1, current: onB, full: other) == other)
        zoom.forget(1)
        precondition(zoom.target(for: 1, current: other, full: other) == nil)
        var press = WindowPress(window: onB, doubleClick: true)
        precondition(press.dragged(snap: true) == onB && !press.doubleClick)
        press.doubleClick = true
        precondition(press.dragged(snap: false) == nil && !press.doubleClick)
        let kept = WindowLayout.transfer(start, from: area, to: other, preserveSize: true)
        precondition(kept.size == start.size && other.contains(kept))
        precondition(WindowLayout.transfer(other, from: other, to: area, preserveSize: true) == area)
        precondition(WindowLayout.repeatTarget("left", mode: .adjacent, index: 0, screens: screens, cycle: 0) == (1, 0))
        precondition(WindowLayout.repeatTarget("moveRight", mode: .cycle, index: 2, screens: screens, cycle: 0) == (1, 0))
        precondition(WindowLayout.repeatTarget("left", mode: .adjacentOrSizes, index: 1, screens: screens, cycle: 0) == (1, 1))
        precondition(WindowLayout.repeatTarget("right", mode: .none, index: 0, screens: screens, cycle: 0) == (0, 0))
        for i in 0..<6 {
            let point = CGPoint(x: -1200 + 480 * (i % 3), y: i < 3 ? -49 : 849)
            let zone = WindowLayout.zone(point, screen: area, edge: 12, sixths: true)
            precondition(zone == "grid-3-2-\(i)" && WindowCommand.byID[zone!]?.unit != nil)
        }
        precondition(WindowLayout.zone(CGPoint(x: -1439, y: -44), screen: area, edge: 12) == "nw")
        precondition(WindowLayout.zone(CGPoint(x: -1200, y: 849), screen: area, edge: 12) == "downLeft")
        precondition(WindowLayout.zone(CGPoint(x: -900, y: 440), screen: area, edge: 12) == nil)
        precondition(WindowLayout.zone(CGPoint(x: -1439, y: 35), screen: area, edge: 12) == "nearTop")
        precondition(WindowLayout.zone(CGPoint(x: -2, y: 770), screen: area, edge: 12) == "nearBottom")
        precondition(Set(WindowsSettings.zones) == Set(settings.zones.keys))
        var options = settings
        options.stageStrip = 100
        precondition(WindowLayout.reserveStrip(in: area, settings: options).minX == area.minX + 100)
        let stripWindow = CGRect(x: area.minX, y: area.minY, width: 150, height: 300)
        let usable = WindowLayout.reserveStrip(in: area, settings: options)
        precondition(WindowLayout.groupIncludes(stripWindow, display: area))
        precondition(!WindowLayout.groupIncludes(stripWindow, display: usable))
        precondition(!WindowLayout.groupIncludes(stripWindow, display: other))
        let grouped = WindowLayout.group("tile", index: 0, count: 2, screen: usable, settings: options)
        precondition(grouped.minX == area.minX + 100 && usable.contains(grouped))
        options.stageRight = true
        precondition(WindowLayout.reserveStrip(in: area, settings: options).maxX == area.maxX - 100)
        options.repetition = .cycle
        options.haptics = true
        options.doubleClickTitle = true
        options.animatePreview = true
        options.preserveSize = true
        options.snapSixths = true
        options.gap = 9
        options.margin = 11
        let left = WindowLayout.target("left", rect: start, screen: area, settings: options)!
        let right = WindowLayout.target("right", rect: start, screen: area, settings: options)!
        precondition(right.minX - left.maxX == 9 && left.minX == area.minX + 11 && right.maxX == area.maxX - 11)
        for item in WindowCommand.all where item.unit != nil {
            for cycle in 0...2 {
                let rect = WindowLayout.target(item.id, rect: start, screen: area, settings: options, cycle: cycle)!
                precondition(area.contains(rect) && !rect.isEmpty, item.id)
            }
        }
        precondition(WindowLayout.target("left", rect: start, screen: area, settings: settings, cycle: 1)?.width == 960)
        for count in 1...16 {
            for mode in ["tile", "rows", "columns"] {
                var tiles: [CGRect] = []
                for index in 0..<count {
                    let rect = WindowLayout.group(mode, index: index, count: count, screen: area, settings: options)
                    precondition(area.contains(rect) && !tiles.contains { $0.intersects(rect) })
                    tiles.append(rect)
                }
            }
        }
        options.animate = true
        options.todoApp = "local.utilitumus.test.sidebar"
        options.todoRight = true
        let pieces = WindowLayout.sidebar(in: area, settings: options)
        precondition(pieces.panel.maxX == area.maxX && pieces.panel.minX - pieces.remaining.maxX == 9)
        precondition(WindowLayout.interpolate(from: start, to: area, progress: 1) == area)
        options.keys["left"] = WindowShortcut(key: WindowShortcut.mouseBase + 3, flags: 0)
        precondition(options.valid && options.keys["left"]?.label == "Мышь 4")
        let roundTrip = try JSONDecoder().decode(WindowsSettings.self, from: LinkWire.encoded(options))
        precondition(roundTrip == options)
        Kit.defaults.set(LinkWire.encoded(legacy), forKey: "Windows.Settings.1")
        let module = WindowsModule()
        module.start()
        precondition(module.snapshot.settings.keys == settings.keys && module.snapshot.settings.repetition == .none)
        precondition(module.snapshot.extendedLayout == true)
        module.send(.configure(legacy))
        module.stop()
        module.start()
        precondition(module.snapshot.settings == legacy, "Explicit legacy bindings must survive restart")
        func run(_ action: WindowsAction) throws -> LinkReply<WindowsState> {
            try JSONDecoder().decode(LinkReply<WindowsState>.self, from: module.handle(LinkWire.encoded(action)))
        }
        let good = try run(.configure(options))
        precondition(good.error == nil && good.state.settings == options)
        var olderClient = legacy
        olderClient.gap = 12
        let updated = try run(.configure(olderClient))
        precondition(updated.state.settings.repetition == .cycle && updated.state.settings.stageStrip == 100)
        precondition(updated.state.settings.doubleClickTitle == true)
        precondition(updated.state.settings.gap == 12 && updated.state.settings.snapSixths == true)
        var exported = try JSONDecoder().decode(WindowsSettings.self, from: LinkWire.encoded(settings))
        exported.prepareImport(current: updated.state.settings)
        let reloaded = try run(.configure(exported)).state.settings
        precondition(reloaded.stageStrip == 0 && reloaded.snapSixths == false && reloaded.stageRight == false)
        precondition(reloaded.repetition == .sizes && reloaded.doubleClickTitle == true)
        precondition(reloaded.preserveSize == false && reloaded.animatePreview == false && reloaded.haptics == false)
        var importedWithTitle = options
        importedWithTitle.prepareImport(current: settings)
        precondition(importedWithTitle.doubleClickTitle != true && importedWithTitle.stageStrip == 100)
        _ = try run(.configure(options))
        module.stop()
        let otherModule = WindowsModule()
        otherModule.start()
        precondition(otherModule.snapshot.settings == options && !otherModule.snapshot.trusted)
        otherModule.stop()
        var invalid = options
        invalid.stageStrip = 401
        precondition(!invalid.valid)
        invalid = options
        invalid.keys["left"] = options.keys["right"]
        precondition(!invalid.valid)
        invalid = options
        invalid.zones["nw"] = "undoAll"
        precondition(!invalid.valid)
        invalid.gap = -1
        let refusal = try run(.configure(invalid))
        precondition(refusal.error != nil && refusal.state.settings == options)
        let unknown = try run(.execute("unsupported"))
        precondition(unknown.error != nil)
        let malformed = try JSONDecoder().decode(LinkReply<WindowsState>.self, from: module.handle(Data("{}".utf8)))
        precondition(malformed.error != nil)
        print("OK · \(WindowCommand.all.count) команд, сетки, зазоры, мониторы, зоны, XPC, JSON, кнопки мыши, анимация, боковая панель, изоляция")
    }
}
