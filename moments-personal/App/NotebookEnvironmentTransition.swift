import SwiftUI

/// A single tint crossfade over the already-rendered scenery. No animated
/// blur, scaling or additional full-screen clipping during cover flight.
struct NotebookEnvironmentTransition: AnimatableModifier {
    var progress: CGFloat
    let reduceTransparency: Bool

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let strength = HomeVisualGeometry.readerBackdrop(progress)
        // Do not resample a changing blur kernel while the cover moves.
        // The full-bleed surface already owns the configured soft focus.
        content
            .overlay {
                Color(red: 14/255, green: 29/255, blue: 42/255)
                    .opacity(Double(strength) * (reduceTransparency ? 1 : 0.56))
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
        content.offset(y:enabled ? HomeVisualGeometry.readerReturnLift(progress):0)
    }
}

/// Only the local presentation wrapper subscribes to an active shelf flight.
/// Outside a flight the settled value is stable; the document root is not
/// invalidated by an animation tick.
struct NotebookShelfPresentation:ViewModifier {
    enum Role {case home,dock,chrome,backdrop}
    @ObservedObject var motion:NotebookReaderMotion
    let active:Bool
    let settled:CGFloat
    let role:Role
    var reduceTransparency=false
    @ViewBuilder func body(content:Content)->some View {
        let q=active ? min(1,max(0,motion.sample.offset)):settled
        switch role {
        case .home:content.modifier(NotebookHomeContentTransition(progress:q))
        case .dock:content.modifier(NotebookFlightDock(progress:q))
        case .chrome:content.modifier(NotebookFlightChrome(progress:q))
        case .backdrop:content.modifier(NotebookEnvironmentTransition(progress:q,reduceTransparency:reduceTransparency))
        }
    }
}
