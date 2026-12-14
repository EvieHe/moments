import SwiftUI
import UIKit

/// Only a new, outward drag which begins at an edge can change dates.
/// Native scrolling and deceleration never feed the date selection.
enum DailyHomeRibbonSwipe {
    struct Edge: Equatable {
        let leading: Bool
        let trailing: Bool

        init(offset: CGFloat, minimum: CGFloat, maximum: CGFloat) {
            leading = offset <= minimum + 1
            trailing = offset >= maximum - 1
        }
    }

    static func direction(from edge: Edge, translation: CGPoint) -> Int? {
        let x = translation.x
        guard abs(x) > 8, abs(x) > abs(translation.y) * 1.25 else { return nil }
        if x > 0, edge.leading { return -1 }
        if x < 0, edge.trailing { return 1 }
        return nil
    }
    static func dayOffset(from edge: Edge, translation: CGPoint) -> Int? {
        guard abs(translation.x)>=44 else{return nil}
        return direction(from:edge,translation:translation)
    }
    static func previewOffset(distance:CGFloat,viewport:CGFloat)->CGFloat {
        guard viewport>0,distance.isFinite else{return 0}
        let limit=viewport*0.92
        return min(limit,limit*(1-exp(-max(0,distance-8)/max(1,limit))))
    }
}

/// Keep all snap destinations inside the real content, with no fake edge cells.
enum DailyRibbonGeometry {
    static func cellWidth(viewport: CGFloat, density: Double, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(min(6, max(2, density)))
        return max(44, (viewport - (count - 1) * spacing) / count)
    }
    static func windowCount(viewport:CGFloat,cellWidth:CGFloat,spacing:CGFloat,inset:CGFloat)->Int {
        max(1,Int(ceil(max(1,viewport-2*inset+spacing)/max(1,cellWidth+spacing)))+1)
    }
    static func focusDistance(center:CGFloat,viewport:CGFloat)->CGFloat {
        min(1,abs(center-viewport/2)/max(1,viewport/2))
    }
    static func nearestDay(_ day:String, direction:Int, available:[String], today:String)->String? {
        guard direction == -1 || direction == 1 else{return nil}
        let valid=available.filter{$0<=today}
        return direction<0 ? valid.filter{$0<day}.max():valid.filter{$0>day}.min()
    }
    static func smooth(_ value:CGFloat)->CGFloat {
        let t=min(1,max(0,value));return t*t*(3-2*t)
    }
    static func settleProgress(_ value:CGFloat)->CGFloat {
        let t=min(1,max(0,value));let remaining=1-t
        return 1-remaining*remaining*remaining
    }
    static func interruptedShift(start:CGFloat,translation:CGFloat,direction:Int,viewport:CGFloat)->CGFloat {
        let x=start+translation
        return direction<0 ? min(viewport,max(0,x)):max(-viewport,min(0,x))
    }
    struct Depth:Equatable {
        let scale:CGFloat
        let opacity:Double
        let y:CGFloat
    }
    // Central cells retain their native stride. Only the edges recede.
    static func depth(center:CGFloat, viewport:CGFloat, cellWidth:CGFloat)->Depth {
        let zone=min(viewport*0.24,max(12,cellWidth*0.64))
        let distance=min(center,viewport-center)
        let t=smooth((zone-distance)/max(1,zone))
        // Opacity follows the entire center-to-edge distance, independently
        // of the edge-only compression. Keep the ordinary rail brighter than
        // any overflow poster (maximum opacity 0.44).
        let fade = smooth(focusDistance(center:center,viewport:viewport))
        return Depth(scale:1-0.56*t,opacity:Double(1-0.55*fade),y:7*t)
    }
    struct StackDepth:Equatable {
        let edgeDistance:CGFloat
        let scale:CGFloat
        let opacity:Double
        let y:CGFloat
    }
    // Neighbor/overflow posters enter and leave at zero opacity. Stable
    // record identities and continuous fractional distance avoid index jumps.
    static func stackDepth(outward:CGFloat,stride:CGFloat)->StackDepth? {
        guard outward.isFinite,stride.isFinite,stride>0 else{return nil}
        let d=outward/stride
        guard d>0,d<3 else{return nil}
        // Visible near silhouette, distinct depth layers, fully inside the
        // viewport. Only the farthest layer approaches zero opacity.
        let opacity=0.44*smooth(d/0.35)*(1-smooth((d-0.9)/2.1))
        return StackDepth(edgeDistance:26-5*d,scale:0.78-0.13*d,opacity:Double(opacity),y:3+5*d)
    }
    static let edgeInset:CGFloat=36
    static func stackSize(cellWidth:CGFloat,depth:StackDepth)->CGFloat {
        max(0,min(46,cellWidth*depth.scale,2*(depth.edgeDistance-2)))
    }
    static func adjacentCenter(direction:Int,first:CGFloat,count:Int,stride:CGFloat,
                               viewport:CGFloat,leading:CGFloat,contentWidth:CGFloat)->CGFloat {
        // At the natural limit, place the nearest populated day's preview
        // at a visible depth. Short days must also reveal their next day.
        if direction<0 {return min(first-stride,leading-stride*0.55)}
        let endOffset=max(0,contentWidth-viewport)
        return max(first+CGFloat(count)*stride,viewport+stride*0.55+leading+endOffset)
    }
    static func rowHeight(viewport:CGFloat,density:Double,spacing:CGFloat,inset:CGFloat)->CGFloat {
        let cell=cellWidth(viewport:max(1,viewport-2*inset),density:density,spacing:spacing)
        return max(92,min(190,cell+24))
    }
    static func snap(proposed: CGFloat, viewport: CGFloat, content: CGFloat,
                     cellWidth: CGFloat, spacing: CGFloat, inset: CGFloat) -> CGFloat {
        let end = max(0, content - viewport)
        let x = min(end, max(0, proposed))
        guard end > 0, x > 1, x < end - 1 else { return x }
        let stride = cellWidth + spacing
        guard stride > 0 else { return x }
        let first = inset + cellWidth / 2
        let index = max(0, ((x + viewport / 2 - first) / stride).rounded())
        return min(end, max(0, first + index * stride - viewport / 2))
    }
}

