import SwiftUI

@main
struct LianlianApp: App {
    @StateObject private var store = NotebookStore()

    var body: some Scene {
        WindowGroup {
            NotebookRoot()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
