import SwiftUI
import UIKit

/// Native scroll samples are presentation-only. The rail's layout, gesture
/// state and media tasks do not subscribe to this clock.
@MainActor
private final class DailyRibbonOffsetPresentation: ObservableObject {
    struct Sample: Equatable { var leading: CGFloat = 0; var bounce: CGFloat = 0 }
    @Published private(set) var sample = Sample()
    func update(leading: CGFloat, bounce: CGFloat) {
        var next = sample
        if leading.isFinite, abs(sample.leading-leading)>0.25 { next.leading=leading }
        if bounce.isFinite, abs(sample.bounce-bounce)>0.25 { next.bounce=bounce }
        if next != sample { sample=next }
    }
    func reset(leading: CGFloat) {
        let next=Sample(leading:leading,bounce:0)
        if next != sample { sample=next }
    }
}

@MainActor
private struct DailyRibbonNeighborPresentation<Content: View>: View {
    @ObservedObject var offset: DailyRibbonOffsetPresentation
    let content: (CGFloat) -> Content
    var body: some View { content(offset.sample.leading) }
}

@MainActor
private struct DailyRibbonBouncePresentation: ViewModifier {
    @ObservedObject var offset: DailyRibbonOffsetPresentation
    let enabled: Bool
    let shift: CGFloat
    func body(content: Content) -> some View {
        content.offset(x:enabled ? shift-offset.sample.bounce:0)
    }
}

struct DailyRibbonHostViewport:PreferenceKey {
    static let defaultValue=CGRect.zero
    static func reduce(value:inout CGRect,nextValue:()->CGRect) {value=nextValue()}
}

struct DailyRibbonMotionFrames: PreferenceKey {
    static let defaultValue:[UUID:CGRect]=[:]
    static func reduce(value:inout [UUID:CGRect],nextValue:()->[UUID:CGRect]) {value.merge(nextValue(),uniquingKeysWith:{_,new in new})}
}

/// Keep the content coordinate underneath the two fingers as density changes.
/// The native scroll view remains responsible for ordinary single-finger scrolling.
@MainActor
private final class DailyRibbonPinchAnchor {
    private weak var scroll: UIScrollView?
    private var fraction: CGFloat?
    private(set) var touchStartEdge:DailyHomeRibbonSwipe.Edge?
    func recordTouchStart() {
        initialIndex=nil;mountGeometry=nil
        guard let scroll else {touchStartEdge=nil;return}
        let low = -scroll.adjustedContentInset.left
        let high=max(low,scroll.contentSize.width-scroll.bounds.width+scroll.adjustedContentInset.right)
        touchStartEdge=DailyHomeRibbonSwipe.Edge(offset:scroll.contentOffset.x,minimum:low,maximum:high)
    }
    private var focal: CGFloat = 0
    private var requested: (stride: CGFloat, expected: CGFloat, inset: CGFloat)?
    private var initialIndex:Int?
    private var mountedDay:String?
    private var mountGeometry:(viewport:CGFloat,stride:CGFloat,extent:CGFloat)?
    private var mountCorrections=0
    func connect(_ view: UIScrollView,day:String,index:Int?,viewport:CGFloat,stride:CGFloat,extent:CGFloat) {
        if scroll !== view || mountedDay != day {
            touchStartEdge=nil
            mountedDay=day
            initialIndex=index;mountCorrections=0
        }
        scroll=view
        if initialIndex != nil && initialIndex != index {initialIndex=index;mountCorrections=0}
        mountGeometry=(viewport,stride,extent)
        _=reconcileMount()
        alignIfReady()
    }

    // The SwiftUI scroll-position binding can issue a late target after the
    // first UIKit layout, particularly when restoring the enclosing vertical
    // browse position. Reconcile native offsets while the mount belongs to
    // the programmatic anchor; immediately yield ownership to physical input.
    @discardableResult
    func reconcileMount()->Bool {
        guard let view=scroll,let target=initialIndex,let geometry=mountGeometry else{return false}
        if view.isTracking || view.isDragging || view.isDecelerating || fraction != nil {
            initialIndex=nil;mountGeometry=nil;return false
        }
        guard geometry.viewport>1,abs(view.bounds.width-geometry.viewport)<1,
              view.contentSize.width>0 else{return false}
        let insets=view.adjustedContentInset
        let low = -insets.left
        let high=max(low,view.contentSize.width-view.bounds.width+insets.right)
        // A non-leading target needs the complete content extent, but the
        // first record can be centered even before all lazy cells settle.
        guard target==0 || high-low>=min(geometry.extent,CGFloat(target)*geometry.stride)-2 else{return false}
        let x=DailyRibbonGeometry.mountOffset(index:target,stride:geometry.stride,extent:geometry.extent,minimum:low,maximum:high)
        if UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning {
            initialIndex=nil;mountGeometry=nil
        }
        guard abs(view.contentOffset.x-x)>0.5 else{return false}
        // Never create an unbounded correction loop if layout keeps fighting.
        guard mountCorrections<8 else{initialIndex=nil;mountGeometry=nil;return false}
        mountCorrections+=1
        #if DEBUG
        if ProcessInfo.processInfo.environment["MOMENTS_UI_RUN"] != nil {
            print("DailyRibbonMount: index=\(target) from=\(view.contentOffset.x) to=\(x)")
        }
        #endif
        view.setContentOffset(CGPoint(x:x,y:view.contentOffset.y),animated:false)
        return true
    }

