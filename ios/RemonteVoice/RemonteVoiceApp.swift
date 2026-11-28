import SwiftUI

@main
struct RemonteVoiceApp: App {
    @StateObject private var model = BridgeModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
                .preferredColorScheme(.dark)
                .onOpenURL { model.acceptPairingLink($0) }
        }
    }
}
