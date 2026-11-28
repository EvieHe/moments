import SwiftUI

@main
struct MomentsApp: App {
    @StateObject private var store = NotebookStore()

    var body: some Scene {
        WindowGroup {
            NotebookRoot()
                .environmentObject(store)
                .preferredColorScheme(.light)
        }
    }
}
