import SwiftUI

@MainActor
final class RemotePowerModel: RemoteModuleModel<BatteryState, BatteryAction> {
    static let shared: RemotePowerModel = {
        let model = RemotePowerModel(id: LinkIdentity.id(Module.power.rawValue), initial: BatteryState(),
                                       canRead: { ModuleManager.shared.isExternal(.power) })
        model.follow(SatelliteRegistry.shared.$entries.map { $0[.power]?.status })
        return model
    }()
}

struct RemotePowerPage: View {
    private let model = RemotePowerModel.shared
    var body: some View {
        RemoteModulePage(module: .power, model: model) {
            BatteryView(state: model.state, send: model.send)
        }
    }
}
