import SwiftUI
import UIKit

/// Geometry is shared by the native scroll and the paper preview. No change
/// to stored artwork, page IDs, or the editor's gesture/transaction ownership.
enum NotebookBrowseGeometry {
    static func stride(_ width: CGFloat) -> CGFloat { max(1, width * 0.53) }
    static func paperSize(in viewport: CGSize, extent: CGSize) -> CGSize {
        let ratio = max(0.01, extent.width / max(1, extent.height))
        let w = min(max(1, viewport.width * 0.76), max(1, viewport.height - 16) * ratio)
        return CGSize(width: w, height: w / ratio)
    }
    struct Projection {
        let offset: CGFloat
        let degrees: Double
        let scale: CGFloat
        let opacity: Double
        let depth: Double
        let light: CGFloat
        var perspectiveScale: CGFloat { 1000 / (1000 + 48 * light) }
    }
    static func projection(distance d: CGFloat, width: CGFloat, reduced: Bool,
                           focusWidth:CGFloat?=nil,pageWidth:CGFloat?=nil,
                           reading:CGFloat=0,reveal:CGFloat=1) -> Projection {
        let a = abs(d), sign: CGFloat = d < 0 ? -1 : 1
        let u = min(a, 1)
        let read = min(1,max(0,reading))
        let appear = min(1,max(0,reveal))
        let e = sin(u * .pi / 2)*(1-read)
        // The HTML reference uses a 49.3%-width side spacing with a
        // continuous sine shoulder. Preserve a separation floor for mixed
        // legacy page widths so that the central page remains unobstructed.
        let targetStride = max(width * (0.52 + (0.999-0.52)*read), ((focusWidth ?? width * 0.76) + (pageWidth ?? width * 0.76) * 0.80) / 2 + 6)
        let target = sign * (targetStride * (u + 0.17 * sin(.pi * u)) + max(0, a - 1) * width * 0.185) * appear
        let edge = min(1, max(0, 3.05 - a))
        // Retain the established subtle separation from the focused page.
        let fade = (1-0.10*e) * edge * (a < 0.001 ? 1 : appear)
        return Projection(offset: reduced ? 0 : target - d * stride(width),
                          degrees: reduced ? 0 : Double(-sign * 20 * e),
                          scale: reduced ? 1 : 1 - 0.13 * e,
                          opacity: reduced ? Double(edge) : Double(fade),
                          depth: -Double(a), light: reduced ? 0 : e)
    }
    static func visibleIndices(position:CGFloat,count:Int)->Range<Int> {
        guard count>0,position.isFinite else{return 0..<0}
        let center=min(CGFloat(count-1),max(0,position))
        let lo=max(0,Int(floor(center))-5),hi=min(count,Int(ceil(center))+6)
        return lo..<hi
    }
    static func shouldMount(distance:CGFloat)->Bool { distance.isFinite && abs(distance)<3.05 }

    // Re-grabbing must not jump by the recognition threshold. The base
    // compensates for translation accumulated before gesture recognition.
    static func regrabBase(presentation:CGFloat,translation:CGFloat,travel:CGFloat=1)->CGFloat {
        presentation-translation/max(0.001,travel)
    }
    static func returnProgress(base:CGFloat,translation:CGFloat,travel:CGFloat=270)->CGFloat {
        min(1,max(0,base+translation/max(1,travel)))
    }
    static func shouldFinishReturn(progress:CGFloat,translation:CGSize,projected:CGSize)->Bool {
        let predicted=returnProgress(base:progress,translation:projected.height-translation.height)
        if translation.height>12 && predicted>0.55 {return false}
        return progress<=0.58 || (translation.height < -20 && predicted<0.56) || readerReturn(translation:translation,projected:projected)
    }

    static func readerReturn(translation: CGSize, projected: CGSize) -> Bool {
        let up = -translation.height
        return up > abs(translation.width) * 1.4 &&
            (up >= 92 || (up >= 27 && -projected.height >= 190))
    }
}