    func invalidateMount() {mountedDay=nil;initialIndex=nil;mountGeometry=nil}
    func begin(at point: CGFloat, stride: CGFloat, inset: CGFloat) {
        guard let scroll, stride>0 else { return }
        fraction=(scroll.contentOffset.x + scroll.adjustedContentInset.left + point - inset)/stride
        focal=point
    }
    func update(stride: CGFloat, expected: CGFloat, inset: CGFloat, translation: CGFloat) {
        guard fraction != nil else { return }
        requested=(stride,expected,inset)
        alignIfReady(translation:translation)
    }
    private var lastTranslation: CGFloat = 0
    func alignIfReady(translation: CGFloat? = nil) {
        if let translation { lastTranslation=translation }
        guard let scroll,let fraction,let request=requested,
              abs(scroll.contentSize.width-request.expected)<3 else { return }
        let insets=scroll.adjustedContentInset
        let low = -insets.left
        let high=max(low,scroll.contentSize.width-scroll.bounds.width+insets.right)
        let offset=fraction*request.stride+request.inset-focal-lastTranslation+low
        let target=min(high,max(low,offset))
        requested=nil
        if abs(target-scroll.contentOffset.x)>0.5 {
            scroll.setContentOffset(CGPoint(x:target,y:scroll.contentOffset.y),animated:false)
        }
    }
    func clear() {fraction=nil;requested=nil;lastTranslation=0;touchStartEdge=nil}
}

private struct DailyRibbonSnap: ScrollTargetBehavior {
    let cellWidth: CGFloat
    let spacing: CGFloat
    let inset: CGFloat
    let enabled: Bool
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        // An anchored scrollPosition target is a cell, not a viewport.
        // Snapping its leading edge a second time displaces the first item.
        guard enabled,context.axes.contains(.horizontal),
              DailyRibbonGeometry.shouldSnap(targetWidth:target.rect.width,viewport:context.containerSize.width) else{return}
        target.rect.origin.x = DailyRibbonGeometry.snap(
            proposed: target.rect.minX, viewport: context.containerSize.width,
            content: context.contentSize.width, cellWidth: cellWidth, spacing: spacing, inset: inset)
    }
}

