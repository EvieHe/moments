import SwiftUI
import UIKit

/// Shared horizontal scope transition policy for Daily and collection paging.
/// Daily retains native interactive paging and these neighbour-easing tokens;
/// collection tabs use the same intent thresholds, drag resistance and 240ms settle.
enum JournalContentTransition {
    static let reservedLeadingEdge:CGFloat=24
    static let horizontalIntentRatio:CGFloat=1.7
    static let commitDistance:CGFloat=65
    static let maxDragOffset:CGFloat=48
    static let dragDamping:CGFloat=0.20
    static let settleDuration:Double=0.24
    static let neighborOpacity:Double=0.88
    static let neighborScale:CGFloat=0.985

    static func isHorizontalIntent(_ translation:CGSize,startX:CGFloat)->Bool {
        startX>reservedLeadingEdge &&
        abs(translation.width)>abs(translation.height)*horizontalIntentRatio
    }

    static func direction(_ translation:CGSize,startX:CGFloat)->Int {
        guard isHorizontalIntent(translation,startX:startX),
              abs(translation.width)>commitDistance else{return 0}
        return translation.width<0 ? 1:-1
    }

    static func dragOffset(_ translation:CGSize,startX:CGFloat)->CGFloat {
        guard isHorizontalIntent(translation,startX:startX) else{return 0}
        return min(maxDragOffset,max(-maxDragOffset,translation.width*dragDamping))
    }

    static func settleAnimation(reducedMotion:Bool)->Animation? {
        reducedMotion ? nil:.easeOut(duration:settleDuration)
    }
}

enum JournalMotion {
    static func coverFrame(source: CGRect, destination: CGRect, progress: CGFloat) -> CGRect {
        let p = min(1, max(0, progress))
        func lerp(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b-a)*p }
        return CGRect(x: lerp(source.minX, destination.minX), y: lerp(source.minY, destination.minY),
                      width: lerp(source.width, destination.width), height: lerp(source.height, destination.height))
    }

    static func usableCover(_ source: CGRect, viewport: CGRect) -> Bool {
        guard source.width > 0, source.height > 0, source.width.isFinite, source.height.isFinite,
              source.minX.isFinite, source.minY.isFinite, !viewport.isEmpty else { return false }
        let visible = source.intersection(viewport)
        return !visible.isNull && visible.width * visible.height >= source.width * source.height * 0.9
    }
    static func route(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.27, bounce: 0.05)
    }
    static func panel(reduced: Bool) -> Animation? {
        reduced ? nil : .spring(duration: 0.29, bounce: 0.04)
    }
    static func local(reduced: Bool) -> Animation? {
        reduced ? nil : .easeOut(duration: 0.14)
    }
    static func edgeProgress(startX: CGFloat, translation: CGSize, width: CGFloat) -> CGFloat {
        guard startX <= 28, translation.width > 0,
              translation.width > abs(translation.height) * 1.35 else { return 0 }
        return min(max(0, width), translation.width)
    }
    static func shouldCompleteBack(progress: CGFloat, projected: CGFloat, width: CGFloat) -> Bool {
        guard width > 0, progress > 24 else { return false }
        return progress >= width * 0.36 || projected >= width * 0.55
    }
    static func readerPageDirection(startX:CGFloat,translation:CGSize)->Int {
        guard abs(translation.width)>20,abs(translation.width)>abs(translation.height)*1.5,
              !(startX<=28 && translation.width>0) else {return 0}
        return translation.width<0 ? 1:-1
    }
    static func readerPageOffset(_ distance:CGFloat,width:CGFloat)->CGFloat {
        guard width>0 else {return 0}
        return min(width,max(-width,distance))
    }
    static func readerPageCommit(translation:CGSize,projected:CGSize,width:CGFloat)->Bool {
        guard width>0,abs(translation.width)>24,abs(translation.width)>abs(translation.height)*1.5 else {return false}
        return abs(translation.width)>=min(75,width*0.30) || (translation.width*projected.width>0 && abs(projected.width)>width*0.42)
    }
    static func monthPanHasHorizontalIntent(translation:CGSize,velocity:CGSize)->Bool {
        // UIKit can report zero or cross-axis instantaneous velocity when
        // the first movement samples arrive in a single frame.
        let observed = hypot(translation.width,translation.height)>=8 ? translation:velocity
        return abs(observed.width)>abs(observed.height)*1.4
    }

    static func monthDirection(_ translation:CGSize,velocity:CGSize,width:CGFloat)->Int {
        // Preserve the established 65pt threshold for an intentional swipe.
        // A 30pt drag is never a month switch, even with noisy velocity.
        guard abs(translation.width)>40,abs(translation.width)>abs(translation.height)*1.4 else { return 0 }
        let projected=translation.width+velocity.width*0.14
        guard abs(translation.width)>65 ||
              (abs(velocity.width)>500 && projected*translation.width>0 && abs(projected)>max(65,width*0.32))
        else { return 0 }
        return translation.width<0 ? 1:-1
    }
    static func monthDirection(_ translation: CGSize) -> Int {
        guard abs(translation.width) > 65, abs(translation.width) > abs(translation.height) * 1.4 else { return 0 }
        return translation.width < 0 ? 1 : -1
    }
}


