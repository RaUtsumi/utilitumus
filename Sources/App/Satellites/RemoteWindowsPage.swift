import SwiftUI
import Combine

@MainActor
final class RemoteWindowsModel: RemoteModuleModel<WindowsState, WindowsAction>, WindowsModel {
    static let shared: RemoteWindowsModel = {
        let model = RemoteWindowsModel(id: LinkIdentity.id(Module.windows.rawValue), initial: WindowsState(),
                                       canRead: { ModuleManager.shared.isExternal(.windows) },
                                       optimistic: { state, action in
                                           if case .configure(let settings) = action { state.settings = settings }
                                       }, coalesceKey: { if case .configure = $0 { return "settings" }; return nil })
        model.follow(SatelliteRegistry.shared.$entries.map { $0[.windows]?.status })
        return model
    }()

    var snapshot: WindowsState { state }
    func screen(_ registry: SatelliteRegistry) -> RemoteModuleScreen { screen(of: .windows, registry) }
}

struct RemoteWindowsPage: View {
    private let model = RemoteWindowsModel.shared
    var body: some View {
        RemoteModulePage(module: .windows, model: model) { WindowsView(model: model) }
    }
}