@MainActor
private final class DailyRibbonEdgeClock:NSObject {
    private var display:CADisplayLink?
    private var started:CFTimeInterval=0
    private var duration:Double=0.24
    private var sample:((CGFloat)->Void)?
    private var completion:(()->Void)?
    func run(duration:Double,sample:@escaping (CGFloat)->Void,completion:@escaping ()->Void) {
        cancel();self.duration=max(0.001,duration);self.sample=sample;self.completion=completion
        started=CACurrentMediaTime()
        let link=CADisplayLink(target:self,selector:#selector(tick(_:)))
        display=link;link.add(to:.main,forMode:.common)
    }
    @objc private func tick(_ link:CADisplayLink) {
        let raw=min(1,max(0,(link.timestamp-started)/duration))
        sample?(DailyRibbonGeometry.settleProgress(CGFloat(raw)))
        guard raw>=1 else{return}
        let done=completion;cancel();done?()
    }
    func cancel(){display?.invalidate();display=nil;sample=nil;completion=nil}
}

@MainActor
struct DailyHomeRibbon: View {
    let day: String
    let store: PersonalStore
    let records: [DailyStickerRecord]
    let enterAtEnd: Bool
    let showTime: Bool
    let showPlace: Bool
    let ink: Color
    let openCollection: () -> Void
    let add: () -> Void
    let stepDay: (Int) -> Void
    var focusRecord: ((UUID) -> Void)? = nil
    var rememberedPosition: Binding<UUID?>? = nil
    var openJournal: (() -> Void)? = nil
    var touchGate: InteractionTouchGate? = nil
    var playbackAllowed=true
    var hostViewport:CGRect = .zero
    var environmentMotionEnabled = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: UUID?
    @State private var viewportWidth: CGFloat = 350
    @State private var scrollPresentation = DailyRibbonOffsetPresentation()
    private var scrollAnchor: Binding<UUID?> {rememberedPosition ?? $position}
    private var mountedAnchor:Binding<UUID?> {
        let retained=scrollAnchor
        // Give the native scroll view its target before the first layout.
        // A stale ID from another date must not turn the new day's second
        // visible cell into an implicit selection on return from the browser.
        return Binding(get:{
            if let id=retained.wrappedValue,records.contains(where:{$0.id==id}) {return id}
            return records.first?.id
        },set:{id in
            // Initial layout and a restored vertical scroll can report the
            // adjacent visible cell before the horizontal rail is positioned.
            // Only user-driven scrolling may replace the requested anchor.
            guard dragging || pinching || UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning,
                  let id,records.contains(where:{$0.id==id}) else{return}
            retained.wrappedValue=id
        })
    }
    private var rowHeight: CGFloat {
        DailyRibbonGeometry.rowHeight(viewport:viewportWidth,density:pinchDensity ?? density,spacing:gap,inset:inset)
    }
    @State private var localTouches = InteractionTouchGate()
    private var touches: InteractionTouchGate { touchGate ?? localTouches }
    @State private var pinching = false
    @State private var pinchStart: Double = 4.5
    @State private var pinchDensity: Double?
    @State private var pinchAnchor=DailyRibbonPinchAnchor()
    @State private var pinchEpoch=UUID()
    @State private var edgeDirection:Int? = nil
    @State private var edgeShift:CGFloat = 0
    @State private var edgeSettling=false
    @State private var edgeEpoch=UUID()
    @State private var edgeClock=DailyRibbonEdgeClock()
    @State private var interruptedShift:CGFloat?
    private struct Handoff {
        let day:String
        let direction:Int
        let records:[DailyStickerRecord]
        let target:UUID
    }
    @State private var handoff:Handoff?
    @State private var dragging=false
    @State private var motionCandidates:[UUID]=[]
    @State private var activeMotion:Set<UUID>=[]
    @State private var motionGeometry=DailyRibbonMotionGeometry()
    @State private var lastEdgeOffset:CGFloat=0
    @State private var edgePreviewRecords:[DailyStickerRecord]=[]
    @State private var memorySuspended=false
    private final class DailyRibbonMotionGeometry {
        var frames:[UUID:CGRect]=[:]
        var viewport:CGRect = .zero
        var eligibilityRevision:UInt64?
        var eligibilityDay:String?
        var eligible:Set<UUID>=[]
    }
    private var prewarmAllowed:Bool { playbackAllowed && scenePhase == .active && !memorySuspended && !pinching && !dragging && !edgeSettling }
    private var canPlay:Bool { playbackAllowed && scenePhase == .active && !reduceMotion && !pinching && !dragging && !edgeSettling && edgeDirection==nil && handoff==nil && !memorySuspended }
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("moments.sticker.ribbon.density") private var density = StickerDisplayStyle.defaults.density
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing = StickerDisplayStyle.defaults.spacing
    private let inset: CGFloat = DailyRibbonGeometry.edgeInset
    private var gap: CGFloat { CGFloat(min(20, max(4, spacing))) }

