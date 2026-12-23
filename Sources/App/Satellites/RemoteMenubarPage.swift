import SwiftUI

@MainActor final class RemoteMenubarModel: RemoteModuleModel<MenubarState, MenubarAction>, MenubarModel {
    static let shared: RemoteMenubarModel = {
        let model = RemoteMenubarModel(id: LinkIdentity.id(Module.menubar.rawValue), initial: MenubarState(),
                                       canRead: { ModuleManager.shared.isExternal(.menubar) })
        model.follow(SatelliteRegistry.shared.$entries.map { $0[.menubar]?.status })
        return model
    }()
}

struct RemoteMenubarPage: View {
    private let model = RemoteMenubarModel.shared
    var body: some View {
        RemoteModulePage(module: .menubar, model: model) { MenubarView(model: model) }
    }
}
