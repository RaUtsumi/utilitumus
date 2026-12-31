import Combine
import SwiftUI

@MainActor final class BrightnessModule: SatelliteModule {
    let module = Module.brightness
    private let controller = BrightnessController()

    func start() { controller.start() }
    func stop() { controller.stop() }
    var quickActions: [LinkQuickAction] {
        let paused = controller.state.paused
        return [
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