/// Stable selection by visible area and distance to viewport center.
enum DailyRibbonPlayback {
    static func candidates(frames:[UUID:CGRect], viewport:CGRect, eligible:Set<UUID>, budget:Int=2)->[UUID] {
        guard !viewport.isEmpty,!viewport.isNull,budget>0 else{return []}
        return frames.filter { id,frame in
            guard eligible.contains(id),frame.width>0,frame.height>0 else{return false}
            let intersection=frame.intersection(viewport)
            return !intersection.isNull && intersection.width*intersection.height >= frame.width*frame.height*0.8
        }.sorted {
            let a=abs($0.value.midX-viewport.midX),b=abs($1.value.midX-viewport.midX)
            return a==b ? $0.key.uuidString<$1.key.uuidString : a<b
        }.prefix(budget).map(\.key)
    }
}

struct DailyRibbonHostViewport:PreferenceKey {
    static let defaultValue=CGRect.zero
    static func reduce(value:inout CGRect,nextValue:()->CGRect) {value=nextValue()}
}

private struct DailyRibbonMotionFrames: PreferenceKey {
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
        guard let scroll else {touchStartEdge=nil;return}
        let low = -scroll.adjustedContentInset.left
        let high=max(low,scroll.contentSize.width-scroll.bounds.width+scroll.adjustedContentInset.right)
        touchStartEdge=DailyHomeRibbonSwipe.Edge(offset:scroll.contentOffset.x,minimum:low,maximum:high)
    }
    private var focal: CGFloat = 0
    private var requested: (stride: CGFloat, expected: CGFloat, inset: CGFloat)?
    func connect(_ view: UIScrollView) {
        scroll=view
        alignIfReady()
    }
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
        guard enabled, context.axes.contains(.horizontal) else { return }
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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var position: UUID?
    @State private var viewportWidth: CGFloat = 350
    @State private var contentLeading:CGFloat = 0
    private var scrollAnchor: Binding<UUID?> { rememberedPosition ?? $position }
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
    @State private var railViewport:CGRect = .zero
    @State private var lastEdgeOffset:CGFloat=0
    @State private var edgePreviewRecords:[DailyStickerRecord]=[]
    @State private var memorySuspended=false
    private final class DailyRibbonMotionGeometry {
        var frames:[UUID:CGRect]=[:]
    }
    private var prewarmAllowed:Bool { playbackAllowed && scenePhase == .active && !memorySuspended && !pinching && !dragging && !edgeSettling }
    private var canPlay:Bool { playbackAllowed && scenePhase == .active && !reduceMotion && !pinching && !dragging && !edgeSettling && edgeDirection==nil && handoff==nil && !memorySuspended }
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("moments.sticker.ribbon.density") private var density = 4.5
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing = 10.0
    private let inset: CGFloat = DailyRibbonGeometry.edgeInset
    private var gap: CGFloat { CGFloat(min(20, max(4, spacing))) }

    @AppStorage("moments.sticker.list.backdrop") private var backdrop=StickerListBackdrop.paper.rawValue
    private var availableDays:[String] { (store.notebook.dailyStickers ?? []).map(\.day) }
    private func neighbor(_ direction:Int)->String? {
        DailyRibbonGeometry.nearestDay(day,direction:direction,available:availableDays,today:PersonalDay.today)
    }
    private struct EdgePoster:Identifiable {
        let record:DailyStickerRecord
        let depth:DailyRibbonGeometry.StackDepth
        var id:UUID {record.id}
    }
    private func stackRecords(_ direction:Int,width:CGFloat,cellWidth:CGFloat)->[EdgePoster] {
        let stride=max(1,cellWidth+gap)
        let base=contentLeading+inset+cellWidth/2
        let boundary:CGFloat=direction<0 ? 0:width
        var candidates:[(DailyStickerRecord,CGFloat)]=[]
        // Only a bounded index range near this edge, even with 1000 records.
        guard base.isFinite,width.isFinite,stride.isFinite else{return []}
        let logical=(boundary-base)/stride
        let bounded=min(CGFloat(records.count+4),max(-4,logical))
        let pivot=Int(direction<0 ? floor(bounded):ceil(bounded))
        for delta in 0..<3 {
            let i=pivot+direction*delta
            if records.indices.contains(i) {candidates.append((records[i],base+CGFloat(i)*stride))}
        }
        if let key=neighbor(direction) {
            let values=store.dailyRecords(key)
            let adjacent=direction<0 ? Array(values.suffix(3).reversed()):Array(values.prefix(3))
            let contentWidth=CGFloat(records.count)*cellWidth+CGFloat(max(0,records.count-1))*gap+2*inset
            let adjacentBase=DailyRibbonGeometry.adjacentCenter(direction:direction,first:base,count:records.count,
                stride:stride,viewport:width,leading:contentLeading,contentWidth:contentWidth)
            for (i,record) in adjacent.enumerated() {
                let center=adjacentBase+CGFloat(direction*i)*stride
                candidates.append((record,center))
            }
        }
        let posters=candidates.compactMap {record,center -> EdgePoster? in
            DailyRibbonGeometry.stackDepth(outward:CGFloat(direction)*(center-boundary),stride:stride).map{EdgePoster(record:record,depth:$0)}
        }.sorted{$0.depth.edgeDistance>$1.depth.edgeDistance}
        return Array(posters.prefix(3).reversed())
    }
    private func edgeStack(_ direction:Int,width:CGFloat,cellWidth:CGFloat)->some View {
        let values=stackRecords(direction,width:width,cellWidth:cellWidth)
        let progress=min(1,abs(edgeShift)/max(1,width))
        let visibility=edgeDirection==direction ? 1-DailyRibbonGeometry.smooth(progress*3):1
        return ZStack {
            ForEach(values) {poster in
                let size=DailyRibbonGeometry.stackSize(cellWidth:cellWidth,depth:poster.depth)
                CollectionStickerArtwork(store:store,id:poster.record.asset,tier:.small,surfaceBackdrop:false)
                    .padding(1).frame(width:size,height:size)
                    .opacity(poster.depth.opacity*Double(visibility))
                    .position(x:direction<0 ? poster.depth.edgeDistance:width-poster.depth.edgeDistance,
                              y:rowHeight/2+poster.depth.y)
            }
        }.frame(width:width,height:rowHeight).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func clearEdge() {
        edgeClock.cancel();edgeEpoch=UUID();edgeDirection=nil;edgeShift=0;lastEdgeOffset=0
        edgeSettling=false;interruptedShift=nil;edgePreviewRecords=[]
    }
    private func trackingChanged(_ active:Bool) {
        dragging=active
        guard active else{return}
        activeMotion=[];memorySuspended=false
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
            edgeShift=0;lastEdgeOffset=0
            return
        }
        if edgeDirection != direction {edgePreviewRecords=store.dailyRecords(key)}
        edgeDirection=direction
        edgeShift=reduceMotion ? 0 : -CGFloat(direction)*DailyHomeRibbonSwipe.previewOffset(distance:abs(translation),viewport:width)
        lastEdgeOffset=reduceMotion ? 0:nativeOffset
    }
    private func finishEdge(_ direction:Int?,width:CGFloat) {
        guard !edgeSettling else{return}
        let resolved=interruptedShift != nil ? (abs(edgeShift)>=width/2 ? edgeDirection:nil):direction
        interruptedShift=nil
        let next=resolved.flatMap{neighbor($0)}
        let commit=next != nil && !touches.blocked && !pinching ? resolved:nil
        guard edgeDirection != nil || commit != nil else{clearEdge();return}
        if reduceMotion {clearEdge();if let commit {stepDay(commit)};return}
        if let commit,edgeDirection != commit,let next {edgePreviewRecords=store.dailyRecords(next);edgeDirection=commit}
        edgeSettling=true
        let epoch=UUID();edgeEpoch=epoch
        let from=edgeShift,native=lastEdgeOffset
        let target=commit.map{-CGFloat($0)*width} ?? 0
        edgeClock.run(duration:JournalContentTransition.settleDuration,sample:{progress in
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
                    let id=commit<0 ? edgePreviewRecords.last?.id:edgePreviewRecords.first?.id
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
            if !overlap.isNull,overlap.width>=frame.width*0.8 {
                var tx=Transaction(animation:nil);tx.disablesAnimations=true
                withTransaction(tx) {handoff=nil}
            }
        }
        let eligible=Set(records.compactMap { record -> UUID? in
            guard let sticker=store.dailySticker(record.asset),sticker.displayAsset==sticker.id,sticker.dynamicSticker?.valid==true else{return nil}
            return record.id
        })
        let visible=viewport.intersection(hostViewport)
        let next=DailyRibbonPlayback.candidates(frames:frames,viewport:visible,eligible:eligible)
        if next != motionCandidates {activeMotion.formIntersection(next);motionCandidates=next}
    }
    private func previewRow(_ direction:Int,values:[DailyStickerRecord],translation:CGFloat,width:CGFloat,cellWidth:CGFloat)->some View {
        let count=DailyRibbonGeometry.windowCount(viewport:width,cellWidth:cellWidth,spacing:gap,inset:inset)
        let visible=direction<0 ? Array(values.suffix(count)):Array(values.prefix(count))
        let contentWidth=CGFloat(visible.count)*cellWidth+CGFloat(max(0,visible.count-1))*gap+2*inset
        let scrollable=contentWidth>width+1
        let leading=direction<0 && scrollable ? width-contentWidth+inset:inset
        return HStack(spacing:gap) {
            if visible.isEmpty {
                Image(systemName:"plus").font(.system(size:20,weight:.light)).foregroundStyle(ink.opacity(0.54))
                    .frame(maxWidth:.infinity)
            } else {
                ForEach(Array(visible.enumerated()),id:\.element.id) {index,record in
                    let center=leading+CGFloat(index)*(cellWidth+gap)+cellWidth/2+translation
                    let pose=DailyRibbonGeometry.depth(center:center,viewport:width,cellWidth:cellWidth)
                    StickerGridArtwork(store:store,asset:record.asset,tier:cellWidth>=115 ? .medium:.small,surfaceBackdrop:false)
                        .frame(width:cellWidth,height:rowHeight-8)
                        .scaleEffect(pose.scale).opacity(pose.opacity).offset(y:pose.y)
                }
            }
        }.padding(.horizontal,inset).frame(width:width,height:rowHeight,alignment:direction<0 && scrollable ? .trailing:.leading)
            .clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let cellWidth = DailyRibbonGeometry.cellWidth(viewport: max(1, width - 2 * inset),
                density: pinchDensity ?? density, spacing: gap)
            let scrollable = CGFloat(records.count) * cellWidth + CGFloat(max(0, records.count - 1)) * gap + 2 * inset > width + 1
            let rail = ribbonRail(width: width, cellWidth: cellWidth, scrollable: scrollable, geometry: geometry)
            let interactive = ribbonGestureSurface(rail, width: width, cellWidth: cellWidth)
            return ribbonLifecycle(interactive, width: width, cellWidth: cellWidth, geometry: geometry)
        }
        .frame(height: rowHeight)
    }

    // Separate the rail, gesture and lifecycle generic expressions for Swift's type checker.
    private func ribbonRail(width: CGFloat, cellWidth: CGFloat, scrollable: Bool, geometry: GeometryProxy) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius:10)
                .fill((StickerListBackdrop(rawValue:backdrop) ?? .paper).color)
                .allowsHitTesting(false).accessibilityHidden(true)
            // Overflow posters are behind every ordinary rail/preview cell,
            // but above the shared backdrop. Within each stack, the nearest
            // poster is drawn last. Keep these decorative siblings hit-test free.
            edgeStack(-1,width:width,cellWidth:cellWidth)
            edgeStack(1,width:width,cellWidth:cellWidth)
            if let direction=edgeDirection,!reduceMotion {
                let translation=CGFloat(direction)*width+edgeShift+lastEdgeOffset
                previewRow(direction,values:edgePreviewRecords,translation:translation,width:width,cellWidth:cellWidth)
                    .offset(x:translation)
            }
            nativeRail(width:width,cellWidth:cellWidth,scrollable:scrollable,geometry:geometry)
            if let pending=handoff,pending.day==day {
                previewRow(pending.direction,values:pending.records,translation:0,width:width,cellWidth:cellWidth)
            }
        }
    }

    private func nativeRail(width:CGFloat,cellWidth:CGFloat,scrollable:Bool,geometry:GeometryProxy)->some View {
        ScrollView(.horizontal) {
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
                    .padding(.horizontal, inset)
                }
            }
            .background {
                DailyHomePanObserver(preview:{ direction,distance,nativeOffset in previewEdge(direction,distance,nativeOffset,width:width) },
                    tracking:trackingChanged,
                    offsetChanged:{leading in
                        if leading.isFinite,abs(contentLeading-leading)>0.25 {contentLeading=leading}
                    },
                    initialEdge:{pinchAnchor.touchStartEdge},
                    finish:{ direction in finishEdge(direction,width:width) }).frame(width: 0, height: 0)
                    .allowsHitTesting(false).accessibilityHidden(true)
                CaptureScrollProbe(tracksLayout:true) {pinchAnchor.connect($0)}
                    .frame(width:0,height:0).allowsHitTesting(false)
            }
            // Move content, not the viewport. The native pan remains reachable
            // even when the outgoing day has almost left the screen.
            .offset(x:edgeShift)
        }
        .accessibilityIdentifier("daily-ribbon-" + day)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.always, axes: .horizontal)
        .coordinateSpace(name: "dailyRibbonViewport")
        .scrollPosition(id: scrollAnchor, anchor: .center)
        .scrollTargetBehavior(DailyRibbonSnap(cellWidth: cellWidth, spacing: gap, inset: inset,
            enabled: scrollable && !pinching))
        .scrollDisabled(pinching)
        .contentShape(Rectangle())
        .onPreferenceChange(DailyRibbonMotionFrames.self) {frames in
            updateMotion(frames,viewport:geometry.frame(in:.global))
        }
        .clipped()
        .opacity(handoff?.day==day ? 0:1)
    }

    private func ribbonGestureSurface<Content: View>(_ content: Content, width: CGFloat, cellWidth: CGFloat) -> some View {
        content
            .background {
                InteractionTouchProbe(gate: touches, enabled:scenePhase == .active, first:{pinchAnchor.recordTouchStart()}, begin: { point in
                    clearEdge();handoff=nil;activeMotion=[]
                    pinchEpoch=UUID()
                    pinchStart = density
                    pinchAnchor.clear()
                    pinchAnchor.begin(at:point.x,stride:cellWidth+gap,inset:inset)
                    pinching = true
                }, changed: { scale, translation in
                    guard pinching else{return}
                    let next=min(6,max(2,pinchStart / Double(max(0.1,scale))))
                    pinchDensity=next
                    let nextWidth=DailyRibbonGeometry.cellWidth(viewport:max(1,width-2*inset),density:next,spacing:gap)
                    let expected=max(width,CGFloat(records.count)*nextWidth+CGFloat(max(0,records.count-1))*gap+2*inset)
                    pinchAnchor.update(stride:nextWidth+gap,expected:expected,inset:inset,translation:translation.width)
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
            .onChange(of:geometry.frame(in:.global),initial:true) {_,frame in railViewport=frame;updateMotion(motionGeometry.frames,viewport:frame)}
            .onChange(of:hostViewport) {_,_ in updateMotion(motionGeometry.frames,viewport:railViewport)}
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
                    let adjacent=store.dailyRecords(key)
                    let window=direction<0 ? Array(adjacent.suffix(count)):Array(adjacent.prefix(count))
                    for record in window {
                        guard !Task.isCancelled else{return}
                        _=await store.thumbnail(store.dailySticker(record.asset)?.displayAsset ?? record.asset,tier:tier)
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
            .task(id:handoff?.day) {
                // Keep the same rendered neighbor until the new native target
                // has actually laid out; avoid an uncovered scroll reset.
                guard let pending=handoff,pending.day==day else{return}
                do {try await Task.sleep(for:.milliseconds(250))} catch{return}
                guard handoff?.day==pending.day else{return}
                scrollAnchor.wrappedValue=pending.target
                do {try await Task.sleep(for:.milliseconds(450))} catch{return}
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
                if let current=scrollAnchor.wrappedValue,!ids.contains(current) {scrollAnchor.wrappedValue=enterAtEnd ? ids.last:ids.first}
                updateMotion(motionGeometry.frames,viewport:railViewport)
            }
            .accessibilityAction(named: Text(MomentL10n.text("Previous day"))) { if !edgeSettling {stepDay(-1)} }
            .accessibilityAction(named: Text(MomentL10n.text("Next day"))) { if !edgeSettling {stepDay(1)} }
            .accessibilityAction(named: Text(MomentL10n.text("Open journal"))) { if !edgeSettling {openJournal?()} }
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
                    let count=CGFloat(records.count)
                    contentLeading=enterAtEnd ? min(0,width-(count*cellWidth+max(0,count-1)*gap+2*inset)):0
                    scrollAnchor.wrappedValue=enterAtEnd ? records.last?.id:records.first?.id
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) {_ in
                memorySuspended=true;activeMotion=[]
            }
            .onChange(of:scenePhase) {_,phase in
                if phase == .active {memorySuspended=false}
                if phase != .active {clearEdge();handoff=nil;dragging=false;activeMotion=[];pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false}
            }
            .onDisappear {clearEdge();handoff=nil;dragging=false;activeMotion=[];pinchEpoch=UUID();pinchAnchor.clear();pinchDensity=nil;pinching=false;touches.presentationBlocked=false}
            .onAppear {
                // An explicit day selection starts at the first photo; entering
                // from the following day starts at the last photo instead.
                // Do not jump when the existing ribbon merely reappears.
                if let current = scrollAnchor.wrappedValue, records.contains(where: { $0.id == current }) { return }
                scrollAnchor.wrappedValue = enterAtEnd ? records.last?.id : records.first?.id
            }
    }
    private func tile(_ record: DailyStickerRecord, width: CGFloat, viewport: CGFloat, focused: Bool) -> some View {
        let animateFocus = !reduceMotion && focused && !pinching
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
            let pose = animateFocus ? DailyRibbonGeometry.depth(center:center,viewport:viewport,cellWidth:width):DailyRibbonGeometry.Depth(scale:1,opacity:1,y:0)
            return content.scaleEffect(pose.scale).opacity(pose.opacity).offset(y:pose.y)
        }
    }
}

/// Observe the nearest scroll view's native pan without replacing its
/// delegate, intercepting taps, or competing with the outer vertical scroll.
private struct DailyHomePanObserver: UIViewRepresentable {
    let preview:(Int?,CGFloat,CGFloat)->Void
    let tracking:(Bool)->Void
    let offsetChanged:(CGFloat)->Void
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
        var offsetChanged:(CGFloat)->Void={_ in}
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
            let leading=minimum-min(maximum,max(minimum,scroll.contentOffset.x))
            offsetChanged(leading)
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