/// Presentation-only reveal. All surfaces use the same bounded tokens;
/// never animate the layout, persisted geometry, or gesture hit regions.
struct ReaderPageTurn: Equatable {
    let source:String
    let destination:String
    let direction:Int
    let width:CGFloat
    func showsDestination(at offset:CGFloat)->Bool {
        width>0 && width.isFinite && offset.isFinite && -CGFloat(direction)*offset>=width/2
    }
}

struct JournalPageRevealRecipe: Codable, Equatable {
    enum Effect:String,Codable,CaseIterable {case none="None",together="Fade together",cascade="Cascade",pop="Pop",drift="Drift"}
    enum Speed:String,Codable,CaseIterable {
        case slow="Slow",normal="Normal",fast="Fast"
        var multiplier:Double {self == .slow ? 0.75:self == .fast ? 1.25:1}
    }
    enum Order:String,Codable,CaseIterable {case reading="Reading",layers="Layers"}
    var effect:Effect = .cascade
    var speed:Speed = .normal
    var order:Order = .layers
    var stagger: Double?
    var coastalWipe: Bool?
    static let initial=Self()
    func ranks(in page:PersonalPage)->[UUID:Int] {
        let ordered=order == .layers ? page.items:page.items.sorted {
            let a=($0.at.y*340/24).rounded(.down),b=($1.at.y*340/24).rounded(.down)
            if a != b {return a<b}
            if $0.at.x != $1.at.x {return $0.at.x<$1.at.x}
            return $0.id.uuidString<$1.id.uuidString
        }
        return Dictionary(ordered.enumerated().map{($0.element.id,$0.offset)},uniquingKeysWith:{first,_ in first})
    }
    func rank(_ item:PersonalLayer,in page:PersonalPage)->Int {ranks(in:page)[item.id] ?? 0}
    var duration:Double { (coastalWipe == true || stagger != nil ? 0.62 : effect == .pop ? 0.32:effect == .drift ? 0.30:0.26)/speed.multiplier }
    var scale:CGFloat {effect == .pop ? 0.92:1}
    var lift:CGFloat {effect == .drift ? 6:0}
    func delay(_ order:Int)->Double {
        if let stagger, (0...0.2).contains(stagger) {
            return JournalStagger.delay(order, step:stagger/speed.multiplier, linearUntil:1.4, tail:0.8)
        }
        return effect == .cascade
            ? JournalStagger.cascadeDelay(order,step:0.038/speed.multiplier)
            : 0
    }
}

