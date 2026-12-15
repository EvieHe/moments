import SwiftUI

/// Only the full-bleed scenery is blurred, not the live calendar, sticker
/// strip, scrolling shelf and dock. This keeps expensive compositing out of
/// the flight and avoids safe-area seams. The same reversible clock owns tint.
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
            .scaleEffect(reduceTransparency ? 1 : 1 + 0.04 * strength)
            .blur(radius: reduceTransparency ? 0 : 18 * strength)
            .clipped()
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

/// Keep the real home mounted for scroll restoration, but do not repeatedly
/// rasterize its entire interactive hierarchy as a full-screen blur.
struct NotebookHomeContentTransition: AnimatableModifier {
    var progress: CGFloat
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.opacity(Double(1-HomeVisualGeometry.phase(progress,from:0,to:0.66)))
    }
}

/// Upward dismissal travels and contracts together, with zero displacement
/// at either endpoint so the live page and browse destination match exactly.
struct NotebookReaderReturnLift: AnimatableModifier {
    var progress: CGFloat
    let enabled: Bool
    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    func body(content: Content) -> some View {
        content.offset(y:enabled ? -32*sin(min(1,max(0,progress))*CGFloat.pi):0)
    }
}