/// Continuous damped spring. One state per browser, never per sticker.
/// Driving force is scroll velocity, not a new animation on page selection.
struct NotebookStickerSpring {
    var displacement: CGFloat = 0
    var velocity: CGFloat = 0
    mutating func step(scrollVelocity: CGFloat, dt: CGFloat) {
        let duration = min(max(dt, 0), 0.05)
        let count = max(1, Int(ceil(duration / (1.0 / 120.0))))
        let h = duration / CGFloat(count)
        let target = min(10, max(-10, -scrollVelocity * 0.022))
        for _ in 0..<count {
            velocity += (320 * (target - displacement) - 18 * velocity) * h
            displacement = min(10, max(-10, displacement + velocity * h))
        }
        if abs(target) < 0.01 && abs(displacement) < 0.035 && abs(velocity) < 0.5 {
            displacement = 0; velocity = 0
        }
    }
}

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
    func weight(_ layer: PersonalLayer, order: Int) -> CGFloat {
        if layer.locked == true || layer.isPrimary || layer.isEmptyPhotoFrame || layer.compositionGenerated == true || layer.calendarSlotDate != nil || layer.calendarLabelDate != nil || layer.studioSlotIndex != nil || layer.studioInstanceMember == true { return 0 }
        if layer.isText { return 0.12 }
        if layer.isPhoto { return layer.photoMovie == nil ? 0.26 : 0.34 }
        if layer.isDecoration { return layer.decorationMotion?.systemPreset != nil ? 0.52 : 0.28 }
        return 0.68 + CGFloat(order % 4) * 0.06
    }
    func offset(_ layer: PersonalLayer, order: Int) -> CGSize {
        let w = weight(layer, order: order)
        return CGSize(width: displacement * w * 0.7, height: -abs(displacement) * w * 0.18)
    }
    func rotation(_ layer: PersonalLayer, order: Int) -> Double {
        Double(displacement * weight(layer, order: order) * (order % 2 == 0 ? -0.39 : 0.5))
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
            content.modifier(NotebookReaderLiveLayerInertia(motion:reader,layer:layer,order:order,enabled:true))
        } else if let pager,displacement==nil {
            content.modifier(NotebookPagerLayerProjection(motion:pager.motion,index:pager.index,layer:layer,order:order,reduced:pager.reduced))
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
struct NotebookReaderPageOffset:ViewModifier {
    @ObservedObject var motion:NotebookReaderMotion
    var base:CGFloat=0
    func body(content:Content)->some View {content.offset(x:base+motion.sample.offset)}
}
struct NotebookReaderLiveLayerInertia:ViewModifier {
    @ObservedObject var motion:NotebookReaderMotion
    let layer:PersonalLayer
    let order:Int
    let enabled:Bool
    func body(content:Content)->some View {
        content.modifier(NotebookReaderLayerInertia(layer:layer,order:order,displacement:enabled ? motion.sample.inertia:0))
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
    @Published private(set) var position:CGFloat=0
    static func bucket(_ position:CGFloat)->CGFloat {
        guard position.isFinite else{return 0}
        return (position*4).rounded(.down)/4
    }
    func update(_ value:CGFloat) {
        let next=Self.bucket(value)
        if position != next {position=next}
    }
}
struct NotebookPagerLayerContext {
    let motion:NotebookPagerMotion
    let index:Int
    let reduced:Bool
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
struct NotebookPagerLayerProjection:ViewModifier {
    @ObservedObject var motion:NotebookPagerMotion
    let index:Int
    let layer:PersonalLayer
    let order:Int
    let reduced:Bool
    func body(content:Content)->some View {
        let distance=abs(CGFloat(index)-motion.sample.position)
        let spring=NotebookStickerMotion(displacement:reduced ? 0:motion.sample.displacement*max(0.18,1-distance*0.23))
        content.rotationEffect(.degrees(spring.rotation(layer,order:order)))
            .offset(spring.offset(layer,order:order))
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
    private weak var scroll: UIScrollView?
    var isScrolling:Bool {
        guard let scroll else{return false}
        return scroll.isTracking || scroll.isDragging || scroll.isDecelerating || sample.moving
    }
    private var lastScrollActivity=ProcessInfo.processInfo.systemUptime
    private var preparationPaused=false
    func pausePreparation(_ paused:Bool) {
        guard paused != preparationPaused else{return}
        preparationPaused=paused;lastScrollActivity=ProcessInfo.processInfo.systemUptime
    }
    func canPrepare(index:Int)->Bool {
        guard !preparationPaused,scroll?.window != nil,!isScrolling,sample.displacement==0,
              ProcessInfo.processInfo.systemUptime-lastScrollActivity>=0.35 else{return false}
        return abs(CGFloat(index)-sample.position)<1.5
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
    private var plans:[String:NotebookPagerPagePlan]=[:]
    private var planOrder:[String]=[]
    func preparedPage(_ key:String,revision:UInt64,viewport:CGSize,build:()->NotebookPagerPagePlan)->NotebookPagerPagePlan {
        if planRevision != revision || planViewport != viewport {
            plans.removeAll();planOrder.removeAll();planRevision=revision;planViewport=viewport
        }
        if let cached=plans[key] {return cached}
        let value=build()
        if planOrder.count>=24 {plans.removeValue(forKey:planOrder.removeFirst())}
        plans[key]=value;planOrder.append(key)
        return value
    }
    func connect(_ view: UIScrollView, stride: CGFloat, reduced: Bool) {
        self.stride = max(1, stride); self.reduced = reduced
        guard scroll !== view || link == nil else { return }
        stop()
        scroll = view
        lastScrollActivity=ProcessInfo.processInfo.systemUptime
        previousOffset = view.contentOffset.x + view.adjustedContentInset.left
        sample = Sample(position: previousOffset / self.stride)
        window.update(sample.position)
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
        offsetObservation?.invalidate(); offsetObservation = nil
        link?.invalidate(); link = nil; scroll = nil
        previousTime = 0; spring = NotebookStickerSpring()
    }
    @objc private func tick(_ display: CADisplayLink) {
        guard let scroll, scroll.window != nil else { stop(); return }
        let offset = scroll.contentOffset.x + scroll.adjustedContentInset.left
        let dt = previousTime == 0 ? 1.0 / 60.0 : min(0.05, max(0.001, display.timestamp - previousTime))
        let moving = scroll.isDragging || scroll.isDecelerating || abs(offset - previousOffset) > 0.05
        let speed = (offset - previousOffset) / CGFloat(dt)
        previousTime = display.timestamp; previousOffset = offset
        if reduced { spring = NotebookStickerSpring() }
        else { spring.step(scrollVelocity: speed, dt: CGFloat(dt)) }
        let next = Sample(position: offset / stride, displacement: spring.displacement, moving: moving)
        if moving || spring.displacement != 0 || spring.velocity != 0 {
            lastScrollActivity=ProcessInfo.processInfo.systemUptime
        }
        if next != sample { sample = next }
        window.update(next.position)
        if !moving && spring.displacement == 0 && spring.velocity == 0 { display.isPaused = true }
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
    var playbackEnabled:Bool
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
    init(motion:NotebookPagerMotion,keys:[String],viewport:CGSize,reduced:Bool,playbackEnabled:Bool=true,openingProgress:CGFloat=1,
         revision:UInt64,shelfMotion:NotebookReaderMotion,shelfFlightActive:Bool,prepare:@escaping(String)->NotebookPagerPagePlan,@ViewBuilder content:@escaping(String,Int,NotebookPagerPagePlan)->Content) {
        self.motion=motion;self._window=ObservedObject(wrappedValue:motion.window);self.keys=keys;self.viewport=viewport;self.reduced=reduced;self.playbackEnabled=playbackEnabled;self.openingProgress=openingProgress
        self.revision=revision;self.shelfMotion=shelfMotion;self.shelfFlightActive=shelfFlightActive;self.prepare=prepare;self.content=content
    }
    private func plan(_ key:String)->NotebookPagerPagePlan {
        motion.preparedPage(key,revision:revision,viewport:viewport){prepare(key)}
    }
    var body:some View {
        let stride=NotebookBrowseGeometry.stride(viewport.width)
        let indices=NotebookBrowseGeometry.visibleIndices(position:window.position,count:keys.count).filter {
            abs(CGFloat($0)-window.position)<3.4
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
                        .environment(\.notebookDefaultArrivalEnabled,!reduced)
                        .environment(\.journalMotionLoad,max(1,load))
                        .environment(\.notebookPagerLayerContext,NotebookPagerLayerContext(motion:motion,index:item.index,reduced:reduced))
                        .modifier(NotebookProjectedCard(motion:motion,index:item.index,count:keys.count,viewport:viewport,
                            pageWidth:page.size.width,widths:widths,reduced:reduced,opening:openingProgress,shelfMotion:shelfMotion,shelfFlightActive:shelfFlightActive))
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
struct NotebookProjectedCard:ViewModifier {
    @ObservedObject var motion:NotebookPagerMotion
    let index:Int
    let count:Int
    let viewport:CGSize
    let pageWidth:CGFloat
    let widths:[Int:CGFloat]
    let reduced:Bool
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
        let p=NotebookBrowseGeometry.projection(distance:distance,width:viewport.width,reduced:reduced,
            focusWidth:focus,pageWidth:pageWidth,reveal:HomeVisualGeometry.readerChrome(shelfFlightActive ? shelfMotion.sample.offset:opening))
        content.modifier(NotebookPageLighting(projection:p))
            .opacity(p.opacity)
            .position(x:(CGFloat(index)+0.5)*NotebookBrowseGeometry.stride(viewport.width),y:viewport.height/2)
            .offset(x:p.offset)
            .zIndex(p.depth)
            .allowsHitTesting(p.opacity>0.03)
            .accessibilityHidden(p.opacity<=0.03)
    }
}

/// A thin paper edge, not a white picture frame. The shadow belongs to
/// the physical sheet and disappears as the reader becomes immersive.
struct NotebookPaperEdge:ViewModifier {
    let radius:CGFloat
    var depth:CGFloat=1
    func body(content:Content)->some View {
        let d=Double(min(1,max(0,depth)))
        content.clipShape(RoundedRectangle(cornerRadius:radius))
            .overlay {
                RoundedRectangle(cornerRadius:radius).strokeBorder(
                    LinearGradient(colors:[.white.opacity(0.20*d),.black.opacity(0.07*d)],startPoint:.topLeading,endPoint:.bottomTrailing),
                    lineWidth:0.5).allowsHitTesting(false)
            }
            // Compute contact/depth shadows from a known rounded paper
            // silhouette, not the entire media hierarchy's alpha texture.
            .background {
                RoundedRectangle(cornerRadius:radius).fill(.white)
                    .shadow(color:.black.opacity(0.075*d),radius:2,y:1)
                    .shadow(color:.black.opacity(0.12*d),radius:10,y:5)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
    }
}

/// Identical light treatment in the live pager and the shared-element
/// zoom; no gradient or perspective discontinuity on route handoff.
struct NotebookPageLighting:ViewModifier {
    let projection:NotebookBrowseGeometry.Projection
    func body(content:Content)->some View {
        content
            .overlay {
                LinearGradient(colors:[.black.opacity(0.13),.clear,.black.opacity(0.07)],startPoint:.leading,endPoint:.trailing)
                    .opacity(Double(projection.light)*0.79)
                    .clipShape(RoundedRectangle(cornerRadius:8))
                    .allowsHitTesting(false)
            }
            .scaleEffect(projection.scale*projection.perspectiveScale)
            .rotation3DEffect(.degrees(projection.degrees),axis:(x:0,y:1,z:0),perspective:0.55)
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
        content.frame(width:finalWidth,height:finalWidth/ratio)
            .modifier(NotebookPaperEdge(radius:8/max(0.01,width/finalWidth),depth:1-q))
            .scaleEffect(width/max(1,finalWidth))
            .modifier(NotebookPageLighting(projection:p))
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
        let pose = HomeVisualGeometry.coverFlight(progress, referenceWidth: max(inner.width / 0.76, source.width))
        let rect = JournalMotion.coverFrame(source: source, destination: target, progress: pose.travel)
            .offsetBy(dx: 0, dy: pose.lift)
        let innerScale=min(1,min(source.width/max(1,inner.width),source.height/max(1,inner.height)))
        let startInner=CGRect(x:source.midX-inner.width*innerScale/2,y:source.midY-inner.height*innerScale/2,
                              width:inner.width*innerScale,height:inner.height*innerScale)
        let paperRect = JournalMotion.coverFrame(source: startInner, destination: inner, progress: pose.travel)
            .offsetBy(dx: 0, dy: pose.lift)
        ZStack {
            paper.environment(\.notebookPagePlayback,NotebookPagePlayback(media:pose.paperOpacity>0.02,effects:pose.paperOpacity>0.02))
                // A fixed layout and decode size throughout the flight.
                // The compositor scales the existing surface instead of
                // relaying out every sticker and image every frame.
                .frame(width:max(1,inner.width),height:max(1,inner.height))
                .scaleEffect(x:paperRect.width/max(1,inner.width),y:paperRect.height/max(1,inner.height))
                .position(x:inner.midX,y:inner.midY)
                .offset(x:paperRect.midX-inner.midX,y:paperRect.midY-inner.midY)
                .opacity(pose.paperOpacity)
            cover.frame(width:max(1,source.width),height:max(1,source.height))
                .rotation3DEffect(.degrees(pose.angle),axis:(x:0,y:1,z:0),anchor:.leading,perspective:0.5)
                .scaleEffect(x:rect.width/max(1,source.width),y:rect.height/max(1,source.height))
                .rotationEffect(.degrees(pose.tilt))
                .colorMultiply(Color(white:1-0.35*abs(pose.angle)/148))
                .opacity(pose.coverOpacity)
                .position(x:source.midX,y:source.midY)
                .offset(x:rect.midX-source.midX,y:rect.midY-source.midY)
        }
    }
}


/// Playback continuity belongs to a browsing session, not a particular SwiftUI
/// renderer. Browse, flight and reader share an epoch and a bounded last-frame
/// cache. Offscreen surfaces still cancel decoding; no background player pool.
@MainActor
final class NotebookPlaybackContinuity {
    private var epochs:[String:TimeInterval]=[:]
    // Unlike a decoder cache, an authored arrival must not replay just
    // because many images were decoded. One timestamp per page/session.
    private var arrivalEpochs:[String:TimeInterval]=[:]
    private var recent:[String]=[]
    private var frameKeys:[String:String]=[:]
    private var sampledTimes:[String:Double]=[:]
    private let images=NSCache<NSString,UIImage>()

    init() {
        images.countLimit=64
        images.totalCostLimit=32*1024*1024
    }
    func elapsed(_ key:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval {
        touch(key)
        if let start=epochs[key] {return max(0,now-start)}
        epochs[key]=now
        return 0
    }
    func beginArrival(_ page:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval {
        if let start=arrivalEpochs[page] {return start}
        arrivalEpochs[page]=now
        return now
    }
    func arrivalElapsed(_ page:String,now:TimeInterval=ProcessInfo.processInfo.systemUptime)->TimeInterval? {
        arrivalEpochs[page].map {max(0,now-$0)}
    }
    func lastSample(_ key:String)->Double? {sampledTimes[key]}
    func rememberSample(_ value:Double,for key:String) {
        guard value.isFinite else{return}
        if sampledTimes[key]==nil {touch(key)}
        sampledTimes[key]=value
    }
    func lastFrame(_ key:String)->(image:UIImage,key:String)? {
        guard let image=images.object(forKey:key as NSString),let frame=frameKeys[key] else{return nil}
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
            epochs.removeValue(forKey:old);frameKeys.removeValue(forKey:old);sampledTimes.removeValue(forKey:old)
            images.removeObject(forKey:old as NSString)
        }
    }
    func releaseFrames() {
        // Memory pressure must not replay authored entrance or reset clocks.
        frameKeys.removeAll();images.removeAllObjects()
    }
    func reset() {
        epochs.removeAll();arrivalEpochs.removeAll();recent.removeAll();frameKeys.removeAll();sampledTimes.removeAll();images.removeAllObjects()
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