/// Keep the familiar first few beats, then compress intervals smoothly.
/// A hard cap assigns identical delays to the rest of a large page.
enum JournalStagger {
    /// Keep the first 30 starts separated by at least one 60 Hz display
    /// interval. Very large pages compress only after that visible sequence.
    static func cascadeDelay(_ order:Int,step:Double)->Double {
        let n=max(0,order), beat=max(0.020,min(0.055,step))
        let initial=min(n,5)
        let tail=Double(max(0,min(n,29)-5))
        let time=Double(initial)*beat + tail*0.020 + (beat-0.020)*4*(1-exp(-tail/4))
        guard n>29 else{return time}
        let remaining=max(0.001,0.98-time)
        return time+remaining*(1-exp(-Double(n-29)*0.020/remaining))
    }
    static func delay(_ order:Int, step:Double, linearUntil:Double, tail:Double)->Double {
        let elapsed = Double(max(0,order))*step
        guard elapsed > linearUntil else { return elapsed }
        return linearUntil + tail * (1 - exp(-(elapsed - linearUntil) / tail))
    }
}

enum JournalRevealPhase: Equatable { case concealed, reveal, arrival, immediate }

/// A render revision (geometry, rank, recipe) is not a new entrance.
/// Only a new explicit replay or an arrival transition can restart it.
struct JournalRevealEpoch: Equatable {
    private(set) var phase:JournalRevealPhase?
    private(set) var replay:UUID?
    mutating func advance(phase next:JournalRevealPhase,replay nextReplay:UUID?)->Bool {
        let restart:Bool
        if let nextReplay {
            restart=nextReplay != replay && (next == .arrival || next == .reveal)
        } else {restart=next == .arrival && phase != .arrival}
        phase=next;replay=nextReplay
        return restart
    }
}
enum JournalRevealStyle {
    case calendar, paper, tile
    var duration:Double {
        switch self { case .calendar:0.23;case .paper:0.27;case .tile:0.20 }
    }
    var lift:CGFloat {
        switch self { case .calendar:3;case .paper:5;case .tile:4 }
    }
    var initialScale:CGFloat {
        switch self { case .calendar:0.91;case .paper:0.90;case .tile:0.97 }
    }
    func delay(order:Int)->Double {
        let step:Double
        let base:Double
        switch self {
        case .calendar: step=0.012;base=0.025
        case .paper: step=0.018;base=0.045
        case .tile: step=0.022;base=0.015
        }
        return base + JournalStagger.delay(order, step:step, linearUntil:7*step, tail:0.58)
    }
}

/// A local, cancellable state on rendered artwork, not a root animation.
/// Reduce Motion, held placement and active editing gestures show immediately.
private struct JournalContentReveal:ViewModifier {
    let phase:JournalRevealPhase
    let style:JournalRevealStyle
    let order:Int
    var recipe:JournalPageRevealRecipe?=nil
    var replay:UUID?=nil
    private struct Trigger:Equatable {let phase:JournalRevealPhase;let replay:UUID?;let recipe:JournalPageRevealRecipe?;let order:Int;let reduced:Bool}
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var shown=false
    @State private var epoch=JournalRevealEpoch()
    private var visible:Bool { reduced || recipe?.effect == JournalPageRevealRecipe.Effect.none || phase == .immediate || ((phase == .reveal || phase == .arrival) && shown) }
    func body(content:Content)->some View {
        content
            .modifier(ShoreReveal(enabled:recipe?.coastalWipe == true,progress:visible ? 1:0))
            .opacity(visible ? 1:0)
            .scaleEffect(visible ? 1:(recipe?.scale ?? style.initialScale))
            .offset(y:visible ? 0:(recipe?.lift ?? style.lift))
            .task(id:Trigger(phase:phase,replay:replay,recipe:recipe,order:order,reduced:reduced)) {
                guard !Task.isCancelled else{return}
                let restart=epoch.advance(phase:phase,replay:replay)
                switch phase {
                case .concealed:
                    var tx=Transaction(animation:nil);tx.disablesAnimations=true
                    withTransaction(tx) { shown=false }
                case .immediate:
                    var tx=Transaction(animation:nil);tx.disablesAnimations=true
                    withTransaction(tx) { shown=true }
                case .reveal, .arrival:
                    if restart {
                        var tx=Transaction(animation:nil);tx.disablesAnimations=true
                        withTransaction(tx) {shown=false}
                    }
                    guard !shown else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    if reduced || recipe?.effect == JournalPageRevealRecipe.Effect.none { shown=true }
                    else {
                        let delay=recipe?.delay(order) ?? style.delay(order:order)
                        do {if delay>0 {try await Task.sleep(for:.seconds(delay))}}
                        catch {return}
                        guard !Task.isCancelled else{return}
                        let animation:Animation
                        if let recipe {
                            animation = recipe.effect == .pop ? .spring(response:recipe.duration,dampingFraction:0.68) : .easeOut(duration:recipe.duration)
                        } else {animation = .easeOut(duration:style.duration)}
                        withAnimation(animation) {shown=true}
                    }
                }
            }
    }
}

