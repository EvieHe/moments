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
    private var travel: CGFloat = 0

    func connect(_ view: UIScrollView) {
        guard scroll !== view || observation == nil else { return }
        stop()
        scroll = view
        observation = view.observe(\.contentOffset, options: [.initial, .new]) { [weak self, weak view] _, _ in
            guard let view else { return }
            MainActor.assumeIsolated {
                let top=view.adjustedContentInset.top
                let end=max(0,view.contentSize.height-view.bounds.height+top+view.adjustedContentInset.bottom)
                self?.sample(min(end,max(0,view.contentOffset.y+top)))
            }
        }
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        scroll = nil
        previous = nil
        travel = 0
    }

    private func sample(_ next: CGFloat) {
        guard next.isFinite else { return }
        let last = previous ?? next
        previous = next
        // Accumulate actual travel, not velocity per display frame. A small
        // hand correction or one bounce should not reverse the whole dock.
        let delta=next-last
        if next < 32 {
            travel=0
            if dockHidden { dockHidden=false }
        } else if dockHidden {
            travel=min(0,travel+delta)
            if travel <= -9 {dockHidden=false;travel=0}
        } else {
            travel=max(0,travel+delta)
            if next>64 && travel>=18 {dockHidden=true;travel=0}
        }
    }
}

struct HomeDirectionalDock: ViewModifier {
    @ObservedObject var motion: HomeScrollMotion
    let enabled: Bool
    func body(content: Content) -> some View {
        let hidden = enabled && motion.dockHidden
        content
            .scaleEffect(hidden ? 0.96 : 1,anchor:.bottom)
            .offset(y: hidden ? 96 : 0)
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .animation(enabled ? .timingCurve(0.2,0.76,0.22,1,duration:hidden ? 0.20:0.28) : nil,value:hidden)
    }
}


/// The source cover itself tilts with viewport position, not with an arbitrary
/// delayed animation. Native vertical scroll remains the only gesture owner.
struct HomeShelfPerspective: ViewModifier {
    let enabled: Bool
    let viewport: CGRect
    func body(content: Content) -> some View {
        content.visualEffect { surface, proxy in
            let pose=HomeVisualGeometry.shelfPose(top:proxy.frame(in:.global).minY-viewport.minY,
                                                  height:viewport.height,enabled:enabled)
            return surface
                .scaleEffect(pose.scale,anchor:.top)
                .offset(y:pose.lift)
                .opacity(pose.opacity)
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
