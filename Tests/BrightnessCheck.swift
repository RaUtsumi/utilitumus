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
    _ = NSApplication.shared
    var state = BrightnessState(displays: [
        .init(id: "a", name: "Встроенный экран", builtin: true, level: 85),
        .init(id: "b", name: "Внешний монитор", builtin: false, level: 35)
    ], paused: true)
    var actions: [BrightnessAction] = []
    let rows = BrightnessMenuSlider.controls(state: state) { action in
        actions.append(action)
        precondition(state.apply(action))
        return state
    }
    precondition(rows.count == 3)
    let sliders = rows.map { $0.subviews.compactMap { $0 as? NSSlider }.first! }
    func labels(_ row: BrightnessMenuSlider) -> [String] {
        row.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
    }
    func move(_ slider: NSSlider, to level: Double) {
        slider.doubleValue = level
        precondition(slider.sendAction(slider.action, to: slider.target))
    }
    precondition(labels(rows[0]) == ["Встроенный экран", "85%"])
    precondition(labels(rows[1]) == ["Внешний монитор", "35%"])
    precondition(labels(rows[2]) == ["Все экраны", "Разные"])
    precondition(sliders.map(\.integerValue) == [85, 35, 60])
    precondition(sliders.allSatisfy { $0.isContinuous && $0.minValue == 10 && $0.maxValue == 100 })

    move(sliders[2], to: 70)
    precondition(!state.paused && state.displays.map(\.level) == [70, 70])
    precondition(sliders.map(\.integerValue) == [70, 70, 70])
    precondition(rows.map { labels($0)[1] } == ["70%", "70%", "70%"])

    for (value, expected) in [(26.4, 26), (13.8, 14), (10, 10)] {
        move(sliders[1], to: value)
        precondition(state.displays.map(\.level) == [70, expected])
        precondition(sliders.map(\.integerValue) == [70, expected, (70 + expected) / 2])
        precondition(rows.map { labels($0)[1] } == ["70%", "\(expected)%", "Разные"])
    }

    move(sliders[0], to: 10)
    precondition(state.displays.map(\.level) == [10, 10])
    precondition(sliders.map(\.integerValue) == [10, 10, 10])
    precondition(rows.map { labels($0)[1] } == ["10%", "10%", "10%"])
    precondition(actions == [
        .set(id: "all", level: 70), .set(id: "b", level: 26),
        .set(id: "b", level: 14), .set(id: "b", level: 10), .set(id: "a", level: 10)
    ])

    let singleDisplay = BrightnessState(displays: [state.displays[0]])
    let singleRow = BrightnessMenuSlider.controls(state: singleDisplay) { _ in singleDisplay }
    precondition(singleRow.count == 1)
    precondition(labels(singleRow[0]) == ["Встроенный экран", "10%"])
    print("ok: brightness menu sliders synchronize individual and all-display controls")
}

