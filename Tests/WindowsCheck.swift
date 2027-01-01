import Foundation
import SwiftUI
import Carbon.HIToolbox

@main struct WindowsCheck {
    @MainActor static func main() throws {
        let settings = WindowsSettings()
        precondition(settings.valid)
        let previous = WindowShortcut(key: 123, flags: UInt32(cmdKey | optionKey))
        let next = WindowShortcut(key: 124, flags: UInt32(cmdKey | optionKey))
        let chrome = "com.google.Chrome"
        for app in [chrome, "com.apple.Safari", "org.mozilla.firefox", "com.apple.finder"] {
            let active = settings.activeKeys(for: app)
            precondition(active["next"] == WindowShortcut.spectacle["next"])
            precondition(active["previous"] == WindowShortcut.spectacle["previous"])
            precondition(!active.values.contains(previous) && !active.values.contains(next))
        }
        var profiles = settings
        precondition(profiles.assign(settings.keys["left"], to: "right", in: "") == "left")
        precondition(profiles == settings)
        precondition(profiles.assign(next, to: "next", in: "com.example.Editor") == nil)
        precondition(profiles.activeKeys(for: "com.example.Editor")["next"] == next)
        precondition(profiles.activeKeys(for: chrome) == settings.keys)
        precondition(profiles.assign(nil, to: "next", in: chrome) == nil)
        precondition(profiles.activeKeys(for: chrome)["next"] == nil)
        precondition(profiles.assign(next, to: "left", in: "com.example.Editor") == "next")
        var editedKeys = settings
        precondition(editedKeys.assign(next, to: "left", in: "") == nil)
        precondition(editedKeys.assign(nil, to: "left", in: chrome) == nil)
        precondition(editedKeys.assign(nil, to: "right", in: chrome) == nil)
        let global = editedKeys.resetShortcut(for: "left", in: chrome)
        precondition(global == next && editedKeys.assign(global, to: "left", in: chrome) == nil)
        precondition(editedKeys.activeKeys(for: chrome)["right"] == nil)
        let standard = editedKeys.resetShortcut(for: "left", in: "")
        precondition(standard == settings.keys["left"])
        precondition(editedKeys.assign(standard, to: "left", in: "") == nil)
        precondition(editedKeys.keys == settings.keys && editedKeys.activeKeys(for: chrome)["left"] == next)
        precondition(editedKeys.assign(standard, to: "right", in: chrome) == nil)
        let beforeConflict = editedKeys
        precondition(editedKeys.assign(editedKeys.resetShortcut(for: "left", in: chrome), to: "left", in: chrome) == "right")
        precondition(editedKeys == beforeConflict && editedKeys.valid)
        var oldHub = settings
        oldHub.keepLayoutOptions(from: profiles)
        precondition(oldHub.profiles == profiles.profiles)
        profiles.ignored = [chrome]
        precondition(profiles.activeKeys(for: chrome).isEmpty && profiles.valid)
        profiles.profiles?[chrome]?["left"] = settings.keys["right"]
        precondition(!profiles.valid)
        precondition(settings.statusCommands.starts(with: settings.menuCommands))
        precondition(settings.statusCommands.contains("next") && settings.statusCommands.count <= 16)
        precondition(Set(settings.statusCommands).count == settings.statusCommands.count)
        precondition(RectangleShortcuts.placement("rectangle://execute-action?name=left-half") == "left")
        precondition(RectangleShortcuts.placement("rectangle://execute-action?name=next-display") == "next")
        precondition(RectangleShortcuts.placement("previous") == "previous")
        for bad in ["tile", "todoLeft", "access", "rectangle://execute-action?name=tile-all", "rectangle://execute-action?name=left-half&name=right-half", "file:///tmp/file"] {
            precondition(RectangleShortcuts.placement(bad) == nil)
        }
        let expected = CGRect(x: -200, y: 23, width: 800, height: 900)
        precondition(WindowLayout.matches(expected.offsetBy(dx: 1, dy: -1), expected))
        precondition(!WindowLayout.matches(expected.insetBy(dx: 20, dy: 0), expected))
        precondition(!WindowLayout.matches(nil, expected))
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
        precondition(imported.keys.count == 2 && imported.skipped == 5)
        precondition(merged.keys["full"] == spectacle.keys["full"] && merged.keys["grid-3-2-0"]?.key == 122)
        precondition(merged.keys["previous"] == settings.keys["previous"] && merged.doubleClickTitle == nil)
        precondition(RectangleShortcuts.command.values.allSatisfy { WindowCommand.byID[$0] != nil })
        precondition(RectangleShortcuts.command["bottomRightTwelfth"] == "grid-4-3-11")
        precondition(RectangleShortcuts.command["lowerMiddleCenterLeftSixteenth"] == "grid-4-4-9")
        precondition(RectangleShortcuts.command["lastVerticalSixth"] == "grid-1-6-5")
        precondition(RectangleShortcuts.placement("rectangle://execute-action?name=double-width-left") == "doubleLeft")
        let mouseConfig = """
        {"bundleId":"com.knollsoft.Rectangle","version":"101","defaults":{"gapSize":{"float":9},"moveCursor":{"bool":true},"windowSnapping":{"bool":false},"launchOnLogin":{"bool":true},"widthStepSize":{"float":999}},
        "shortcuts":{"center":{"keyCode":65475,"modifierFlags":0},"maximize":{"keyCode":-1,"modifierFlags":0}}}
        """
        let mouseImport = RectangleShortcuts(Data(mouseConfig.utf8))!
        let applied = mouseImport.merging(into: settings)!
        precondition(applied.keys["center"]?.key == 1003 && applied.gap == 9 && applied.follow && !applied.snap)
        precondition(applied.step == settings.step && mouseImport.skipped == 3)
        let additionalCommands = """
        {"bundleId":"com.knollsoft.Rectangle","version":"101","shortcuts":{
        "middleCenterNinth":{"keyCode":122,"modifierFlags":0},
        "bottomCenterRightEighth":{"keyCode":120,"modifierFlags":0},
        "displayNine":{"keyCode":99,"modifierFlags":0},
        "tileRows":{"keyCode":118,"modifierFlags":0},
        "cascadeActiveApp":{"keyCode":96,"modifierFlags":0},
        "cycleStackedWindowsBackward":{"keyCode":97,"modifierFlags":0},
        "reverseAll":{"keyCode":98,"modifierFlags":0}}}
        """
        let more = RectangleShortcuts(Data(additionalCommands.utf8))!
        let mapped = more.merging(into: settings)!
        precondition(more.skipped == 0 && more.keys.count == 7)
        precondition(mapped.keys["grid-3-3-4"]?.key == 122 && mapped.keys["grid-4-2-6"]?.key == 120)
        precondition(mapped.keys["display9"]?.key == 99 && mapped.keys["rows"]?.key == 118)
        precondition(mapped.keys["cascadeApp"]?.key == 96 && mapped.keys["back"]?.key == 97)
        precondition(mapped.keys["undoAll"]?.key == 98)
        var conflict = settings
        conflict.keys["center"] = spectacle.keys["full"]
        precondition(imported.merging(into: conflict) == nil)
        precondition(RectangleShortcuts(Data(rectangleJSON.replacingOccurrences(of: "com.knollsoft.Rectangle", with: "unknown").utf8)) == nil)
        let duplicate = rectangleJSON.replacingOccurrences(of: "\"unknown\":{\"keyCode\":8", with: "\"bottomHalf\":{\"keyCode\":3")
        precondition(RectangleShortcuts(Data(duplicate.utf8)) == nil)
        precondition(RectangleShortcuts(Data(repeating: 0, count: 65537)) == nil)
        // Старт без сохранённого профиля на двух экранах разного размера.
        let fresh = WindowsModule()
        fresh.start()
        let mode = fresh.snapshot.settings.repetition
        let pair = [CGRect(x: 0, y: 30, width: 2560, height: 1410),
                    CGRect(x: 2560, y: 355, width: 1728, height: 1085)]
        let firstRight = CGRect(x: 1280, y: 30, width: 1280, height: 1410)
        let secondLeft = CGRect(x: 2560, y: 355, width: 864, height: 1085)
        let moved = WindowLayout.monitorTransfer("next", rect: firstRight, from: pair[0], to: pair[1], settings: settings)
        let edge = WindowLayout.repeatTarget("left", mode: mode, index: 0, screens: pair, cycle: 0)
        guard moved == secondLeft, edge == (1, 0) else { print("FAIL screen entry", moved, "wrap", edge); exit(1) }
        precondition(WindowLayout.monitorTransfer("previous", rect: secondLeft, from: pair[1], to: pair[0], settings: settings) == firstRight)
        precondition(WindowLayout.half(firstRight.offsetBy(dx: 1, dy: 0), in: pair[0], settings: settings) == "right")
        precondition(WindowLayout.half(pair[0], in: pair[0], settings: settings) == nil)
        precondition(WindowLayout.arrival("right") == "left" && WindowLayout.arrival("left") == "right")
        var keep = settings
        keep.preserveSize = true
        precondition(WindowLayout.monitorTransfer("next", rect: firstRight, from: pair[0], to: pair[1], settings: keep).width == firstRight.width)
        precondition(WindowLayout.monitorTransfer("display2", rect: firstRight, from: pair[0], to: pair[1], settings: settings).minX == 3424)
        for (id, from, to) in [("right", 0, 1), ("left", 1, 0)] {
            let target = WindowLayout.repeatTarget(id, mode: mode, index: from, screens: pair, cycle: 0)
            guard target == (to, 0) else { print("FAIL repeat", id, mode, target); exit(1) }
            precondition(WindowLayout.repeatTarget(id, mode: mode, index: to, screens: pair, cycle: 0) == (from, 0))
            precondition(WindowLayout.repeatTarget(id, mode: .sizes, index: from, screens: pair, cycle: 0) == (from, 1))
            precondition(WindowLayout.repeatTarget(id, mode: mode, index: 0, screens: [pair[0]], cycle: 1) == (0, 2))
        }
        precondition(WindowLayout.repeatTarget("up", mode: mode, index: 1, screens: pair, cycle: 0) == (1, 1))
        precondition(WindowLayout.repeatTarget("down", mode: mode, index: 0, screens: pair, cycle: 0) == (0, 1))
        var sizes = settings
        sizes.repetition = .sizes
        fresh.send(.configure(sizes))
        fresh.stop()
        let savedMode = WindowsModule()
        savedMode.start()
        precondition(savedMode.snapshot.settings.repetition == .sizes)
        savedMode.stop()
        Kit.defaults.removeObject(forKey: "Windows.RectangleKeys.1")
        var legacy = settings
        legacy.keys["previous"] = previous
        legacy.keys["next"] = next
        legacy.repeatSizes = false
        precondition(legacy.repetition == .none)
        var custom = legacy
        custom.keys["full"] = settings.keys["previous"]
        custom.keys["next"] = nil
        custom.migrateMonitorKeys()
        precondition(custom.valid && custom.keys["previous"] == legacy.keys["previous"])
        precondition(custom.keys["next"] == nil && custom.keys["full"] == settings.keys["previous"])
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
        precondition(WindowLayout.repeatTarget("left", mode: .adjacentOrSizes, index: 1, screens: screens, cycle: 0) == (2, 0))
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
        precondition(options.menuCommands == ["left", "right", "full", "restore"])
        precondition(!options.acceptsCommand("todoPause"))
        options.todoMenu = true
        precondition(options.menuCommands == ["left", "right", "todoLeft", "todoRight"])
        options.todoApp = "local.utilitumus.test.sidebar"
        precondition(options.menuCommands == ["left", "right", "todoPause", "todoRefresh"])
        precondition(options.acceptsCommand("todoPause") && !options.acceptsCommand("todoResume"))
        options.todoPaused = true
        precondition(options.menuCommands == ["left", "right", "full", "todoResume"])
        precondition(options.acceptsCommand("todoResume") && !options.acceptsCommand("todoRefresh"))
        options.todoPaused = false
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
        precondition(module.snapshot.extendedLayout == true && module.snapshot.supportsTodoMenu == true)
        precondition(module.quickActions.isEmpty)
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
        precondition(updated.state.settings.doubleClickTitle == true && updated.state.settings.todoMenu == true)
        precondition(updated.state.settings.gap == 12 && updated.state.settings.snapSixths == true)
        var exported = try JSONDecoder().decode(WindowsSettings.self, from: LinkWire.encoded(settings))
        exported.prepareImport(current: updated.state.settings)
        let reloaded = try run(.configure(exported)).state.settings
        precondition(reloaded.stageStrip == 0 && reloaded.snapSixths == false && reloaded.stageRight == false)
        precondition(reloaded.todoMenu == false)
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
