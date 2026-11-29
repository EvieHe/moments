import SwiftUI

@main
struct MomentsApp: App {
    @StateObject private var store = NotebookStore()
    @StateObject private var exchange = SecureNearbyCoordinator()

    var body: some Scene {
        WindowGroup {
            NotebookRoot()
                .environmentObject(store)
                .environmentObject(exchange)
                .preferredColorScheme(.light)
                .onAppear {
                    exchange.attach(store: store)
                }
        }
    }
}
