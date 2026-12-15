import SwiftUI
import UIKit

/// Observe the real vertical scroll; never replace its delegate or alter its
/// offset. Only the presentation modifiers subscribe to this object.
@MainActor
final class HomeScrollMotion: ObservableObject {
    @Published private(set) var dockHidden = false
    private weak var scroll: UIScrollView?
    private var observation: NSKeyValueObservation?
    private var previous: CGFloat?

    func connect(_ view: UIScrollView) {
        guard scroll !== view || observation == nil else { return }
        stop()
        scroll = view
        observation = view.observe(\.contentOffset, options: [.initial, .new]) { [weak self, weak view] _, _ in
            guard let view else { return }
            MainActor.assumeIsolated {
                self?.sample(max(0, view.contentOffset.y + view.adjustedContentInset.top))
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        scroll = nil
        previous = nil
    }

    private func sample(_ next: CGFloat) {
        guard next.isFinite else { return }
        let last = previous ?? next
        previous = next
        if next < 32 || next < last - 1 {
            if dockHidden { dockHidden = false }
        } else if next > 64 && next > last + 1 {
            if !dockHidden { dockHidden = true }
        }
    }
}

struct HomeDirectionalDock: ViewModifier {
    @ObservedObject var motion: HomeScrollMotion
    let enabled: Bool
    func body(content: Content) -> some View {
        let hidden = enabled && motion.dockHidden
        content
            .offset(y: hidden ? 115 : 0)
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .animation(.timingCurve(0.2, 0.76, 0.22, 1, duration: 0.26), value: hidden)
    }
}


/// The source cover itself tilts with viewport position, not with an arbitrary
/// delayed animation. Native vertical scroll remains the only gesture owner.
struct HomeShelfPerspective: ViewModifier {
    let enabled: Bool
    let viewport: CGRect
    func body(content: Content) -> some View {
        content.visualEffect { surface, proxy in
            let height = max(1, viewport.height)
            let top = proxy.frame(in: .global).minY - viewport.minY
            let raw = enabled && !viewport.isEmpty ? min(1,max(0,(top-height*0.48)/(height*0.52))) : 0
            let f = raw * raw * (3 - 2 * raw)
            return surface
                .scaleEffect(1-f*0.075,anchor:.top)
                .rotation3DEffect(.degrees(Double(f*8)),axis:(x:1,y:0,z:0),anchor:.top,perspective:0.25)
                .offset(y:22*f)
                .opacity(Double(1-0.32*f))
        }
    }
}


/// Native visualEffect: scroll position affects only render attributes,
/// never the calendar layout, touch target or persisted theme.
struct HomeForegroundDepth:ViewModifier {
    let enabled:Bool
    let viewport:CGRect
    let isCalendar:Bool
    func body(content:Content)->some View {
        content.visualEffect { surface,proxy in
            let height=max(1,viewport.height)
            let top=proxy.frame(in:.global).minY-viewport.minY
            let progress=enabled && !viewport.isEmpty ? min(1,max(0,-top/(height*0.30))):0
            let f=progress*progress*(3-2*progress)
            return surface.scaleEffect(1-f*(isCalendar ? 0.025:0.045),anchor:.center)
                .offset(y:f*(isCalendar ? 5:9))
                .opacity(Double(1-f*(isCalendar ? 0.14:0.10)))
        }
    }
}

/// System material provides live backdrop sampling on iOS 17+.
/// Only the pressed control changes shape; touch bounds and scroll layout
/// stay fixed, and Reduce Motion keeps the feedback immediate.
struct GlassDockPressStyle: ButtonStyle {
    let reduced: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.84 : 1)
            .animation(reduced ? nil : .spring(response:0.24,dampingFraction:0.78),value:configuration.isPressed)
    }
}

/// Fixed, short fade at the scroll viewport edges, not a second animated background.
struct HomeScrollEdgeFade: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.mask {
                GeometryReader { geometry in
                    let edge = min(0.12, 18 / max(1, geometry.size.height))
                    LinearGradient(stops: [.init(color:.clear,location:0),.init(color:.black,location:edge),.init(color:.black,location:1-edge),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom)
                }
            }
        } else { content }
    }
}