MainActor.assumeIsolated {
    guard ProcessInfo.processInfo.environment["BRIGHTNESS_WINDOW_TEST"] == "1" else { return }
    let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
    precondition(suite.hasPrefix("local.utilitumus.test.brightness."))
    defer { Kit.defaults.removePersistentDomain(forName: suite) }
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let controller = BrightnessController(useGamma: false)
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

let profile = BrightnessGamma.Table(red: [0, 0.4, 1], green: [0, 0.5, 0.9], blue: [0, 0.6, 0.8])
precondition(profile.scaled(60).matches(.init(red: [0, 0.24, 0.6], green: [0, 0.3, 0.54], blue: [0, 0.36, 0.48])))
precondition(!profile.scaled(60).matches(profile.scaled(61)))
precondition(profile.scaled(100).matches(profile))

// Только при явном запуске на Mac с подключённым дисплеем. Не менять экраны на обычном прогоне.
MainActor.assumeIsolated {
    guard ProcessInfo.processInfo.environment["BRIGHTNESS_GAMMA_TEST"] == "1" else { return }
    let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
    precondition(suite.hasPrefix("local.utilitumus.test.brightness."))
    defer { Kit.defaults.removePersistentDomain(forName: suite) }
    let displays = NSScreen.screens.compactMap { screen -> CGDirectDisplayID? in
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
    precondition(!displays.isEmpty)
    let original = displays.map { BrightnessGamma.Table.read($0)! }
    let controller = BrightnessController()
    controller.start()
    func verify(_ level: Int) {
        for (id, table) in zip(displays, original) {
            precondition(BrightnessGamma.Table.read(id)!.matches(table.scaled(level)))
        }
    }
    controller.send(.set(id: "all", level: 85))
    verify(85)
    for _ in 0..<3 {
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        verify(85)
    }
    controller.send(.set(id: "all", level: 80))
    verify(80)
    controller.send(.pause(value: true))
    verify(100)
    controller.send(.pause(value: false))
    verify(80)
    controller.stop()
    verify(100)
    print("ok: gamma, Spaces, slider, pause and restoration on", displays.count, "displays")
}

// В старой версии утилиты не было полей синхронизации.
let legacy = try JSONDecoder().decode(BrightnessState.self, from: Data(#"{"displays":[],"paused":false}"#.utf8))
precondition(legacy.syncEnabled == nil && !legacy.followingMac)
precondition(LinkWire.decodeAction(BrightnessAction.self, from: LinkWire.encoded(BrightnessAction.sync(value: true)), limit: 512) == .sync(value: true))
precondition(LinkWire.decodeAction(BrightnessAction.self, from: Data(#"{"sync":{"value":true,"other":0}}"#.utf8), limit: 512) == nil)
var synced = BrightnessState(displays: [
    .init(id: "external", name: "Monitor", builtin: false, level: 100),
    .init(id: "internal", name: "Mac", builtin: true, level: 100)
], syncEnabled: true)
for (native, offset, expected) in [(94, -2, 92), (100, 8, 100), (80, 8, 88), (2, -2, 10), (40, -2, 38)] {
    synced.follow(native, offsets: ["external": offset])
    precondition(synced.displays.map(\.level) == [expected, native])
}
print("ok: sync wire compatibility, display offsets and bounds")

MainActor.assumeIsolated {
    guard ProcessInfo.processInfo.environment["BRIGHTNESS_SYNC_TEST"] == "1" else { return }
    let suite = ProcessInfo.processInfo.environment["KIT_TEST_SUITE"]!
    precondition(suite.hasPrefix("local.utilitumus.test.brightness."))
    defer { Kit.defaults.removePersistentDomain(forName: suite) }
    var native = 100
    var writes: [Int] = []
    var refused = false
    let mac = MacBrightness(read: { _ in native }, write: { _, value in
        if refused { return false }
        writes.append(value)
        native = value
        return true
    })
    let controller = BrightnessController(useGamma: false, mac: mac)
    controller.start()
    defer { controller.stop() }
    let builtin = controller.state.displays.first { $0.builtin }!
    let external = controller.state.displays.first { !$0.builtin }!
    @MainActor func level(_ display: BrightnessDisplay) -> Int {
        controller.state.displays.first { $0.id == display.id }!.level
    }
    controller.send(.set(id: external.id, level: 98))
    controller.send(.sync(value: true))
    let rows = BrightnessMenuSlider.controls(state: controller.state) { action in
        controller.send(action)
        return controller.state
    }
    rows.forEach { $0.observe(controller) }
    native = 94
    NotificationCenter.default.post(name: MacBrightnessEvents.changed, object: nil)
    precondition(level(external) == 92 && level(builtin) == 94 && writes.isEmpty)
    let sliders = rows.map { $0.subviews.compactMap { $0 as? NSSlider }.first! }
    precondition(Array(sliders.dropLast()).map(\.integerValue) == controller.state.displays.map(\.level))
    controller.send(.set(id: external.id, level: 98))
    native = 100
    controller.readSystemLevel()
    precondition(level(external) == 100)
    controller.stop()
    native = 90
    controller.start()
    precondition(level(external) == 94 && level(builtin) == 90 && writes.isEmpty)
    controller.send(.set(id: builtin.id, level: 88))
    precondition(level(external) == 92 && writes == [88])
    controller.send(.pause(value: true))
    native = 95
    controller.readSystemLevel()
    controller.send(.pause(value: false))
    precondition(level(external) == 99 && writes == [88])
    refused = true
    controller.send(.set(id: "all", level: 80))
    precondition(controller.actionError != nil && level(external) == 99 && level(builtin) == 95)
    refused = false
    controller.send(.set(id: "all", level: 90))
    native = 93
    controller.readSystemLevel()
    precondition(level(external) == 93 && writes == [88, 90])
    controller.send(.sync(value: false))
    native = 100
    controller.readSystemLevel()
    precondition(level(external) == 93 && !controller.state.followingMac)
    print("ok: system events, menu refresh, restart, pause, offsets, rejected writes, reset and opt-out")
}
