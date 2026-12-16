import SwiftUI

@main
struct MomentsApp: App {
    @StateObject private var store = MomentsStore(repository: AppEnvironment.makeRepository())

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
