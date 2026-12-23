import Combine
import SwiftUI

@MainActor final class MenubarModule: SatelliteModule {
    let module = Module.menubar
    private let controller = MenubarController()

    func start() { controller.start() }
    func stop() { controller.stop() }
    func screenOpen(_ open: Bool) { if open { controller.refreshIfNeeded() } }
    func statusLine(passiveReason: String?) -> String {
        passiveReason ?? (controller.state.collapsed ? "Группа свёрнута" : "Группа раскрыта")
    }
    var changes: AnyPublisher<Void, Never> { controller.objectWillChange.map { _ in }.eraseToAnyPublisher() }
    func state() -> Data { LinkWire.encoded(controller.state) }
    func handle(_ action: Data) -> Data {
        LinkWire.handle(action, as: MenubarAction.self, limit: 512, state: { controller.state }) {
            controller.send($0)
            return controller.actionError
        }
    }
    func windowRoot() -> AnyView { AnyView(MenubarView(model: controller)) }
    #if KIT_TEST_DEFAULTS
    func standCommand() {}
    #endif
}
