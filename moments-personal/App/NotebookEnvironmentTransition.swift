import SwiftUI

/// Applied only to the retained home presentation, not the moving book or
/// the editor. The same linear flight clock drives all three visual phases.
struct NotebookEnvironmentTransition: AnimatableModifier {
    var progress: CGFloat
    let reduceTransparency: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let strength = HomeVisualGeometry.readerBackdrop(progress)
        content
            .blur(radius: reduceTransparency ? 0 : 22 * strength)
            .overlay {
                Color(red: 14/255, green: 29/255, blue: 42/255)
                    .opacity(Double(strength) * (reduceTransparency ? 1 : 105/255))
                    .allowsHitTesting(false)
            }
    }
}

struct NotebookFlightChrome: AnimatableModifier {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.opacity(Double(HomeVisualGeometry.readerChrome(progress)))
    }
}

struct NotebookFlightDock: AnimatableModifier {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.opacity(Double(HomeVisualGeometry.dockOpacity(progress)))
    }
}
