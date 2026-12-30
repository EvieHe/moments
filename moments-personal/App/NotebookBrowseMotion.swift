import SwiftUI
import UIKit

/// Resource eligibility follows the actual projected position, never the
/// selected page ID or whether the finger is moving. Media work is bounded
/// to the nearest two/three sheets; cheap authored effects also play on
/// visible outer sheets.
struct NotebookPagePlayback: Equatable {
    var media = false
    var effects = false
    static let inactive = Self()
    static func visible(distance: CGFloat, opacity: Double, enabled: Bool) -> Self {
        guard enabled, distance.isFinite, opacity > 0.03 else { return .inactive }
        return Self(media: abs(distance) < 1.5, effects: abs(distance) < 2.25)
    }
}
private struct NotebookPagePlaybackKey: EnvironmentKey {
    static let defaultValue: NotebookPagePlayback? = nil
}
extension EnvironmentValues {
    var notebookPagePlayback: NotebookPagePlayback? {
        get { self[NotebookPagePlaybackKey.self] }
        set { self[NotebookPagePlaybackKey.self] = newValue }
    }
}

struct NotebookStickerMotion: Equatable {
    var displacement: CGFloat = 0
    static let zero = Self()
    static func movableTemplateSubject(_ layer:PersonalLayer)->Bool {
        layer.isSticker && templateMediaCanMove(layer)
    }
    private static func templateMediaCanMove(_ layer:PersonalLayer)->Bool {
        layer.studioSlotIndex != nil && layer.locked != true && !layer.isEmptyPhotoFrame &&
        layer.studioOrnament == nil && layer.compositionGenerated != true &&
        layer.calendarSlotDate == nil && layer.calendarLabelDate == nil && layer.dailyPlacementEvent == nil &&
        layer.directLayoutGroup == nil && layer.motionPaused != true
    }
    func weight(_ layer: PersonalLayer, order: Int) -> CGFloat {
        // Template media are not ornaments. Include actual photo slots as
        // well as cutout slots; never jiggle locked/calendar/fixed structure.
        if Self.movableTemplateSubject(layer) { return 0.76 }
        if layer.isPhoto && Self.templateMediaCanMove(layer) { return 0.42 }
        if layer.locked == true || layer.motionPaused == true || layer.isPrimary || layer.isEmptyPhotoFrame ||
            layer.compositionGenerated == true || layer.calendarSlotDate != nil || layer.calendarLabelDate != nil ||
            layer.studioSlotIndex != nil || layer.studioInstanceMember == true { return 0 }
        if layer.isText { return 0.10 }
        if layer.isPhoto { return layer.photoMovie == nil ? 0.42 : 0.38 }
        if layer.isSticker { return 0.82 + CGFloat(max(0,order) % 4) * 0.035 }
        if layer.isDecoration { return layer.decorationMotion?.systemPreset != nil ? 0.35 : 0.22 }
        return 0.3
    }
    func offset(_ layer: PersonalLayer, order: Int) -> CGSize {
        NotebookStickerSpring.offset(displacement,weight:weight(layer,order:order))
    }
    func rotation(_ layer: PersonalLayer, order: Int) -> Double {
        NotebookStickerSpring.rotation(displacement,weight:weight(layer,order:order),order:order)
    }

}
/// A separate signal for loose artwork: pure page translation must not
/// invalidate every sticker when its local inertia is already zero.
@MainActor
final class NotebookLayerInertiaSignal: ObservableObject {
    struct Sample: Equatable {
        var displacement: CGFloat = 0
        var position: CGFloat = 0
    }
    @Published private(set) var sample = Sample()
    func update(displacement: CGFloat, position: CGFloat = 0) {
        let next = Sample(displacement: displacement, position: displacement == 0 ? 0 : position)
        if sample != next { sample = next }
    }
}

