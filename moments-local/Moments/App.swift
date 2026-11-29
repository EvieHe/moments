import SwiftUI

@main
struct MomentsApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = NotebookStore()
    @StateObject private var exchange = SecureNearbyCoordinator()

    var body: some Scene {
        WindowGroup {
            NotebookRoot()
                .environmentObject(store)
                .environmentObject(exchange)
                .preferredColorScheme(.light)
                .tint(Paper.accent)
                .onAppear {
                    exchange.attach(store: store)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { exchange.stop() }
                }
        }
    }
}
