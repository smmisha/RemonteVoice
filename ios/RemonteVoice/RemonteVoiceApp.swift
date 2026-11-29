import SwiftUI

@main
struct RemonteVoiceApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = BridgeModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .preferredColorScheme(.dark)
                .onAppear { model.handleScenePhaseChange(scenePhase) }
                .onChange(of: scenePhase) { phase in
                    model.handleScenePhaseChange(phase)
                }
                .onOpenURL { model.acceptPairingLink($0) }
        }
    }
}