/// Presentation-only motion shared by card and reader.
struct NotebookReaderLayerInertia:ViewModifier {
    let layer:PersonalLayer
    let order:Int
    var displacement:CGFloat?=nil
    @Environment(\.notebookStickerMotion) private var inherited
    @Environment(\.notebookPagerLayerContext) private var pager
    @Environment(\.notebookReaderLayerContext) private var reader
    @ViewBuilder func body(content:Content)->some View {
        if NotebookStickerMotion.zero.weight(layer,order:order)==0 {content}
        else if let reader,displacement==nil {
            content.modifier(NotebookReaderLiveLayerInertia(signal:reader.layerInertia,layer:layer,order:order,enabled:true))
        } else if let pager,displacement==nil {
            content.modifier(NotebookPagerLayerProjection(driver:pager.motion.layerDriver,index:pager.index,
                weight:NotebookStickerMotion.zero.weight(layer,order:order),order:order,reduced:pager.reduced))
        } else {
            let motion=NotebookStickerMotion(displacement:displacement ?? inherited.displacement)
            content.rotationEffect(.degrees(motion.rotation(layer,order:order)))
                .offset(motion.offset(layer,order:order))
        }
    }
}
/// Only leaf presentation modifiers observe interactive reader samples.
@MainActor
final class NotebookReaderMotion:NSObject,ObservableObject {
    struct Sample:Equatable {
        var offset:CGFloat=0
        var inertia:CGFloat=0
    }
    @Published private(set) var sample=Sample()
    let layerInertia = NotebookLayerInertiaSignal()
    // Read-only cutouts use the same compositor as the native rail. The
    // reader has a single local displacement, independent of page index.
    let layerDriver = NotebookPagerLayerDriver()
    private var spring=NotebookStickerSpring()
    private var lastTime:CFTimeInterval?
    private var clock:CADisplayLink?
    private var flight:Flight?
    private struct Flight {
        let from:CGFloat
        let target:CGFloat
        let start:CFTimeInterval
        let duration:CFTimeInterval
        let motionEnabled:Bool
        let linear:Bool
        let trace:JournalTrace.Span
        let completion:()->Void
    }
    func update(offset:CGFloat,inertia:CGFloat) {
        let next=Sample(offset:offset,inertia:inertia)
        if next != sample {sample=next}
        layerInertia.update(displacement:inertia)
        layerDriver.update(position:0,displacement:inertia)
    }
    func drag(offset:CGFloat,motionEnabled:Bool,time:CFTimeInterval=CACurrentMediaTime()) {
        let dt=min(0.05,max(1.0/120.0,time-(lastTime ?? time-1.0/60.0)))
        lastTime=time
        if motionEnabled {spring.step(scrollVelocity:(offset-sample.offset)/CGFloat(dt),dt:CGFloat(dt))}
        else {spring=NotebookStickerSpring()}
        update(offset:offset,inertia:spring.displacement)
    }
    /// A new drag takes over the *displayed* position, not a model target.
    func interrupt() {
        clock?.invalidate();clock=nil
        if let flight {JournalTrace.end(flight.trace)}
        flight=nil;lastTime=nil
    }
    func settle(to target:CGFloat,duration:CFTimeInterval,motionEnabled:Bool,linear:Bool=false,traceName:StaticString="NotebookReaderSettle",completion:@escaping()->Void) {
        interrupt()
        let now=CACurrentMediaTime()
        flight=Flight(from:sample.offset,target:target,start:now,duration:max(0.01,duration),motionEnabled:motionEnabled,linear:linear,trace:JournalTrace.begin(traceName),completion:completion)
        lastTime=now
        let link=CADisplayLink(target:self,selector:#selector(tick(_:)))
        link.add(to:.main,forMode:.common);clock=link
    }
    @objc private func tick(_ link:CADisplayLink) {
        guard let flight else {interrupt();return}
        let p=min(1,max(0,(link.timestamp-flight.start)/flight.duration))
        let q=1-p
        let offset=flight.from+(flight.target-flight.from)*CGFloat(flight.linear ? p:1-q*q*q)
        drag(offset:offset,motionEnabled:flight.motionEnabled,time:link.timestamp)
        guard p>=1 else{return}
        let completion=flight.completion
        interrupt();spring=NotebookStickerSpring()
        update(offset:flight.target,inertia:0)
        completion()
    }
    func reset() {interrupt();spring=NotebookStickerSpring();update(offset:0,inertia:0)}
}
/// The cover uses the same interruptible presentation clock as reader turns,
/// but only its artwork and chrome depend on the sampled progress.
struct NotebookCoverProgressView<Content:View>:View {
    @ObservedObject var motion:NotebookReaderMotion
    @ViewBuilder let content:(CGFloat)->Content
    var body:some View {content(min(1,max(0,motion.sample.offset)))}
}
struct NotebookCoverChrome:ViewModifier {
    @ObservedObject var motion:NotebookReaderMotion
    let active:Bool
    let reader:Bool
    func body(content:Content)->some View {
        let progress=min(1,max(0,motion.sample.offset))
        content.opacity(active ? Double(reader ? min(1,max(0,(progress-0.55)/0.45)):1-progress):1)
    }
}
/// A reverse drag may cross halfway several times. Only the title follows
/// that boundary. The document anchor changes once, on a committed turn.
struct NotebookTurningTitle:View {
    @ObservedObject var motion:NotebookReaderMotion
    let source:String
    let destination:String
    let turn:ReaderPageTurn
    var body:some View {
        Text(turn.showsDestination(at:motion.sample.offset) ? destination:source)
            .contentTransition(.opacity)
    }
}

struct NotebookReaderPageOffset:ViewModifier {
    @ObservedObject var motion:NotebookReaderMotion
    var base:CGFloat=0
    func body(content:Content)->some View {content.offset(x:base+motion.sample.offset)}
}
struct NotebookReaderLiveLayerInertia:ViewModifier {
    @ObservedObject var signal:NotebookLayerInertiaSignal
    let layer:PersonalLayer
    let order:Int
    let enabled:Bool
    func body(content:Content)->some View {
        content.modifier(NotebookReaderLayerInertia(layer:layer,order:order,displacement:enabled ? signal.sample.displacement:0))
    }
}
/// The page receives a stable reference, not a frame-rate environment value.
/// Only loose layer modifiers subscribe; fixed structures never observe motion.
private struct NotebookReaderLayerContextKey:EnvironmentKey {
    static let defaultValue:NotebookReaderMotion?=nil
}
extension EnvironmentValues {
    var notebookReaderLayerContext:NotebookReaderMotion? {
        get {self[NotebookReaderLayerContextKey.self]}
        set {self[NotebookReaderLayerContextKey.self]=newValue}
    }
}
struct NotebookReaderAdjacentMotion:ViewModifier {
    let motion:NotebookReaderMotion
    func body(content:Content)->some View {
        content.environment(\.notebookReaderLayerContext,motion)
    }
}
private struct NotebookStickerMotionKey: EnvironmentKey {
    static let defaultValue = NotebookStickerMotion.zero
}
extension EnvironmentValues {
    var notebookStickerMotion: NotebookStickerMotion {
        get { self[NotebookStickerMotionKey.self] }
        set { self[NotebookStickerMotionKey.self] = newValue }
    }
}

/// Coarse mount/playback window. Frame-rate samples never invalidate the
/// collection builder; only quarter-page boundary changes do.
@MainActor
final class NotebookPagerWindow:ObservableObject {
    private struct Snapshot:Equatable {
        var position:CGFloat=0
        var arrivalIndex:Int?
    }
    @Published private var snapshot=Snapshot()
    var position:CGFloat {snapshot.position}
    var arrivalIndex:Int? {snapshot.arrivalIndex}
    static func admittedIndex(_ position:CGFloat,settled:Bool)->Int? {
        guard settled,position.isFinite,position>=(-0.15),position<CGFloat(Int.max/2),
              abs(position-position.rounded())<=0.15 else{return nil}
        return max(0,Int(position.rounded()))
    }
    static func bucket(_ position:CGFloat)->CGFloat {
        guard position.isFinite else{return 0}
        return (position*4).rounded(.down)/4
    }
    func update(_ value:CGFloat,settled:Bool=false) {
        let next=Snapshot(position:Self.bucket(value),arrivalIndex:Self.admittedIndex(value,settled:settled))
        if snapshot != next {snapshot=next}
    }
    func clearAdmission() {
        if snapshot.arrivalIndex != nil {snapshot=Snapshot(position:snapshot.position,arrivalIndex:nil)}
    }
}
struct NotebookPagerLayerContext {
    let motion:NotebookPagerMotion
    let index:Int
    let reduced:Bool
    var visibleMediaPriority=true
}
private struct NotebookPagerLayerContextKey:EnvironmentKey {
    static let defaultValue:NotebookPagerLayerContext?=nil
}
extension EnvironmentValues {
    var notebookPagerLayerContext:NotebookPagerLayerContext? {
        get {self[NotebookPagerLayerContextKey.self]}
        set {self[NotebookPagerLayerContextKey.self]=newValue}
    }
}
/// One dispatch per native pager sample. Prepared static textures register
/// their presentation layers directly; no per-texture SwiftUI observer.
/// Unsupported/live artwork uses the same narrowly scoped pose publication.
@MainActor
final class NotebookPagerLayerDriver:ObservableObject {
    struct Sample:Equatable {
        var position:CGFloat=0
        var displacement:CGFloat=0
    }
    struct Pose:Equatable {
        let offset:CGSize
        let angle:Double
        var affine:CGAffineTransform {
            CGAffineTransform(translationX:offset.width,y:offset.height)
                .rotated(by:CGFloat(angle * .pi/180))
        }
    }
    private final class Entry {
        weak var layer:CALayer?
        let index:Int
        let weight:CGFloat
        let order:Int
        let reduced:Bool
        init(layer:CALayer,index:Int,weight:CGFloat,order:Int,reduced:Bool) {
            self.layer=layer;self.index=index;self.weight=weight;self.order=order;self.reduced=reduced
        }
    }
    @Published private(set) var sample=Sample()
    private var entries:[ObjectIdentifier:Entry]=[:]
    var registeredCount:Int {entries.values.filter{$0.layer != nil}.count}
    static func pose(_ sample:Sample,index:Int,weight:CGFloat,order:Int,reduced:Bool)->Pose {
        let distance=abs(CGFloat(index)-sample.position)
        let d=reduced ? 0:sample.displacement*max(0.18,1-distance*0.23)
        return Pose(offset:NotebookStickerSpring.offset(d,weight:weight),
                    angle:NotebookStickerSpring.rotation(d,weight:weight,order:order))
    }
    func register(_ layer:CALayer,index:Int,weight:CGFloat,order:Int,reduced:Bool) {
        let key=ObjectIdentifier(layer)
        if let old=entries[key],old.layer===layer,old.index==index,old.weight==weight,old.order==order,old.reduced==reduced {return}
        entries[key]=Entry(layer:layer,index:index,weight:weight,order:order,reduced:reduced)
        CATransaction.begin();CATransaction.setDisableActions(true)
        layer.setAffineTransform(Self.pose(sample,index:index,weight:weight,order:order,reduced:reduced).affine)
        CATransaction.commit()
    }
    func remove(_ layer:CALayer) {
        entries.removeValue(forKey:ObjectIdentifier(layer))
        CATransaction.begin();CATransaction.setDisableActions(true)
        layer.setAffineTransform(.identity)
        CATransaction.commit()
    }
    func update(position:CGFloat,displacement:CGFloat) {
        // Pure rail position updates at rest must not wake every live asset.
        let next=displacement==0 ? Sample():Sample(position:position,displacement:displacement)
        guard sample != next else{return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        var stale:[ObjectIdentifier]=[]
        for (key,entry) in entries {
            guard let layer=entry.layer else{stale.append(key);continue}
            // Registration and reuse already reset stationary layers.
            guard !entry.reduced,entry.weight != 0 else{continue}
            layer.setAffineTransform(Self.pose(next,index:entry.index,weight:entry.weight,order:entry.order,reduced:false).affine)
        }
        CATransaction.commit()
        for key in stale {entries.removeValue(forKey:key)}
        sample=next
    }
}

struct NotebookPagerLayerProjection:ViewModifier {
    @ObservedObject var driver:NotebookPagerLayerDriver
    let index:Int
    let weight:CGFloat
    let order:Int
    let reduced:Bool
    func body(content:Content)->some View {
        let pose=NotebookPagerLayerDriver.pose(driver.sample,index:index,weight:weight,order:order,reduced:reduced)
        content.rotationEffect(.degrees(pose.angle)).offset(pose.offset)
    }
}

/// Immutable per-page preparation, independent of every display-link sample.
struct NotebookPagerPagePlan {
    let page:PersonalPage
    let size:CGSize
    let motionCount:Int
    let accessibilityTitle:String
}
/// Read UIKit's existing scroll offset without taking its delegate or
/// installing a competing recognizer. Only mounted card views observe samples.
@MainActor
final class NotebookPagerMotion: NSObject, ObservableObject {
    struct Sample: Equatable {
        var position: CGFloat = 0
        var displacement: CGFloat = 0
        var moving = false
    }
    @Published private(set) var sample = Sample()
    let window=NotebookPagerWindow()
    let layerDriver=NotebookPagerLayerDriver()
    private weak var scroll: UIScrollView?
    private(set) var stripStart: CGFloat?

