import SwiftUI
import UIKit

/// Observe the real vertical scroll; never replace its delegate or alter its
/// offset. Only the presentation modifiers subscribe to this object.
@MainActor
final class HomeScrollMotion: ObservableObject {
    @Published private(set) var distance: CGFloat = 0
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
        if abs(next - distance) > 0.1 { distance = next }
        if next < 32 || next < last - 1 {
            if dockHidden { dockHidden = false }
        } else if next > 64 && next > last + 1 {
            if !dockHidden { dockHidden = true }
        }
    }
}

struct HomeCalendarParallax: ViewModifier {
    @ObservedObject var motion: HomeScrollMotion
    let enabled: Bool
    func body(content: Content) -> some View {
        let u = enabled ? min(1, max(0, motion.distance / 300)) : 0
        content
            .rotation3DEffect(.degrees(Double(u * 5)), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.55)
            .scaleEffect(1 - u * 0.045, anchor: .bottom)
            .offset(y: u * 30)
            .opacity(Double(1 - u * 0.68))
    }
}

struct HomeRibbonParallax: ViewModifier {
    @ObservedObject var motion: HomeScrollMotion
    let enabled: Bool
    func body(content: Content) -> some View {
        content.offset(y: enabled ? 6 * min(1, max(0, motion.distance / 300)) : 0)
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


/// The three first-appearance tracks have a shared trigger but individual
/// reference durations. This never affects scroll geometry or hit targets.
struct HomeLayerEntrance: ViewModifier {
    let entered: Bool
    let enabled: Bool
    let duration: Double
    let lift: CGFloat
    var startScale: CGFloat = 1
    func body(content: Content) -> some View {
        let visible = entered || !enabled
        content
            .opacity(visible ? 1 : 0)
            .scaleEffect(visible ? 1 : startScale)
            .offset(y: visible ? 0 : lift)
            .animation(enabled ? .timingCurve(0.2,0.76,0.22,1,duration:duration) : nil, value: visible)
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
            let f = enabled && !viewport.isEmpty ? min(1,max(0,(top-height*0.62)/(height*0.42))) : 0
            return surface
                .rotation3DEffect(.degrees(Double(f*7)),axis:(x:1,y:0,z:0),perspective:0.45)
                .scaleEffect(1-f*0.042)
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
