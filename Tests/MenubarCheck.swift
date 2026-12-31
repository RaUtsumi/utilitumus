import Foundation

func layout(_ positions: [(String, CGFloat)], start: CGFloat = 100) -> MenubarLayout {
    MenubarLayout(rail: CGRect(x: start, y: 0, width: 600, height: 30),
                  divider: CGRect(x: 200, y: 0, width: 16, height: 24),
                  icons: positions.map { id, x in
                      MenubarIcon(id: id, pid: 123, name: id, frame: CGRect(x: x, y: 0, width: 20, height: 24))
                  })
}

let available = CGRect(x: 110, y: 0, width: 400, height: 32)
let edge = CGRect(x: 140, y: 0, width: 16, height: 24)
let arrow = CGRect(x: 165, y: 0, width: 24, height: 24)
precondition(MenubarLayout.canCollapse(divider: edge, arrow: arrow, available: available))
precondition(!MenubarLayout.canCollapse(divider: arrow, arrow: edge, available: available))
precondition(!MenubarLayout.canCollapse(divider: edge, arrow: arrow.offsetBy(dx: 400, dy: 0), available: available))
precondition(!MenubarLayout.canCollapse(divider: edge.offsetBy(dx: -60, dy: 0), arrow: arrow, available: available))
let before = layout([("one", 160), ("two", 230), ("three", 260)])
precondition(before.entries.map(\.hidden) == [true, false, false])
precondition(before.drag(id: "one", direction: .left) == nil)
precondition(before.drag(id: "two", direction: .left) == nil)
precondition(before.drag(id: "one", direction: .hide) == nil)
precondition(before.drag(id: "three", direction: .show) == nil)
precondition(before.drag(id: "unknown", direction: .hide) == nil)
let hide = before.drag(id: "two", direction: .hide)!
precondition(hide.destination.x < before.divider.midX)
precondition(!hide.succeeded(in: before))
precondition(hide.succeeded(in: layout([("one", 140), ("two", 165), ("three", 230)])))
let show = before.drag(id: "one", direction: .show)!
precondition(show.destination.x > before.divider.midX)
precondition(show.succeeded(in: layout([("one", 220), ("two", 250), ("three", 280)])))
let right = before.drag(id: "two", direction: .right)!
let left = before.drag(id: "three", direction: .left)!
let swapped = layout([("one", 160), ("three", 230), ("two", 260)])
precondition(right.succeeded(in: swapped) && left.succeeded(in: swapped))
precondition(!right.succeeded(in: before) && !left.succeeded(in: before))
precondition(layout([("one", 20)]).drag(id: "one", direction: .show) == nil)
precondition(layout([("two", 230)], start: 220).drag(id: "two", direction: .hide) == nil)
for action in [MenubarAction.toggle, .refresh, .requestAccess, .move(id: "123-0", direction: .hide)] {
    precondition(LinkWire.decodeAction(MenubarAction.self, from: LinkWire.encoded(action), limit: 512) == action)
}
for json in [#"{"toggle":{"x":1}}"#, #"{"move":{"direction":"hide","id":"a","x":20}}"#, #"{"move":{"direction":"up","id":"a"}}"#] {
    precondition(LinkWire.decodeAction(MenubarAction.self, from: Data(json.utf8), limit: 512) == nil)
}
struct LegacyMenubarState: Codable {
    var trusted = true
    var collapsed = false
    var busy = false
    var entries: [MenubarEntry] = []
    var notice: String?
}
var current = try JSONDecoder().decode(MenubarState.self, from: LinkWire.encoded(LegacyMenubarState()))
precondition(current.autoCollapse == nil && current.collapseInterval == nil)
for delay in MenubarDelay.allCases {
    let action = MenubarAction.setAutoCollapse(delay: delay)
    precondition(LinkWire.decodeAction(MenubarAction.self, from: LinkWire.encoded(action), limit: 512) == action)
    current.autoCollapse = delay
    precondition(current.collapseInterval == (delay == .manual ? nil : TimeInterval(delay.rawValue)))
    current.busy = true
    precondition(current.collapseInterval == nil)
    current.busy = false
    current.collapsed = true
    precondition(current.collapseInterval == nil)
    current.collapsed = false
    let legacy = try JSONDecoder().decode(LegacyMenubarState.self, from: LinkWire.encoded(current))
    precondition(legacy.trusted && !legacy.collapsed)
}
for json in [#"{"setAutoCollapse":{"delay":-1}}"#, #"{"setAutoCollapse":{"delay":3}}"#,
             #"{"setAutoCollapse":{"delay":5,"extra":true}}"#, #"{"setAutoCollapse":{}}"#] {
    precondition(LinkWire.decodeAction(MenubarAction.self, from: Data(json.utf8), limit: 512) == nil)
}
MainActor.assumeIsolated {
    let controller = MenubarController()
    controller.start()
    controller.send(.toggle)
    precondition(controller.actionError != nil && !controller.state.collapsed)
    controller.stop()
}
print("Строка меню: группы, порядок, границы дисплея, отказ от чужих команд и изоляция стенда — OK")