extension View {
    func journalReveal(_ phase:JournalRevealPhase,style:JournalRevealStyle,order:Int=0,recipe:JournalPageRevealRecipe?=nil,replay:UUID?=nil)->some View {
        modifier(JournalContentReveal(phase:phase,style:style,order:order,recipe:recipe,replay:replay))
    }

    /// Native horizontal paging remains the sole gesture owner. The neighboring
    /// page is real content; the compositor adds a restrained arrival cue.
    func journalPageScrollMotion(enabled:Bool)->some View {
        scrollTransition(.interactive,axis:.horizontal) { content,phase in
            content.opacity(!enabled || phase.isIdentity ? 1:JournalContentTransition.neighborOpacity)
                .scaleEffect(!enabled || phase.isIdentity ? 1:JournalContentTransition.neighborScale)
        }
    }

    /// Native scroll drives a tiny compositor-only edge transition. No
    /// scroll-offset publication, timers, re-layout or rasterization.
    func journalScrollReveal(enabled:Bool)->some View {
        scrollTransition(.interactive,axis:.vertical) { content,phase in
            content.opacity(!enabled || phase.isIdentity ? 1:0.84)
                .offset(y:!enabled || phase.isIdentity ? 0:CGFloat(phase.value)*4)
        }
    }
}

/// Geometry samples are read by gestures/settling only. Mutating a sample
/// must not publish a new root view on every native scroll frame.
@MainActor
final class JournalGridFrames {
    var values:[String:CGRect]=[:]
}

/// Only the ordinary calendar uses explicit tap recognition. A drag must
/// never invoke a date's button on release, even when the month did not change.
struct CalendarSwipeState: Equatable {
    var isDragging = false
    var offset: CGFloat = 0

    init() {}

    init(translation:CGSize,width:CGFloat=340) {
        isDragging=true
        if abs(translation.width)>abs(translation.height)*1.4 {
            offset=min(width,max(-width,translation.width))
        }
    }
}

/// Use a tap recognizer rather than a press/release action for ordinary
/// date cells and journal covers. Native scrolling retains gesture ownership.
struct CalendarTapOnlyStyle: PrimitiveButtonStyle {
    var strictMovement = false

    @ViewBuilder func makeBody(configuration: Configuration) -> some View {
        if strictMovement {
            // A short horizontal movement is still a drag, not a date tap.
            // Observe the full touch without preventing the parent grid swipe
            // or the native vertical scroll recognizer from participating.
            configuration.label
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        guard hypot(value.translation.width, value.translation.height) < 8 else { return }
                        configuration.trigger()
                    })
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
        } else {
            configuration.label
                .contentShape(Rectangle())
                .onTapGesture { configuration.trigger() }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
        }
    }
}

struct CalendarDateActivation: ViewModifier {
    let target: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if target {
            content.buttonStyle(.plain)
        } else {
            content.buttonStyle(CalendarTapOnlyStyle(strictMovement: true))
        }
    }
}


/// Saves the browse calendar's vertical position only at explicit departure.
/// Never owns a gesture, scroll delegate, or the cross-date placement grid.
@MainActor
final class CalendarBrowseScrollMemory: ObservableObject {
    private weak var scroll: UIScrollView?
    private var savedY: CGFloat?
    private var needsRestore = false
    private var scheduled = false
    private var generation = 0
    private var attempts = 0
    private var stableSamples = 0
    private var lastGeometry: Geometry?

