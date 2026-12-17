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
    private var directionOrigin:CGFloat?
    private var originalDeceleration:UIScrollView.DecelerationRate?
    private var currentDirection=0

    func connect(_ view: UIScrollView,controlled:Bool=true) {
        if scroll === view,observation != nil {
            view.decelerationRate=controlled ? .init(rawValue:0.994):(originalDeceleration ?? .normal)
            return
        }
        stop()
        scroll = view
        originalDeceleration=view.decelerationRate
        // Keep the finger exactly attached to the native scroll position.
        // Only shorten the release coast; no gesture proxy or manual offset.
        if controlled {view.decelerationRate = .init(rawValue:0.994)}
        observation = view.observe(\.contentOffset, options: [.initial, .new]) { [weak self, weak view] _, _ in
            guard let view else { return }
            MainActor.assumeIsolated {
                let top=view.adjustedContentInset.top
                let end=max(0,view.contentSize.height-view.bounds.height+top+view.adjustedContentInset.bottom)
                let offset=min(end,max(0,view.contentOffset.y+top))
                if view.isTracking || view.isDragging || view.isDecelerating || offset<32 {
                    self?.sample(offset)
                } else {
                    // Reflow, restoration and programmatic scrolling are not a swipe.
                    self?.previous=offset
                    self?.directionOrigin=offset
                    self?.currentDirection=0
                }
            }
        }
    }

    func revealDock() {
        directionOrigin=previous
        currentDirection=0
        if dockHidden {dockHidden=false}
    }

    func stop() {
        observation?.invalidate()
        observation = nil
        if let originalDeceleration {scroll?.decelerationRate=originalDeceleration}
        scroll = nil
        originalDeceleration=nil
        previous = nil;directionOrigin=nil;currentDirection=0
        if dockHidden {dockHidden=false}
    }

    private func sample(_ next: CGFloat) {
        guard next.isFinite else { return }
        let last = previous ?? next
        previous = next
        if next < 32 {
            directionOrigin=next;currentDirection=0
            if dockHidden {dockHidden=false}
            return
        }
        let delta=next-last
        guard abs(delta)>0.5 else{return}
        let direction=delta>0 ? 1:-1
        if direction != currentDirection {
            directionOrigin=last;currentDirection=direction
        }
        let travel=next-(directionOrigin ?? last)
        if travel < -18 && dockHidden {dockHidden=false}
        else if next>64 && travel>24 && !dockHidden {dockHidden=true}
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


/// Keep the bound cover exactly on its measured source rectangle. A 3D tilt
/// here would not be reflected in the layout frame used for the opening.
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
                .opacity(Double(1-0.20*f))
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
            return surface.scaleEffect(1-f*(isCalendar ? 0.018:0.028),anchor:.center)
                .offset(y:f*(isCalendar ? 3:5))
                .opacity(Double(1-f*(isCalendar ? 0.12:0.08)))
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
            .scaleEffect(configuration.isPressed && !reduced ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(reduced ? nil : .spring(response:0.26,dampingFraction:0.9),value:configuration.isPressed)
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
