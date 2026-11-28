import SwiftUI

@main
struct MomentsApp: App {
    @StateObject private var store = NotebookStore()

    #if DEBUG
    @State private var showInteractionPreview = true
    #endif

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if showInteractionPreview {
                    CarouselPreviewScreen {
                        showInteractionPreview = false
                    }
                } else {
                    NotebookRoot()
                }
                #else
                NotebookRoot()
                #endif
            }
            .environmentObject(store)
            .preferredColorScheme(.light)
        }
    }
}