    private struct Geometry: Equatable {
        let content: CGSize
        let viewport: CGSize
        let top: CGFloat
        let bottom: CGFloat
    }

    func connect(_ view: UIScrollView) {
        if scroll !== view {
            generation += 1
            scheduled = false
            attempts = 0
            stableSamples = 0
            lastGeometry = nil
            scroll = view
        }
        scheduleRestore()
    }

    func remember() {
        // A route can leave again before the first remount has settled. Keep
        // the previous authoritative anchor, not the provisional offset.
        guard !needsRestore,let scroll, scroll.window != nil else { return }
        generation += 1
        scheduled = false
        needsRestore = false
        let inset = scroll.adjustedContentInset
        let limit = max(0, scroll.contentSize.height - scroll.bounds.height + inset.top + inset.bottom)
        savedY = min(limit, max(0, scroll.contentOffset.y + inset.top))
        self.scroll = nil
    }

    func resume() {
        needsRestore = savedY != nil
        attempts = 0
        stableSamples = 0
        lastGeometry = nil
        scheduleRestore()
    }

    func forget() {
        generation += 1
        scheduled = false
        needsRestore = false
        savedY = nil
        lastGeometry = nil
    }

    private func scheduleRestore() {
        guard needsRestore, !scheduled, let view = scroll, view.window != nil else { return }
        scheduled = true
        let ticket = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self, weak view] in
            guard let self, self.generation == ticket else { return }
            self.scheduled = false
            guard let view, self.scroll === view, view.window != nil,
                  self.needsRestore, let y = self.savedY else { return }
            // A fresh touch always wins; never fight native scrolling.
            guard !view.isTracking, !view.isDragging, !view.isDecelerating else {
                self.forget()
                return
            }
            view.layoutIfNeeded()
            let inset = view.adjustedContentInset
            let geometry = Geometry(content: view.contentSize, viewport: view.bounds.size,
                                    top: inset.top, bottom: inset.bottom)
            self.attempts += 1
            self.stableSamples = self.lastGeometry == geometry ? self.stableSamples + 1 : 0
            self.lastGeometry = geometry
            guard geometry.viewport.height > 0, geometry.content.height > 0 else {
                if self.attempts < 20 { self.scheduleRestore() }
                else { self.forget() }
                return
            }
            let low = -inset.top
            let high = max(low, geometry.content.height - geometry.viewport.height + inset.bottom)
            let requested = y - inset.top
            let target = min(high, max(low, requested))
            // Retain the desired offset across provisional safe-area changes.
            if self.stableSamples >= 2 || self.attempts >= 20 {
                if abs(view.contentOffset.y - target) > 0.5 {
                    view.setContentOffset(CGPoint(x: view.contentOffset.x, y: target), animated: false)
                } else if (requested <= high + 0.5 && self.attempts >= 8) || self.attempts >= 20 {
                    self.forget()
                    return
                }
            }
            if self.attempts >= 20 { self.forget() }
            else { self.scheduleRestore() }
        }
    }
}


/// Observe horizontal drags on the enclosing native scroll view, without an
/// overlay intercepting taps. The grid's background probe defines the region.
/// Vertical scroll remains native; only a horizontal, grid-originating pan
/// begins. This avoids nested SwiftUI DragGesture recognition competing with
/// CalendarTapOnlyStyle's movement check on each date.
struct CalendarHorizontalPan:UIViewRepresentable {
    var enabled:Bool
    var changed:(CGSize)->Void
    var ended:(CGSize,CGSize)->Void

