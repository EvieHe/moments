import SwiftUI

/// A single tint crossfade over the already-rendered scenery. No animated
/// blur, scaling or additional full-screen clipping during cover flight.
struct NotebookEnvironmentTransition: AnimatableModifier {
    var progress: CGFloat
    let reduceTransparency: Bool
    var mist = false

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
                if mist && !reduceTransparency && strength > 0 {
                    GeometryReader { geo in
                        Image(decorative:"DecemberFocus").resizable().scaledToFill()
                            .frame(width:geo.size.width,height:geo.size.height).clipped()
                    }
                    .opacity(Double(strength)).allowsHitTesting(false)
                } else {
                    // Keep the user's scenery visible in the middle. Only
                    // the safe-area controls need a high-contrast backing.
                    LinearGradient(stops:[
                        .init(color:Color(red:0.09,green:0.12,blue:0.15).opacity(0.70),location:0),
                        .init(color:Color(red:0.08,green:0.10,blue:0.14).opacity(0.62),location:0.12),
                        .init(color:Color(red:0.20,green:0.19,blue:0.20).opacity(0.18),location:0.40),
                        .init(color:Color(red:0.19,green:0.17,blue:0.15).opacity(0.20),location:0.64),
                        .init(color:Color(red:0.08,green:0.10,blue:0.13).opacity(0.64),location:0.88),
                        .init(color:Color(red:0.08,green:0.10,blue:0.13).opacity(0.70),location:1)
                    ],startPoint:.top,endPoint:.bottom)
                        .opacity(Double(strength))
                        .allowsHitTesting(false)
                }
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
    var mist=false
    @ViewBuilder func body(content:Content)->some View {
        let q=active ? min(1,max(0,motion.sample.offset)):settled
        switch role {
        case .home:content.modifier(NotebookHomeContentTransition(progress:q))
        case .dock:content.modifier(NotebookFlightDock(progress:q))
        case .chrome:content.modifier(NotebookFlightChrome(progress:q))
        case .backdrop:content.modifier(NotebookEnvironmentTransition(progress:q,reduceTransparency:reduceTransparency,mist:mist))
        }
    }
}

/// A local, stationary material, shared by immersive browsing and reader
/// controls. Only two small surfaces sample the backdrop.
struct NotebookControlGlass:View {
    @Environment(\.accessibilityReduceTransparency) private var reduced
    var body:some View {
        Capsule().fill(MomentGlassChrome.surface(darkSurface:false,reduced:reduced))
            .background {
                if !reduced { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme,.light) }
            }
            .overlay {
                Capsule().strokeBorder(LinearGradient(colors:[.white.opacity(0.83),.white.opacity(0.24)],
                    startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.75)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
