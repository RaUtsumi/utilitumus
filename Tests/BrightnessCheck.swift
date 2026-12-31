import AppKit

var state = BrightnessState(displays: [
    .init(id: "a", name: "Monitor", builtin: false, level: 100),
    .init(id: "b", name: "Monitor", builtin: false, level: 20)
])
precondition(!state.apply(.set(id: "unknown", level: 50)))
precondition(!state.apply(.set(id: "a", level: 0)))
state.apply(.set(id: "a", level: 80))
precondition(state.displays.map(\.level) == [80, 20])
state.apply(.pause(value: true))
precondition(state.paused && state.displays[0].level == 80)
state.apply(.darker)
state.apply(.darker)
precondition(!state.paused && state.displays.map(\.level) == [60, 10])
state.apply(.set(id: "all", level: 95))
state.apply(.lighter)
precondition(state.displays.map(\.level) == [100, 100])
for action in [BrightnessAction.darker, .lighter, .pause(value: false), .set(id: "all", level: 10)] {
    let decoded = try JSONDecoder().decode(BrightnessAction.self, from: LinkWire.encoded(action))
    precondition(decoded == action)
}
for bad in [#"{"set":{"id":"all","level":101}}"#, #"{"pause":{"value":true,"extra":0}}"#, #"{"unknown":{}}"#] {
    precondition((try? JSONDecoder().decode(BrightnessAction.self, from: Data(bad.utf8))) == nil)
}

MainActor.assumeIsolated {
    guard ProcessInfo.processInfo.environment["BRIGHTNESS_WINDOW_TEST"] == "1" else { return }
    let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
    precondition(suite.hasPrefix("local.utilitumus.test.brightness."))
    defer { Kit.defaults.removePersistentDomain(forName: suite) }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let controller = BrightnessController()
    controller.start()
    let screens = controller.state.displays
    precondition(!screens.isEmpty && screens.allSatisfy { $0.level == 100 })
    func panels() -> [NSWindow] { app.windows.filter { $0.isVisible && $0.level == .screenSaver } }
    controller.send(.set(id: screens[0].id, level: 85))
    precondition(panels().count == 1)
    let panel = panels()[0]
    precondition(panel.ignoresMouseEvents && !panel.canBecomeKey && !panel.hidesOnDeactivate)
    precondition(panel.collectionBehavior.contains([.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications]))
    precondition(abs(panel.alphaValue - 0.15) < 0.001)
    controller.send(.set(id: "all", level: 90))
    precondition(panels().count == screens.count)
    precondition(NSScreen.screens.allSatisfy { screen in panels().contains { $0.frame == screen.frame } })
    controller.send(.pause(value: true))
    precondition(panels().isEmpty)
    controller.stop()
    controller.start()
    precondition(controller.state.paused && controller.state.displays.allSatisfy { $0.level == 90 })
    controller.send(.pause(value: false))
    precondition(panels().count == screens.count)
    controller.send(.set(id: "all", level: 100))
    precondition(panels().isEmpty)
    controller.send(.darker)
    controller.stop()
    precondition(panels().isEmpty)
    print("ok: panels, pause, restart, reset, stop on", screens.count, "screens")
}
print("ok: brightness levels and wire")