    // Drive the same native rail, with no parallel selection or persistence.
    // Calling scrollTo on the document root for each touch sample would
    // discard the fractional page position and invalidate the whole browser.
    func beginStrip() {
        guard let scroll, !scroll.isTracking else { return }
        scroll.setContentOffset(scroll.contentOffset, animated:false)
        stripStart = (scroll.contentOffset.x + scroll.adjustedContentInset.left)/stride
        spring = NotebookStickerSpring()
    }
    func moveStrip(_ translation: CGFloat, count: Int) {
        guard let start=stripStart, let scroll else { return }
        let p = NotebookStripGeometry.position(from:start,translation:translation,count:count)
        let x = p*stride - scroll.adjustedContentInset.left
        scroll.setContentOffset(CGPoint(x:x,y:scroll.contentOffset.y),animated:false)
    }
    func endStrip() { stripStart = nil }
    func cancelStrip() {
        guard let start=stripStart else { return }
        stripStart=nil
        if let scroll {
            let x=start.rounded()*stride-scroll.adjustedContentInset.left
            scroll.setContentOffset(CGPoint(x:x,y:scroll.contentOffset.y),animated:false)
        }
    }

    var isScrolling:Bool {
        if stripStart != nil || initialFocus != nil { return true }
        guard let scroll else{return false}
        return scroll.isTracking || scroll.isDragging || scroll.isDecelerating || sample.moving
    }
    private var lastScrollActivity=ProcessInfo.processInfo.systemUptime
    private var preparationPaused=false
    // Initial native layout can report offset zero before scrollTo reaches
    // the remembered page. Do not mount/decode the wrong set of pages first.
    private var initialFocus: (index: CGFloat, deadline: TimeInterval)?
    func primeInitialPage(index: Int) {
        let position = CGFloat(max(0,index))
        initialFocus = (position, ProcessInfo.processInfo.systemUptime + 0.35)
        spring = NotebookStickerSpring()
        sample = Sample(position:position)
        window.update(position,settled:false)
        layerDriver.update(position:position,displacement:0)
        if let link { previousTime=0;link.isPaused=false }
    }
    /// Only the homepage uses duplicate seam targets. Move to the identical
    /// logical page without feeding a large artificial velocity into the spring.
    func recenterLoopPage(index: Int) {
        guard let scroll, !scroll.isTracking, !scroll.isDragging, !scroll.isDecelerating else { return }
        primeInitialPage(index: index)
        let x = CGFloat(index) * stride - scroll.adjustedContentInset.left
        scroll.setContentOffset(CGPoint(x: x, y: scroll.contentOffset.y), animated: false)
    }
    private var preparationQuietUntil:TimeInterval=0
    func deferPreparation(until deadline:TimeInterval) {
        preparationQuietUntil=max(preparationQuietUntil,deadline)
    }
    func pausePreparation(_ paused:Bool) {
        guard paused != preparationPaused else{return}
        preparationPaused=paused;lastScrollActivity=ProcessInfo.processInfo.systemUptime
    }
    func canPrepare(index:Int,strip:Bool=false)->Bool {
        guard !preparationPaused,initialFocus == nil,scroll?.window != nil,!isScrolling,sample.displacement==0,
              ProcessInfo.processInfo.systemUptime-lastScrollActivity>=0.35,
              ProcessInfo.processInfo.systemUptime>=preparationQuietUntil else{return false}
        return abs(CGFloat(index)-sample.position)<(strip ? 7:1.5)
    }
    private var link: CADisplayLink?
    private var offsetObservation: NSKeyValueObservation?
    private var previousOffset: CGFloat = 0
    private var previousTime: CFTimeInterval = 0
    private var spring = NotebookStickerSpring()
    private var stride: CGFloat = 1
    private var reduced = false
    private var planRevision:UInt64?
    private var planViewport=CGSize.zero
    private var planPresentation:NotebookBrowsePresentation = .cards
    private var plans:[String:NotebookPagerPagePlan]=[:]
    private var planOrder:[String]=[]
    func preparedPage(_ key:String,revision:UInt64,viewport:CGSize,presentation:NotebookBrowsePresentation = .cards,build:()->NotebookPagerPagePlan)->NotebookPagerPagePlan {
        if planRevision != revision || planViewport != viewport || planPresentation != presentation {
            plans.removeAll();planOrder.removeAll();planRevision=revision;planViewport=viewport;planPresentation=presentation
        }
        if let cached=plans[key] {return cached}
        let value=build()
        if planOrder.count>=24 {plans.removeValue(forKey:planOrder.removeFirst())}
        plans[key]=value;planOrder.append(key)
        return value
    }
    func connect(_ view: UIScrollView, stride: CGFloat, reduced: Bool) {
        let changed = self.stride != max(1,stride) || self.reduced != reduced
        self.stride = max(1, stride); self.reduced = reduced
        if scroll === view, let link {
            if changed {
                window.clearAdmission()
                previousOffset = view.contentOffset.x + view.adjustedContentInset.left
                spring = NotebookStickerSpring()
                link.isPaused = false
            }
            return
        }
        let pendingFocus = initialFocus
        stop()
        initialFocus = pendingFocus.map { ($0.index, ProcessInfo.processInfo.systemUptime + 0.35) }
        scroll = view
        lastScrollActivity=ProcessInfo.processInfo.systemUptime
        previousOffset = view.contentOffset.x + view.adjustedContentInset.left
        if let initialFocus { sample = Sample(position:initialFocus.index) }
        else { sample = Sample(position:previousOffset / self.stride) }
        window.update(sample.position,settled:false)
        let display = CADisplayLink(target: self, selector: #selector(tick(_:)))
        display.add(to: .main, forMode: .common)
        link = display
        offsetObservation = view.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self,let link=self.link else{return}
                self.lastScrollActivity=ProcessInfo.processInfo.systemUptime
                if link.isPaused {
                    self.previousTime=0;link.isPaused=false
                }
            }
        }
    }
    func stop() {
        endStrip()
        offsetObservation?.invalidate(); offsetObservation = nil
        link?.invalidate(); link = nil; scroll = nil
        previousTime = 0; spring = NotebookStickerSpring()
        initialFocus=nil
        layerDriver.update(position:0,displacement:0)
        window.clearAdmission()
        preparationQuietUntil=0
    }
    @objc private func tick(_ display: CADisplayLink) {
        guard let scroll, scroll.window != nil else { stop(); return }
        let offset = scroll.contentOffset.x + scroll.adjustedContentInset.left
        if let focus=initialFocus {
            let reached=abs(offset/stride-focus.index)<0.05
            if !reached && !scroll.isTracking && !scroll.isDragging &&
                stripStart == nil && ProcessInfo.processInfo.systemUptime < focus.deadline {
                previousOffset=offset;previousTime=display.timestamp
                return
            }
            initialFocus=nil
            // Initial positioning is not a user flick and must not inject
            // velocity into the sticker spring.
            previousOffset=offset;previousTime=display.timestamp
        }
        let dt = previousTime == 0 ? 1.0 / 60.0 : min(0.05, max(0.001, display.timestamp - previousTime))
        let moving = scroll.isDragging || scroll.isDecelerating || abs(offset - previousOffset) > 0.05
        let speed = (offset - previousOffset) / CGFloat(dt)
        previousTime = display.timestamp; previousOffset = offset
        if reduced { spring = NotebookStickerSpring() }
        else if moving || !spring.settled {
            // Native deceleration may finish before local inertia. Keep one
            // existing display link alive for the damped release, not a new one per layer.
            spring.step(scrollVelocity: moving ? speed : 0, dt: CGFloat(dt))
        }
        let next = Sample(position: offset / stride, displacement: spring.displacement, moving: moving)
        if moving || spring.displacement != 0 || spring.velocity != 0 {
            lastScrollActivity=ProcessInfo.processInfo.systemUptime
        }
        layerDriver.update(position:next.position,displacement:next.displacement)
        if next != sample { sample = next }
        let settled = !moving && !scroll.isTracking && stripStart==nil
        window.update(next.position,settled:settled)
        if settled && spring.settled { display.isPaused = true }
    }
}
/// The native rail supplies real page targets and scroll physics; artwork
/// is a bounded overlay in the SAME scroll content. This avoids the lazy
/// stack discarding outer pages whose projected rectangles are still visible.
/// Hit testing stays on the transformed real buttons, not fake page slots.
@MainActor
struct NotebookPagerArtwork<Content:View>: View, Animatable {
    let motion:NotebookPagerMotion
    @ObservedObject private var window:NotebookPagerWindow
    let keys:[String]
    let viewport:CGSize
    let reduced:Bool
    let presentation:NotebookBrowsePresentation
    var playbackEnabled:Bool
    let arrivalKey:String?
    let shelfMotion:NotebookReaderMotion
    let shelfFlightActive:Bool
    nonisolated var openingProgress:CGFloat
    nonisolated var animatableData:CGFloat {
        get {openingProgress}
        set {openingProgress=newValue}
    }
    let revision:UInt64
    let prepare:(String)->NotebookPagerPagePlan
    let content:(String,Int,NotebookPagerPagePlan)->Content
    init(motion:NotebookPagerMotion,keys:[String],viewport:CGSize,reduced:Bool,presentation:NotebookBrowsePresentation = .cards,playbackEnabled:Bool=true,openingProgress:CGFloat=1,
         arrivalKey:String?=nil,revision:UInt64,shelfMotion:NotebookReaderMotion,shelfFlightActive:Bool,prepare:@escaping(String)->NotebookPagerPagePlan,@ViewBuilder content:@escaping(String,Int,NotebookPagerPagePlan)->Content) {
        self.motion=motion;self._window=ObservedObject(wrappedValue:motion.window);self.keys=keys;self.viewport=viewport;self.reduced=reduced;self.presentation=presentation;self.playbackEnabled=playbackEnabled;self.openingProgress=openingProgress;self.arrivalKey=arrivalKey
        self.revision=revision;self.shelfMotion=shelfMotion;self.shelfFlightActive=shelfFlightActive;self.prepare=prepare;self.content=content
    }
    private func plan(_ key:String)->NotebookPagerPagePlan {
        motion.preparedPage(key,revision:revision,viewport:viewport,presentation:presentation){prepare(key)}
    }
    var body:some View {
        let stride=NotebookBrowseGeometry.stride(viewport.width,reduced:reduced,presentation:presentation)
        // During cover motion the rail only needs its immediate shoulders.
        // Once visible keep every potentially exposed mixed-ratio card.
        let radius:CGFloat=NotebookBrowseGeometry.artworkRadius(presentation:presentation,shelfFlight:shelfFlightActive)
        let indices=NotebookBrowseGeometry.visibleIndices(position:window.position,count:keys.count).filter {
            abs(CGFloat($0)-window.position)<radius
        }
        let prepared=Dictionary(uniqueKeysWithValues:indices.map{($0,plan(keys[$0]))})
        let widths=prepared.mapValues{ $0.size.width }
        let load=playbackEnabled ? indices.reduce(0) { total,index in
            total+(abs(CGFloat(index)-window.position)<1.5 ? (prepared[index]?.motionCount ?? 0):0)
        }:0
        ZStack(alignment:.topLeading) {
            ForEach(Array(indices.map { (index:$0,key:keys[$0]) }),id:\.key) { item in
                if let page=prepared[item.index] {
                    let distance=CGFloat(item.index)-window.position
                    let playback=NotebookPagePlayback.visible(distance:distance,opacity:1,enabled:playbackEnabled)
                    content(item.key,item.index,page)
                        .environment(\.notebookPagePlayback,playback)
                        .environment(\.notebookArrivalEligible,window.arrivalIndex==item.index && arrivalKey==item.key)
                        .environment(\.notebookDefaultArrivalEnabled,!reduced)
                        .environment(\.journalMotionLoad,max(1,load))
                        .environment(\.notebookPagerLayerContext,NotebookPagerLayerContext(motion:motion,index:item.index,reduced:reduced,visibleMediaPriority:abs(distance)<0.75))
                        .modifier(NotebookProjectedCard(motion:motion,index:item.index,count:keys.count,viewport:viewport,
                            pageWidth:page.size.width,widths:widths,reduced:reduced,presentation:presentation,opening:openingProgress,shelfMotion:shelfMotion,shelfFlightActive:shelfFlightActive))
                }
            }
        }.frame(width:max(stride,CGFloat(keys.count)*stride),height:viewport.height,alignment:.topLeading)
            .onChange(of:shelfFlightActive || !playbackEnabled || openingProgress<0.999,initial:true){_,paused in
                motion.pausePreparation(paused)
            }
    }
}

/// Projection is the sole per-frame card subscriber; artwork, asset
/// selection and page preparation remain outside the moving modifier.
enum NotebookPagingRetreat {
    static func progress(distance:CGFloat,reduced:Bool)->CGFloat {
        guard !reduced,distance.isFinite else{return 0}
        let t=min(1,abs(distance)*2)
        return t*t*(3-2*t)
    }
}

struct NotebookProjectedCard:ViewModifier {
    @ObservedObject var motion:NotebookPagerMotion
    let index:Int
    let count:Int
    let viewport:CGSize
    let pageWidth:CGFloat
    let widths:[Int:CGFloat]
    let reduced:Bool
    let presentation:NotebookBrowsePresentation
    let opening:CGFloat
    @ObservedObject var shelfMotion:NotebookReaderMotion
    let shelfFlightActive:Bool
    func body(content:Content)->some View {
        let position=motion.sample.position
        let focusPosition=min(CGFloat(max(0,count-1)),max(0,position))
        let lo=Int(floor(focusPosition)),hi=min(max(0,count-1),lo+1)
        let fraction=focusPosition-CGFloat(lo)
        let focus=(widths[lo] ?? pageWidth)*(1-fraction)+(widths[hi] ?? pageWidth)*fraction
        let distance=CGFloat(index)-position
        let reveal = HomeVisualGeometry.readerChrome(shelfFlightActive ? shelfMotion.sample.offset:opening)
        let p=NotebookBrowseGeometry.projection(distance:distance,width:viewport.width,reduced:reduced,
            focusWidth:focus,pageWidth:pageWidth,presentation:presentation)
        // The solid cover owns the center during a shelf flight. Neighbors
        // enter from outside the viewport, never from underneath that cover.
        let weight = min(1,abs(distance))
        let spread = presentation == .fullScreen ? 0:(distance < 0 ? -1.0 : 1.0) * viewport.width * 0.25 * (1-reveal) * weight
        Group {
            if presentation == .fullScreen {
                // Transform the paper and ambient fill together, keeping native paging geometry.
                let retreat=NotebookPagingRetreat.progress(distance:distance,reduced:reduced)
                content.clipShape(RoundedRectangle(cornerRadius:24*retreat,style:.continuous))
                    .scaleEffect(1-0.046*retreat)
            } else {
                content.modifier(NotebookPageLighting(projection:p,radius:HomeVisualGeometry.paperRadius(width:pageWidth)))
            }
        }
            .opacity(p.opacity * Double(presentation == .fullScreen ? reveal:(1 - (1-reveal)*weight)))
            .position(x:(CGFloat(index)+0.5)*NotebookBrowseGeometry.stride(viewport.width,reduced:reduced,presentation:presentation),y:viewport.height/2)
            .offset(x:p.offset + spread)
            .zIndex(presentation == .fullScreen ? 0:p.depth)
            .allowsHitTesting(p.opacity>0.03)
            .accessibilityHidden(p.opacity<=0.03)
    }
}

/// One rail and one paper renderer for both modes; only native snapping
/// and browse chrome differ. Full-screen paper retains its aspect ratio.
struct NotebookBrowseSnap:ViewModifier {
    let presentation:NotebookBrowsePresentation
    @ViewBuilder func body(content:Content)->some View {
        if presentation == .fullScreen {content.scrollTargetBehavior(.paging)}
        else {content.scrollTargetBehavior(.viewAligned)}
    }
}
struct NotebookBrowsePaperEdge:ViewModifier {
    let presentation:NotebookBrowsePresentation
    let width:CGFloat
    @ViewBuilder func body(content:Content)->some View {
        if presentation == .fullScreen {content.clipped()}
        else {content.modifier(NotebookPaperEdge(radius:HomeVisualGeometry.paperRadius(width:width)))}
    }
}

/// One soft card silhouette. The artwork itself retains its original
/// material, color, motion, layout and export; only browse chrome changes.
struct NotebookPaperEdge:ViewModifier {
    let radius:CGFloat
    var depth:CGFloat=1
    func body(content:Content)->some View {
        let d=Double(min(1,max(0,depth)))
        let shape=RoundedRectangle(cornerRadius:radius,style:.continuous)
        content.clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.42),lineWidth:0.7).allowsHitTesting(false)
            }
            // One composited shadow, no simulated stacked paper edges.
            .background {
                shape.fill(.white)
                    .shadow(color:.black.opacity(0.10*d),radius:12,y:6)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
    }
}

