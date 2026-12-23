import Foundation
import SwiftUI

@main struct WindowsCheck {
    @MainActor static func main() throws {
        let settings = WindowsSettings()
        precondition(settings.valid)
        let area = CGRect(x: -1440, y: -50, width: 1440, height: 900)
        let other = CGRect(x: 0, y: 25, width: 1920, height: 1080)
        let start = CGRect(x: -1100, y: 50, width: 630, height: 320)
        let flipped = WindowLayout.flip(area, top: 900)
        precondition(WindowLayout.flip(flipped, top: 900) == area)
        precondition(WindowLayout.screen(start, in: [other, area]) == 1)
        precondition(WindowLayout.transfer(area, from: area, to: other) == other)
        precondition(WindowLayout.zone(CGPoint(x: -1439, y: -44), screen: area, edge: 12) == "nw")
        precondition(WindowLayout.zone(CGPoint(x: -1200, y: 849), screen: area, edge: 12) == "downLeft")
        precondition(WindowLayout.zone(CGPoint(x: -900, y: 440), screen: area, edge: 12) == nil)
        precondition(WindowLayout.zone(CGPoint(x: -1439, y: 35), screen: area, edge: 12) == "nearTop")
        precondition(WindowLayout.zone(CGPoint(x: -2, y: 770), screen: area, edge: 12) == "nearBottom")
        precondition(Set(WindowsSettings.zones) == Set(settings.zones.keys))
        var options = settings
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
        let module = WindowsModule()
        module.start()
        func run(_ action: WindowsAction) throws -> LinkReply<WindowsState> {
            try JSONDecoder().decode(LinkReply<WindowsState>.self, from: module.handle(LinkWire.encoded(action)))
        }
        let good = try run(.configure(options))
        precondition(good.error == nil && good.state.settings == options)
        module.stop()
        let otherModule = WindowsModule()
        otherModule.start()
        precondition(otherModule.snapshot.settings == options && !otherModule.snapshot.trusted)
        otherModule.stop()
        var invalid = options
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