    private func neighbor(_ direction:Int)->String? {
        store.nearestDailyDate(day, direction: direction)
    }
    private func clearEdge() {
        edgeClock.cancel();edgeEpoch=UUID();edgeDirection=nil;edgeShift=0;lastEdgeOffset=0
        edgeSettling=false;interruptedShift=nil;edgePreviewRecords=[]
    }
    private func trackingChanged(_ active:Bool) {
        dragging=active
        guard active else{return}
        activeMotion=[];memorySuspended=false
        // The incoming native scroll view owns the next pan immediately.
        // Its preview bridge must never make the scroll viewport inert.
        if handoff?.day==day {handoff=nil}
        if edgeSettling {
            // State is the presentation coordinate, not an animated target.
            // A new pan continues from the exact currently displayed offset.
            edgeClock.cancel();edgeEpoch=UUID();edgeSettling=false
            interruptedShift=edgeShift
        }
    }
    private func previewEdge(_ direction:Int?,_ translation:CGFloat,_ nativeOffset:CGFloat,width:CGFloat) {
        guard !edgeSettling,!touches.blocked,!pinching else{return}
        if let start=interruptedShift,let old=edgeDirection {
            edgeShift=DailyRibbonGeometry.interruptedShift(start:start,translation:translation,direction:old,viewport:width)
            lastEdgeOffset=reduceMotion ? 0:nativeOffset
            return
        }
        guard let direction,let key=neighbor(direction) else {
            // At the true beginning/end the native bounce owns the gesture.
            // Never leave a stale transition or a blocked presentation behind.
            edgeDirection=nil;edgeShift=0;lastEdgeOffset=0;edgePreviewRecords=[]
            return
        }
        if edgeDirection != direction {edgePreviewRecords=store.dailyRibbonRecords(key)}
        edgeDirection=direction
        edgeShift=reduceMotion ? 0 : -CGFloat(direction)*max(abs(nativeOffset),DailyHomeRibbonSwipe.previewOffset(distance:abs(translation),viewport:width))
        lastEdgeOffset=reduceMotion ? 0:nativeOffset
    }
    private func finishEdge(_ direction:Int?,width:CGFloat) {
        guard !edgeSettling else{return}
        let resolved=interruptedShift != nil ? (abs(edgeShift)>=width/2 ? edgeDirection:nil):direction
        interruptedShift=nil
        let next=resolved.flatMap{neighbor($0)}
        let commit=next != nil && !touches.blocked && !pinching ? resolved:nil
        guard edgeDirection != nil || commit != nil else{clearEdge();return}
        if reduceMotion || !environmentMotionEnabled {clearEdge();if let commit {stepDay(commit)};return}
        if let commit,edgeDirection != commit,let next {edgePreviewRecords=store.dailyRibbonRecords(next);edgeDirection=commit}
        edgeSettling=true
        let epoch=UUID();edgeEpoch=epoch
        let from=edgeShift,native=lastEdgeOffset
        let target=commit.map{-CGFloat($0)*width} ?? 0
        edgeClock.run(duration:0.35,sample:{progress in
            guard edgeEpoch==epoch else{return}
            var tx=Transaction(animation:nil);tx.disablesAnimations=true
            withTransaction(tx) {
                edgeShift=from+(target-from)*progress
                lastEdgeOffset=native*(1-progress)
            }
        },completion:{
            guard edgeEpoch==epoch,edgeSettling else{return}
            var tx=Transaction(animation:nil);tx.disablesAnimations=true
            withTransaction(tx) {
                if let commit,let next {
                    let id=edgePreviewRecords.first?.id
                    if let id {handoff=Handoff(day:next,direction:commit,records:edgePreviewRecords,target:id)}
                    stepDay(commit)
                }
                clearEdge()
            }
        })
    }
    private func updateMotion(_ frames:[UUID:CGRect], viewport:CGRect) {
        motionGeometry.frames=frames
        if let pending=handoff,pending.day==day,let frame=frames[pending.target],!viewport.isEmpty {
            let overlap=frame.intersection(viewport)
            if frame.width>0,!overlap.isNull,overlap.width>=frame.width*0.8,
               abs(frame.midX-viewport.midX)<=2 {
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                withTransaction(tx) {handoff=nil}
            }
        }
        if motionGeometry.eligibilityRevision != store.contentRevision || motionGeometry.eligibilityDay != day {
            motionGeometry.eligible=Set(records.compactMap { record -> UUID? in
                guard let sticker=store.dailySticker(record.asset),sticker.displayAsset==sticker.id,sticker.dynamicSticker?.valid==true else{return nil}
                return record.id
            })
            motionGeometry.eligibilityRevision=store.contentRevision
            motionGeometry.eligibilityDay=day
        }
        let visible=viewport.intersection(hostViewport)
        let next=DailyRibbonPlayback.candidates(frames:frames,viewport:visible,eligible:motionGeometry.eligible)
        if next != motionCandidates {activeMotion.formIntersection(next);motionCandidates=next}
    }
    private func previewRow(_ direction:Int,values:[DailyStickerRecord],translation:CGFloat,width:CGFloat,cellWidth:CGFloat)->some View {
        let count=DailyRibbonGeometry.windowCount(viewport:width,cellWidth:cellWidth,spacing:gap,inset:inset)
        let visible=Array(values.prefix(count))
        let leading=DailyRibbonGeometry.centeredInset(count:visible.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset)
        return ZStack {
            ForEach(Array(visible.enumerated()),id:\.element.id) {index,record in
                let center=leading+CGFloat(index)*(cellWidth+gap)+cellWidth/2+translation
                let pose=environmentMotionEnabled && !reduceMotion ? DailyRibbonGeometry.focusedPose(center:center,viewport:width,cell:cellWidth,gap:gap,height:rowHeight):DailyRibbonGeometry.Depth(scale:1,opacity:1,y:0)
                StickerGridArtwork(store:store,asset:record.asset,tier:cellWidth>=115 ? .medium:.small,surfaceBackdrop:false)
                    .frame(width:cellWidth,height:rowHeight-8)
                    .scaleEffect(pose.scale).opacity(pose.opacity)
                    .position(x:center,y:rowHeight/2+pose.y)
            }
        }.frame(width:width,height:rowHeight).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func neighborRow(_ direction:Int,width:CGFloat,cellWidth:CGFloat)->some View {
        let values=neighbor(direction).map{store.dailyRibbonRecords($0)} ?? []
        let count=min(values.count,DailyRibbonGeometry.windowCount(viewport:width,cellWidth:cellWidth,spacing:gap,inset:inset))
        let pad=DailyRibbonGeometry.centeredInset(count:count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset)
        let first=pad+cellWidth/2
        let last=first+CGFloat(max(0,count-1))*(cellWidth+gap)
        let rest=DailyRibbonGeometry.neighborTranslation(direction:direction,first:first,last:last,viewport:width,cellWidth:cellWidth)
        let currentPad=DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset)
        let extent=max(0,DailyRibbonGeometry.contentWidth(count:records.count,cellWidth:cellWidth,spacing:gap)+2*currentPad-width)
        let progress=edgeDirection==direction ? min(1,abs(edgeShift)/max(1,width)):0
        return DailyRibbonNeighborPresentation(offset:scrollPresentation) { leading in
            let approach=direction<0 ? leading:leading+extent
            let translation=edgeDirection==direction ? rest*(1-progress) : rest+approach+edgeShift
            return previewRow(direction,values:values,translation:translation,width:width,cellWidth:cellWidth)
                .opacity(handoff?.day==day ? 0:1)
        }
    }
    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let cellWidth = DailyRibbonGeometry.cellWidth(viewport: max(1, width - 2 * inset),
                density: pinchDensity ?? density, spacing: gap)
            let scrollable = records.count > 1
            let rail = ribbonRail(width: width, cellWidth: cellWidth, scrollable: scrollable, geometry: geometry)
            let interactive = ribbonGestureSurface(rail, width: width, cellWidth: cellWidth)
            return ribbonLifecycle(interactive, width: width, cellWidth: cellWidth, geometry: geometry)
        }
        .frame(height: rowHeight)
    }

    // Separate the rail, gesture and lifecycle generic expressions for Swift's type checker.
    private func ribbonRail(width: CGFloat, cellWidth: CGFloat, scrollable: Bool, geometry: GeometryProxy) -> some View {
        ZStack {
            // A small contact shadow supplies the reference platform without
            // adding an opaque background card or duplicating real stickers.
            Color.clear
            if !records.isEmpty {
                let footprint=min(width*0.30,cellWidth*1.05)
                Ellipse().fill(EllipticalGradient(colors:[.black.opacity(0.135),.clear],center:.center,endRadiusFraction:0.5))
                    .frame(width:footprint,height:max(8,footprint*0.135))
                    .position(x:width/2,y:rowHeight/2+min(rowHeight*0.42,cellWidth*0.56))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            neighborRow(-1,width:width,cellWidth:cellWidth)
            neighborRow(1,width:width,cellWidth:cellWidth)
            nativeRail(width:width,cellWidth:cellWidth,scrollable:scrollable,geometry:geometry)
            if let pending=handoff,pending.day==day {
                previewRow(pending.direction,values:pending.records,translation:0,width:width,cellWidth:cellWidth)
            }
        }
    }

    private func nativeRail(width:CGFloat,cellWidth:CGFloat,scrollable:Bool,geometry:GeometryProxy)->some View {
        let pad=DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset)
        let extent=max(0,DailyRibbonGeometry.contentWidth(count:records.count,cellWidth:cellWidth,spacing:gap)+2*pad-width)
        return ScrollView(.horizontal) {
            Group {
                if records.isEmpty {
                    Button {guard !touches.blocked,!pinching,!edgeSettling else{return};add()} label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(ink.opacity(0.54))
                            .frame(width: width, height: 86)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(MomentL10n.text("Add a photo"))
                    .accessibilityIdentifier("daily-add-empty")
                } else {
                    LazyHStack(spacing: gap) {
                        ForEach(records) { record in
                            tile(record, width: cellWidth, viewport: width, focused: true)
                            .id(record.id)
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset))
                }
            }
            .opacity(handoff?.day==day ? 0:1)
            .background {
                DailyHomePanObserver(preview:{ direction,distance,nativeOffset in previewEdge(direction,distance,nativeOffset,width:width) },
                    tracking:trackingChanged,
                    offsetChanged:{leading,bounce in
                        if pinchAnchor.reconcileMount(){return}
                        scrollPresentation.update(leading:DailyRibbonGeometry.visibleLeading(leading,extent:extent,cell:cellWidth),bounce:bounce)
                    },
                    initialEdge:{pinchAnchor.touchStartEdge},
                    finish:{ direction in finishEdge(direction,width:width) }).frame(width: 0, height: 0)
                    .allowsHitTesting(false).accessibilityHidden(true)
                CaptureScrollProbe(tracksLayout:true) { view in
                    let target=mountedAnchor.wrappedValue
                    let index=records.firstIndex(where:{$0.id==target})
                    pinchAnchor.connect(view,day:day,index:index,viewport:width,stride:cellWidth+gap,extent:extent)
                }
                    .frame(width:0,height:0).allowsHitTesting(false)
            }
            // Move content, not the viewport. The native pan remains reachable
            // even when the outgoing day has almost left the screen.
            .modifier(DailyRibbonBouncePresentation(offset:scrollPresentation,enabled:edgeDirection != nil && !reduceMotion && environmentMotionEnabled,shift:edgeShift))
        }
        .accessibilityIdentifier("daily-ribbon-" + day)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.always, axes: .horizontal)
        .coordinateSpace(name: "dailyRibbonViewport")
        .scrollPosition(id: mountedAnchor, anchor: .center)
        .scrollTargetBehavior(DailyRibbonSnap(cellWidth: cellWidth, spacing: gap, inset: DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset),
            enabled: scrollable && !pinching))
        .scrollDisabled(pinching)
        .contentShape(Rectangle())
        .onPreferenceChange(DailyRibbonMotionFrames.self) {frames in
            updateMotion(frames,viewport:geometry.frame(in:.global))
        }
        .clipped()
        // Only the date's native scroll owner is replaced. The outer rail,
        // edge artwork, selection, density and pinch state keep identity.
        .id(day)
    }

    private func ribbonGestureSurface<Content: View>(_ content: Content, width: CGFloat, cellWidth: CGFloat) -> some View {
        content
            .background {
                InteractionTouchProbe(gate: touches, enabled:scenePhase == .active, first:{pinchAnchor.recordTouchStart()}, begin: { point in
                    clearEdge();handoff=nil;activeMotion=[]
                    pinchEpoch=UUID()
                    pinchStart = density
                    pinchAnchor.clear()
                    pinchAnchor.begin(at:point.x,stride:cellWidth+gap,inset:DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:cellWidth,spacing:gap,viewport:width,inset:inset))
                    pinching = true
                }, changed: { scale, translation in
                    guard pinching else{return}
                    let next=min(6,max(2,pinchStart / Double(max(0.1,scale))))
                    pinchDensity=next
                    let nextWidth=DailyRibbonGeometry.cellWidth(viewport:max(1,width-2*inset),density:next,spacing:gap)
                    let pad=DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:nextWidth,spacing:gap,viewport:width,inset:inset)
                    let expected=max(width,DailyRibbonGeometry.contentWidth(count:records.count,cellWidth:nextWidth,spacing:gap)+2*pad)
                    pinchAnchor.update(stride:nextWidth+gap,expected:expected,inset:DailyRibbonGeometry.centeredInset(count:records.count,cellWidth:nextWidth,spacing:gap,viewport:width,inset:inset),translation:translation.width)
                }, ended: { _, _, cancelled in
                    if !cancelled, let next = pinchDensity { density = next }
                    if cancelled {
                        pinchAnchor.clear()
                        pinchDensity=nil
                        pinching=false
                        return
                    }
                    let epoch=pinchEpoch
                    pinchDensity = nil
                    Task { @MainActor in
                        try? await Task.sleep(for:.milliseconds(60))
                        guard pinchEpoch==epoch else{return}
                        pinchAnchor.alignIfReady()
                        pinchAnchor.clear()
                        pinching=false
                    }
                })
            }
    }

    private func ribbonLifecycle<Content: View>(_ content: Content, width: CGFloat, cellWidth: CGFloat, geometry: GeometryProxy) -> some View {
        let prepared=content
            .clipped()
            .personalRegion(.dailyRibbonViewport)
            .onChange(of:geometry.frame(in:.global),initial:true) {_,frame in motionGeometry.viewport=frame;updateMotion(motionGeometry.frames,viewport:frame)}
            .onChange(of:hostViewport) {_,_ in updateMotion(motionGeometry.frames,viewport:motionGeometry.viewport)}
            .onChange(of:store.contentRevision) {_,_ in updateMotion(motionGeometry.frames,viewport:motionGeometry.viewport)}
            .environment(\.journalMotionLoad,max(1,activeMotion.count))
        let loaded=ribbonMediaTasks(prepared,width:width,cellWidth:cellWidth)
        return ribbonStateLifecycle(loaded,width:width,cellWidth:cellWidth)
    }
    private func ribbonMediaTasks<Content:View>(_ content:Content,width:CGFloat,cellWidth:CGFloat)->some View {
        content.task(id:day+":"+String(density)+":"+String(Int(gap.rounded()))+":"+String(prewarmAllowed)) {
                guard prewarmAllowed else{return}
                // Warm only the two adjacent edge windows; no animation frames
                // are decoded for a day that has not been selected.
                let count=DailyRibbonGeometry.windowCount(viewport:width,cellWidth:cellWidth,spacing:gap,inset:inset)
                let tier:JournalPreviewTier=cellWidth>=115 ? .medium:.small
                for direction in [-1,1] {
                    guard !Task.isCancelled,let key=neighbor(direction) else{continue}
                    let adjacent=store.dailyRibbonRecords(key)
                    let window=Array(adjacent.prefix(count))
                    for record in window {
                        guard !Task.isCancelled else{return}
                        _=await store.thumbnail(store.dailySticker(record.asset)?.displayAsset ?? record.asset,tier:tier,prefetch:true)
                    }
                }
            }
            .task(id:canPlay ? motionCandidates:[]) {
                activeMotion=[]
                guard canPlay,!motionCandidates.isEmpty else{return}
                let candidate=motionCandidates
                do {try await Task.sleep(for:.milliseconds(220))} catch {return}
                guard !Task.isCancelled,canPlay,candidate==motionCandidates else{return}
                activeMotion=Set(candidate)
            }
            .task(id:day+":"+(handoff?.day ?? "")) {
                // Keep the same rendered neighbor until the new native target
                // has actually laid out; avoid an uncovered scroll reset.
                guard let pending=handoff,pending.day==day else{return}
                await Task.yield()
                guard !Task.isCancelled,handoff?.day==pending.day else{return}
                scrollAnchor.wrappedValue=pending.target
                do {try await Task.sleep(for:.milliseconds(120))} catch{return}
                // Fail safe rather than leave an inert overlay indefinitely.
                if handoff?.day==pending.day {handoff=nil}
            }
    }
    private func ribbonStateLifecycle<Content:View>(_ content:Content,width:CGFloat,cellWidth:CGFloat)->some View {
        content
            .onChange(of:edgeDirection != nil || edgeSettling || handoff != nil,initial:true) {_,blocked in
                touches.presentationBlocked=blocked
            }
            .onChange(of:records.map(\.id)) {_,ids in
                if let pending=handoff,!ids.contains(pending.target),pending.day==day {handoff=nil}
                if let current=scrollAnchor.wrappedValue,!ids.contains(current) {scrollAnchor.wrappedValue=ids.first}
                motionGeometry.eligibilityRevision=nil
                updateMotion(motionGeometry.frames,viewport:motionGeometry.viewport)
            }
            .accessibilityAction(named: Text(MomentL10n.text("Previous day"))) { if !edgeSettling {stepDay(-1)} }
            .accessibilityAction(named: Text(MomentL10n.text("Next day"))) { if !edgeSettling {stepDay(1)} }
            .accessibilityActions {
                if day<=PersonalDay.today,let openJournal {
                    Button(MomentL10n.text("Open journal")) {if !edgeSettling {openJournal()}}
                }
            }
            .onChange(of: width, initial: true) { _, next in
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                withTransaction(tx) {viewportWidth=next}
            }
            .onChange(of: day) {_,_ in
                // Preserve the outer geometry and stop animations at the logical commit.
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                withTransaction(tx) {
                    clearEdge();if handoff?.day != day {handoff=nil}
                    activeMotion=[];motionCandidates=[];motionGeometry.frames=[:]
                    dragging=false;pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false
                    scrollPresentation.reset(leading:0)
                    if let current=scrollAnchor.wrappedValue, records.contains(where: {$0.id==current}) {
                        scrollAnchor.wrappedValue=current
                    } else {
                        scrollAnchor.wrappedValue=records.first?.id
                    }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) {_ in
                memorySuspended=true;activeMotion=[]
            }
            .onChange(of:scenePhase) {_,phase in
                if phase == .active {memorySuspended=false}
                if phase != .active {clearEdge();handoff=nil;dragging=false;activeMotion=[];pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false}
            }
            .onDisappear {clearEdge();handoff=nil;dragging=false;activeMotion=[];pinchEpoch=UUID();pinchAnchor.clear();pinchAnchor.invalidateMount();pinchDensity=nil;pinching=false;touches.presentationBlocked=false}
            .onAppear {
                // Every newly entered day begins at its newest record.
                // Do not jump when the existing ribbon merely reappears.
                if let current = scrollAnchor.wrappedValue, records.contains(where: { $0.id == current }) { return }
                scrollAnchor.wrappedValue = records.first?.id
            }
    }
    private func tile(_ record: DailyStickerRecord, width: CGFloat, viewport: CGFloat, focused: Bool) -> some View {
        let animateFocus = !reduceMotion && focused && environmentMotionEnabled
        let strideGap=gap,availableHeight=rowHeight
        return Button {
            guard !touches.blocked, !pinching, !edgeSettling, !dragging,handoff==nil else { return }
            if let focusRecord { focusRecord(record.id) } else { openCollection() }
        } label: {
            DailyStickerTile(store: store, record: record, showTime: showTime, showPlace: showPlace, height: width,playMotion:canPlay && activeMotion.contains(record.id),surfaceBackdrop:false)
                .frame(width: width, height: rowHeight - 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(MomentL10n.text("Daily stickers"))
        .accessibilityIdentifier("daily-ribbon-record-" + record.id.uuidString)
        .personalRegion(.dailyMaterial(record.id,record.asset,day))
        .background {
            GeometryReader {proxy in
                Color.clear.preference(key:DailyRibbonMotionFrames.self,value:[record.id:proxy.frame(in:.global)])
            }.allowsHitTesting(false)
        }
        .visualEffect { content, proxy in
            let center = proxy.frame(in: .named("dailyRibbonViewport")).midX
            let pose = animateFocus ? DailyRibbonGeometry.focusedPose(center:center,viewport:viewport,cell:width,gap:strideGap,height:availableHeight):DailyRibbonGeometry.Depth(scale:1,opacity:1,y:0)
            return content.scaleEffect(pose.scale).opacity(pose.opacity).offset(y:pose.y)
        }

    }
}

/// Observe the nearest scroll view's native pan without replacing its
/// delegate, intercepting taps, or competing with the outer vertical scroll.
private struct DailyHomePanObserver: UIViewRepresentable {
    let preview:(Int?,CGFloat,CGFloat)->Void
    let tracking:(Bool)->Void
    let offsetChanged:(CGFloat,CGFloat)->Void
    let initialEdge:()->DailyHomeRibbonSwipe.Edge?
    let finish:(Int?)->Void

    final class Probe: UIView {
        weak var coordinator: Coordinator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            coordinator?.connect(self)
        }
        override func layoutSubviews() {
            super.layoutSubviews()
            coordinator?.connect(self)
        }
    }

    @MainActor final class Coordinator: NSObject {
        var preview:(Int?,CGFloat,CGFloat)->Void={_,_,_ in}
        var tracking:(Bool)->Void={_ in}
        var offsetChanged:(CGFloat,CGFloat)->Void={_,_ in}
        private var offsetObservation:NSKeyValueObservation?
        var initialEdge:()->DailyHomeRibbonSwipe.Edge?={nil}
        var finish:(Int?)->Void={_ in}
        weak var scroll: UIScrollView?
        var start: DailyHomeRibbonSwipe.Edge?
        private var settleTask:Task<Void,Never>?

        private func settleAfterNativeScroll() {
            settleTask?.cancel()
            settleTask=Task { @MainActor [weak self] in
                // UIKit publishes deceleration immediately after pan-end.
                // Keep motion paused through the full native inertial scroll.
                while !Task.isCancelled {
                    do {try await Task.sleep(for:.milliseconds(50))} catch {return}
                    guard let self,let scroll=self.scroll else{return}
                    if !scroll.isTracking && !scroll.isDragging && !scroll.isDecelerating {
                        self.tracking(false);return
                    }
                }
            }
        }

        private func reportOffset() {
            guard let scroll else{return}
            let minimum = -scroll.adjustedContentInset.left
            let maximum = max(minimum,scroll.contentSize.width-scroll.bounds.width+scroll.adjustedContentInset.right)
            let clamped=min(maximum,max(minimum,scroll.contentOffset.x))
            let leading=minimum-clamped
            offsetChanged(leading,clamped-scroll.contentOffset.x)
        }

        func disconnect() {
            offsetObservation?.invalidate();offsetObservation=nil
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(observePan(_:)))
            scroll = nil
            start = nil
            settleTask?.cancel();settleTask=nil
        }

        func connect(_ view: UIView) {
            guard view.window != nil else { disconnect(); return }
            var ancestor = view.superview
            while let current = ancestor, !(current is UIScrollView) { ancestor = current.superview }
            let found = ancestor as? UIScrollView
            guard found !== scroll else { return }
            disconnect()
            scroll = found
            found?.alwaysBounceHorizontal=true
            found?.panGestureRecognizer.addTarget(self, action: #selector(observePan(_:)))
            // Real UIKit offset includes inertial motion and programmatic
            // resets, unlike a lazy stack's reported layout geometry.
            offsetObservation=found?.observe(\.contentOffset,options:[.initial,.new]) { [weak self] _,_ in
                Task { @MainActor [weak self] in self?.reportOffset() }
            }
        }

        @objc private func observePan(_ pan: UIPanGestureRecognizer) {
            guard let scroll else { return }
            switch pan.state {
            case .began:
                settleTask?.cancel();settleTask=nil
                let minimum = -scroll.adjustedContentInset.left
                let maximum = max(minimum, scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right)
                // The pinch anchor clears its recorded edge whenever the
                // native scroll owner changes; only a current touch survives.
                start = initialEdge()
                if start == nil {
                    // The first touch may land in the same run loop as the
                    // UIKit recognizer. Reconstruct the starting offset before
                    // its translation; never classify the already reached edge.
                    let original=scroll.contentOffset.x+pan.translation(in:scroll).x
                    start=DailyHomeRibbonSwipe.Edge(offset:original,minimum:minimum,maximum:maximum)
                }
                tracking(true)
            case .changed:
                let translation=pan.translation(in:scroll)
                let low = -scroll.adjustedContentInset.left
                let high=max(low,scroll.contentSize.width-scroll.bounds.width+scroll.adjustedContentInset.right)
                let native=scroll.contentOffset.x<low ? low-scroll.contentOffset.x : (scroll.contentOffset.x>high ? high-scroll.contentOffset.x:0)
                preview(start.flatMap{DailyHomeRibbonSwipe.direction(from:$0,translation:translation)},translation.x,native)
            case .ended:
                let edge = start
                start = nil
                finish(edge.flatMap{DailyHomeRibbonSwipe.dayOffset(from:$0,translation:pan.translation(in:scroll))})
                settleAfterNativeScroll()
            case .cancelled, .failed:
                start = nil;finish(nil);settleAfterNativeScroll()
            default:
                break
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> Probe {
        let view = Probe()
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        return view
    }
    func updateUIView(_ view: Probe, context: Context) {
        context.coordinator.preview=preview
        context.coordinator.tracking=tracking
        context.coordinator.offsetChanged=offsetChanged
        context.coordinator.initialEdge=initialEdge
        context.coordinator.finish=finish
        context.coordinator.connect(view)
    }
    static func dismantleUIView(_ view: Probe, coordinator: Coordinator) { coordinator.disconnect() }
}