/// Identical light treatment in the live pager and the shared-element
/// zoom; no gradient or perspective discontinuity on route handoff.
struct NotebookPageLighting:ViewModifier {
    let projection:NotebookBrowseGeometry.Projection
    let radius:CGFloat
    func body(content:Content)->some View {
        content
            .overlay {
                LinearGradient(colors:[.black.opacity(0.055),.clear,.black.opacity(0.025)],startPoint:.leading,endPoint:.trailing)
                    .opacity(Double(projection.light))
                    .clipShape(RoundedRectangle(cornerRadius:radius,style:.continuous))
                    .allowsHitTesting(false)
            }
            .scaleEffect(projection.scale*projection.perspectiveScale)
            .rotation3DEffect(.degrees(projection.degrees),axis:(x:0,y:1,z:0),perspective:0.36)
    }
}

/// Side pages expand outward and flatten as the center sheet zooms.
/// The interpolation is evaluated per animation frame, not just at endpoints.
@MainActor
struct NotebookNeighborZoom<Content:View>:View,Animatable {
    let distance:CGFloat
    let viewport:CGRect
    let browseSize:CGSize
    let centerBrowseWidth:CGFloat
    let readerRect:CGRect
    let content:Content
    nonisolated var progress:CGFloat
    nonisolated var animatableData:CGFloat {
        get {progress}
        set {progress=newValue}
    }
    init(distance:CGFloat,viewport:CGRect,browseSize:CGSize,centerBrowseWidth:CGFloat,readerRect:CGRect,progress:CGFloat,@ViewBuilder content:()->Content) {
        self.distance=distance;self.viewport=viewport;self.browseSize=browseSize
        self.centerBrowseWidth=centerBrowseWidth;self.readerRect=readerRect;self.progress=progress;self.content=content()
    }
    var body:some View {
        let q=min(1,max(0,progress))
        let ratio=max(0.01,browseSize.width/max(1,browseSize.height))
        let finalWidth=min(readerRect.width, max(1,viewport.height)*ratio)
        let width=browseSize.width+(finalWidth-browseSize.width)*q
        let centerWidth=centerBrowseWidth+(readerRect.width-centerBrowseWidth)*q
        let p=NotebookBrowseGeometry.projection(distance:distance,width:viewport.width,reduced:false,
                                                 focusWidth:centerWidth,pageWidth:width,reading:q)
        let centerY=viewport.midY+(readerRect.midY-viewport.midY)*q
        let radius=HomeVisualGeometry.paperRadius(width:width,reading:q)/max(0.01,width/finalWidth)
        content.frame(width:finalWidth,height:finalWidth/ratio)
            .modifier(NotebookPaperEdge(radius:radius,depth:1-q))
            .modifier(NotebookPageLighting(projection:p,radius:radius))
            .scaleEffect(width/max(1,finalWidth))
            .position(x:viewport.midX+distance*NotebookBrowseGeometry.stride(viewport.width),y:viewport.midY)
            .offset(x:p.offset,y:centerY-viewport.midY)
            .opacity(p.opacity*Double(1-q*q))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct HomeNotebookCoverFrames: PreferenceKey {
    static let defaultValue: [String:CGRect] = [:]
    static func reduce(value: inout [String:CGRect], nextValue: () -> [String:CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

/// One progress value, separate cover and actual inner artwork. No asset
/// morphing: the front cover always keeps its measured physical proportion.
@MainActor
struct NotebookCoverOpening<Cover:View,Paper:View>: View, Animatable {
    let source: CGRect
    let inner: CGRect
    nonisolated var progress: CGFloat
    let cover: Cover
    let paper: Paper
    init(source:CGRect,inner:CGRect,progress:CGFloat,@ViewBuilder cover:()->Cover,@ViewBuilder paper:()->Paper) {
        self.source=source;self.inner=inner;self.progress=progress
        self.cover=cover();self.paper=paper()
    }
    nonisolated var animatableData: CGFloat {
        get {progress}
        set {progress=newValue}
    }
    var body: some View {
        let ratio=max(0.01,source.width/max(1,source.height))
        let w=min(max(inner.width,source.width),max(inner.height,source.height)*ratio)
        let h=w/ratio
        let target=CGRect(x:inner.midX-w/2,y:inner.midY-h/2,width:w,height:h)
        let pose = HomeVisualGeometry.coverFlight(progress, referenceWidth: max(inner.width / NotebookBrowseGeometry.paperFraction, source.width))
        let y = pose.centerY(from:source.midY,to:inner.midY)
        let rect = JournalMotion.coverFrame(source: source, destination: target, progress: pose.travel)
        let innerScale=min(1,min(source.width/max(1,inner.width),source.height/max(1,inner.height)))
        let startInner=CGRect(x:source.midX-inner.width*innerScale/2,y:source.midY-inner.height*innerScale/2,
                              width:inner.width*innerScale,height:inner.height*innerScale)
        let paperRect = JournalMotion.coverFrame(source: startInner, destination: inner, progress: pose.travel)

        ZStack {
            paper.environment(\.notebookPagePlayback,NotebookPagePlayback(media:pose.paperOpacity>0.02,effects:pose.paperOpacity>0.02))
                // A fixed layout and decode size throughout the flight.
                // The compositor scales the existing surface instead of
                // relaying out every sticker and image every frame.
                .frame(width:max(1,inner.width),height:max(1,inner.height))
                .scaleEffect(x:paperRect.width/max(1,inner.width),y:paperRect.height/max(1,inner.height))
                .position(x:inner.midX,y:inner.midY)
                .offset(x:paperRect.midX-inner.midX,y:y-inner.midY)
                .opacity(pose.paperOpacity)
            cover.frame(width:max(1,source.width),height:max(1,source.height))
                .environment(\.notebookCoverBend,pose.angle)
                .scaleEffect(x:rect.width/max(1,source.width),y:rect.height/max(1,source.height))
                .rotationEffect(.degrees(pose.tilt))
                .opacity(pose.coverOpacity)
                .position(x:source.midX,y:source.midY)
                .offset(x:rect.midX-source.midX,y:y-source.midY)
        }
    }
}


/// Playback continuity belongs to a browsing session, not a particular SwiftUI
/// renderer. Browse, flight and reader share an epoch and a bounded last-frame
/// cache. Offscreen surfaces still cancel decoding; no background player pool.
@MainActor
final class NotebookPlaybackContinuity {
    private var phases=NotebookPlaybackPhaseState()
    // Unlike a decoder cache, an authored arrival must not replay just
    // because many images were decoded. One timestamp per page/session.
    private var arrivalEpochs:[String:TimeInterval]=[:]
    private var skippedArrivals:Set<String>=[]
    private(set) var sessionID=UUID()
    func arrivalSkipped(_ page:String)->Bool {skippedArrivals.contains(page)}
    func skipArrival(_ page:String) {skippedArrivals.insert(page)}
    func arrivalEpoch(_ page:String)->TimeInterval? {arrivalEpochs[page]}
    func arrivalFinished(_ page:String,duration:Double,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->Bool {
        if skippedArrivals.contains(page) {return true}
        guard let epoch=arrivalEpochs[page] else{return false}
        return now-epoch>=duration
    }
    private var recent:[String]=[]
    private var frameKeys:[String:String]=[:]
    private let images=NSCache<NSString,UIImage>()

    init() {
        images.countLimit=64
        images.totalCostLimit=32*1024*1024
    }
    func elapsed(_ key:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval {
        phases.elapsed(key,now:now)
    }
    func beginArrival(_ page:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval {
        if let start=arrivalEpochs[page] {return start}
        arrivalEpochs[page]=now
        if ProcessInfo.processInfo.environment["MOMENTS_PERF_TRACE"]=="1" {
            JournalTrace.event("NotebookArrivalAdmitted")
        }
        return now
    }
    func arrivalElapsed(_ page:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval? {
        arrivalEpochs[page].map {max(0,now-$0)}
    }
    func lastSample(_ key:String)->Double? {phases.lastSample(key)}
    func rememberSample(_ value:Double,for key:String) {
        phases.rememberSample(value,key:key)
    }
    func lastFrame(_ key:String)->(image:UIImage,key:String)? {
        guard let image=images.object(forKey:key as NSString),let frame=frameKeys[key] else{return nil}
        touch(key)
        return (image,frame)
    }
    func remember(_ image:UIImage,frame:String,for key:String) {
        touch(key)
        frameKeys[key]=frame
        let cost=(image.cgImage.map { $0.bytesPerRow*$0.height }) ?? 0
        images.setObject(image,forKey:key as NSString,cost:cost)
    }
    private func touch(_ key:String) {
        if let index=recent.firstIndex(of:key) {recent.remove(at:index)}
        recent.append(key)
        if recent.count>96 {
            let old=recent.removeFirst()
            frameKeys.removeValue(forKey:old)
            images.removeObject(forKey:old as NSString)
        }
    }
    func releaseFrames() {
        // Memory pressure must not replay authored entrance or reset clocks.
        frameKeys.removeAll();recent.removeAll();images.removeAllObjects()
    }
    func reset() {
        sessionID=UUID()
        phases.reset();arrivalEpochs.removeAll();skippedArrivals.removeAll();recent.removeAll();frameKeys.removeAll();images.removeAllObjects()
    }
}

struct NotebookPlaybackScope {
    let continuity:NotebookPlaybackContinuity
    let page:String
    func key(_ asset:String)->String {page+"|"+asset}
    func layer(_ id:UUID)->Self { .init(continuity:continuity,page:page+"|layer:"+id.uuidString) }
}
private struct NotebookPlaybackScopeKey:EnvironmentKey {
    static let defaultValue:NotebookPlaybackScope?=nil
}
extension EnvironmentValues {
    var notebookPlaybackScope:NotebookPlaybackScope? {
        get {self[NotebookPlaybackScopeKey.self]}
        set {self[NotebookPlaybackScopeKey.self]=newValue}
    }
}
