import SwiftUI

@main
struct MomentsApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store: NotebookStore
    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-journal-acceptance") {
            let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("MomentsJournalAcceptance", isDirectory: true)
            _store = StateObject(wrappedValue: NotebookStore(rootURL: root, journalAcceptanceEnabled: true))
            return
        }
        #endif
        _store = StateObject(wrappedValue: NotebookStore())
    }
    @StateObject private var exchange = SecureNearbyCoordinator()

    var body: some Scene {
        WindowGroup {
            NotebookRoot()
                .environmentObject(store)
                .environmentObject(exchange)
                .font(Paper.body(17))
                .preferredColorScheme(.light)
                .tint(Paper.accent)
                .onAppear {
                    if !store.journalAcceptanceEnabled { exchange.attach(store: store) }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { exchange.stop() }
                }
        }
    }
}
