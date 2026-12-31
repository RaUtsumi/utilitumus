import SwiftUI

@MainActor final class RemoteBrightnessModel: RemoteModuleModel<BrightnessState, BrightnessAction>, BrightnessModel {
    static let shared: RemoteBrightnessModel = {
        let model = RemoteBrightnessModel(id: LinkIdentity.id(Module.brightness.rawValue), initial: BrightnessState(),
                                       canRead: { ModuleManager.shared.isExternal(.brightness) },
                                       optimistic: { $0.apply($1) },
                                       coalesceKey: { if case let .set(id, _) = $0 { return id }; return nil })
        model.follow(SatelliteRegistry.shared.$entries.map { $0[.brightness]?.status })
        return model
    }()
}

struct RemoteBrightnessPage: View {
    private let model = RemoteBrightnessModel.shared
    var body: some View {
        RemoteModulePage(module: .brightness, model: model) { BrightnessView(model: model) }
    }
}