    final class Probe:UIView {
        weak var coordinator:Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow(); coordinator?.attach(from:self)
        }
        override func layoutSubviews() {
            super.layoutSubviews(); coordinator?.attach(from:self)
        }
    }
    @MainActor
    final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        var owner:CalendarHorizontalPan
        weak var scroll:UIScrollView?
        weak var probe:Probe?
        private var pan:UIPanGestureRecognizer?
        private var origin:CGPoint?
        private var translationCorrection=CGPoint.zero
        init(_ owner:CalendarHorizontalPan) { self.owner=owner }
        func attach(from view:Probe) {
            probe=view
            guard view.window != nil else { detach();return }
            var ancestor=view.superview
            while let candidate=ancestor, !(candidate is UIScrollView) { ancestor=candidate.superview }
            guard let target=ancestor as? UIScrollView else { return }
            if target === scroll {
                if pan?.isEnabled != owner.enabled {pan?.isEnabled=owner.enabled}
                return
            }
            detach()
            let recognizer=UIPanGestureRecognizer(target:self,action:#selector(handle(_:)))
            recognizer.maximumNumberOfTouches=1
            recognizer.cancelsTouchesInView=true
            recognizer.delegate=self
            recognizer.isEnabled=owner.enabled
            target.addGestureRecognizer(recognizer)
            scroll=target;pan=recognizer
        }
        func detach() {
            if let pan { scroll?.removeGestureRecognizer(pan) }
            pan=nil;scroll=nil
        }
        func gestureRecognizer(_ recognizer:UIGestureRecognizer,shouldReceive touch:UITouch)->Bool {
            guard owner.enabled,let probe,let window=probe.window,
                  probe.bounds.contains(touch.location(in:probe)) else{return false}
            origin=touch.location(in:window)
            return true
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer:UIGestureRecognizer)->Bool {
            guard owner.enabled,let pan=gestureRecognizer as? UIPanGestureRecognizer,
                  let window=probe?.window,let origin else {return false}
            // The native pan can omit the initial recognition distance.
            // Measure it once in the stationary window, outside the sliding grid.
            let here=pan.location(in:window),delta=pan.translation(in:window)
            let displacement=CGSize(width:here.x-origin.x,height:here.y-origin.y)
            translationCorrection=CGPoint(x:displacement.width-delta.x,y:displacement.height-delta.y)
            let velocity=pan.velocity(in:window)
            return JournalMotion.monthPanHasHorizontalIntent(translation:displacement,
                velocity:CGSize(width:velocity.x,height:velocity.y))
        }
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer:UIGestureRecognizer)->Bool {
            // The native scroll view may observe the same touch, but does not
            // own the month switch. Date taps still reject moved touches.
            true
        }
        @objc private func handle(_ recognizer:UIPanGestureRecognizer) {
            let delta=recognizer.translation(in:probe?.window)
            let value=CGSize(width:delta.x+translationCorrection.x,height:delta.y+translationCorrection.y)
            switch recognizer.state {
            case .began,.changed: owner.changed(value)
            case .ended:
                let velocity=recognizer.velocity(in:scroll)
                owner.ended(value,CGSize(width:velocity.x,height:velocity.y))
            case .cancelled,.failed: owner.ended(.zero,.zero)
            default: break
            }
        }
    }
    func makeCoordinator()->Coordinator { Coordinator(self) }
    func makeUIView(context:Context)->Probe {
        let view=Probe();view.isUserInteractionEnabled=false
        view.coordinator=context.coordinator;return view
    }
    func updateUIView(_ view:Probe,context:Context) {
        context.coordinator.owner=self
        context.coordinator.attach(from:view)
    }
    static func dismantleUIView(_ view:Probe,coordinator:Coordinator) { coordinator.detach() }
}

struct ShoreReveal: AnimatableModifier {
    let enabled: Bool
    var progress:CGFloat
    var animatableData:CGFloat {
        get {progress}
        set {progress=newValue}
    }
    @ViewBuilder func body(content:Content) -> some View {
        // Remove the temporary local mask once the entrance has settled.
        // A finished reveal must not clip outlines, shadows or later rotation.
        if enabled && progress<1 {
            content.mask {Rectangle().scaleEffect(x:1,y:max(0,progress),anchor:.top)}
        } else {content}
    }
}
