import AppKit
import Combine
import SwiftUI

@MainActor final class BrightnessModule: SatelliteModule {
    let module = Module.brightness
    private let controller = BrightnessController()

    func start() { controller.start() }
    func stop() { controller.stop() }
    var usesMenuWithoutHub: Bool { true }
    var menuDetails: String? { controller.state.displays.isEmpty ? nil : "" }

    func makeMenuControls() -> [NSView] {
        let rows = BrightnessMenuSlider.controls(state: controller.state) { [weak self] action in
            guard let self else { return BrightnessState() }
            controller.send(action)
            return controller.state
        }
        for row in rows { row.observe(controller) }
        return rows
    }

    var quickActions: [LinkQuickAction] {
        let paused = controller.state.paused
        let synced = controller.state.syncEnabled == true
        return [
            .init(title: synced ? "Отключить синхронизацию" : "Синхронизировать с MacBook", icon: synced ? "checkmark" : "link",
                  action: LinkWire.encoded(BrightnessAction.sync(value: !synced))),
            .init(title: paused ? "Вернуть затемнение" : "Убрать затемнение", icon: "sun.max",
                  action: LinkWire.encoded(BrightnessAction.pause(value: !paused))),
            .init(title: "Темнее на 10%", icon: "sun.min", action: LinkWire.encoded(BrightnessAction.darker)),
            .init(title: "Светлее на 10%", icon: "sun.max", action: LinkWire.encoded(BrightnessAction.lighter))
        ]
    }
    func statusLine(passiveReason: String?) -> String {
        passiveReason ?? controller.state.summary
    }
    var changes: AnyPublisher<Void, Never> { controller.objectWillChange.map { _ in }.eraseToAnyPublisher() }
    func state() -> Data { LinkWire.encoded(controller.state) }
    func handle(_ action: Data) -> Data {
        LinkWire.handle(action, as: BrightnessAction.self, limit: 512, state: { controller.state }) {
            controller.send($0)
            return controller.actionError
        }
    }
    func windowRoot() -> AnyView { AnyView(BrightnessView(model: controller)) }
    #if KIT_TEST_DEFAULTS
    func standCommand() {}
    #endif
}
