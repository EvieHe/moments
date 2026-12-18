import SwiftUI
import Combine

/// Transient presentation only. Never published by PersonalStore and never
/// written to disk. Legacy free paper still uses its layout-affecting proposal.
@MainActor
final class EditorRealtimePreview:ObservableObject {
    struct Crop:Equatable {
        let day:String
        let layer:PersonalLayer
        let window:PhotoCrop?
    }
    struct PageSample:Equatable {
        var day:String?
        var pair:PersonalPage?
        var group:PersonalPage?
        var width:PersonalLayer?
        var pairLayers:[UUID:PersonalLayer]=[:]
        var groupLayers:[UUID:PersonalLayer]=[:]
        func layer(for base:PersonalLayer,day:String,allowGroup:Bool)->PersonalLayer {
            guard self.day==day else{return base}
            if let width,width.id==base.id {return width}
            if pair != nil {return pairLayers[base.id] ?? base}
            if allowGroup,group != nil {return groupLayers[base.id] ?? base}
            return base
        }
        func applying(to base:PersonalPage,day:String,allowGroup:Bool)->PersonalPage {
            guard self.day==day else{return base}
            var page=pair ?? (allowGroup ? group:nil) ?? base
            if let width,let i=page.items.firstIndex(where:{$0.id==width.id}) {page.items[i]=width}
            return page
        }
    }
    // Each artwork owns a stable channel. Only actually changed effective
    // proposals notify that artwork; page-wide chrome keeps its own clock.
    struct LayerProjection:Equatable {
        let day:String?
        let plain:PersonalLayer?
        let grouped:PersonalLayer?
    }
    final class LayerSignal {
        let id:UUID
        let changes=PassthroughSubject<Void,Never>()
        init(id:UUID){self.id=id}
    }
    private final class WeakSignal {
        weak var value:LayerSignal?
        init(_ value:LayerSignal){self.value=value}
    }
    private var signals:[UUID:WeakSignal]=[:]
    func signal(for id:UUID)->LayerSignal {
        if let existing=signals[id]?.value {return existing}
        signals=signals.filter{$0.value.value != nil}
        let signal=LayerSignal(id:id);signals[id]=WeakSignal(signal);return signal
    }
    private func projection(_ sample:PageSample,id:UUID)->LayerProjection {
        let width=sample.width.flatMap{$0.id==id ? $0:nil}
        let plain=width ?? (sample.pair != nil ? sample.pairLayers[id]:nil)
        let grouped=plain ?? (sample.pair==nil && sample.group != nil ? sample.groupLayers[id]:nil)
        return .init(day:plain==nil && grouped==nil ? nil:sample.day,plain:plain,grouped:grouped)
    }
    private func publish(_ next:PageSample) {
        let old=page
        guard next != old else{return}
        page=next
        // Copy the live recipients before synchronous delivery. A subscriber
        // cannot invalidate this iteration by changing its own lifetime.
        let changed=signals.compactMap { id,entry -> LayerSignal? in
            guard let signal=entry.value,projection(old,id:id) != projection(next,id:id) else{return nil}
            return signal
        }
        for signal in changed {signal.changes.send(())}
    }
    @Published private(set) var page=PageSample()
    @Published private(set) var crop:Crop?
    var pair:PersonalPage? {page.pair}
    var group:PersonalPage? {page.group}
    var width:PersonalLayer? {page.width}
    private func change(day:String?,_ update:(inout PageSample)->Void) {
        var next=page
        if let day,next.day != day {next=PageSample(day:day)}
        update(&next)
        if next.pair==nil && next.group==nil && next.width==nil {next.day=nil}
        publish(next)
    }
    func setPair(_ value:PersonalPage,day:String){
        guard page.day != day || page.pair != value else{return}
        change(day:day){$0.pair=value;$0.pairLayers=Dictionary(value.items.map{($0.id,$0)},uniquingKeysWith:{first,_ in first})}
    }
    func setGroup(_ value:PersonalPage,day:String){
        guard page.day != day || page.group != value else{return}
        change(day:day){$0.group=value;$0.groupLayers=Dictionary(value.items.map{($0.id,$0)},uniquingKeysWith:{first,_ in first})}
    }
    func setWidth(_ value:PersonalLayer,day:String){change(day:day){$0.width=value}}
    func clearPair(){change(day:nil){$0.pair=nil;$0.pairLayers=[:]}}
    func clearGroup(){change(day:nil){$0.group=nil;$0.groupLayers=[:]}}
    func clearWidth(){change(day:nil){$0.width=nil}}
    func setCrop(_ value:Crop){if crop != value {crop=value}}
    func clearCrop(){if crop != nil {crop=nil}}
    func clearAll(){publish(PageSample());clearCrop()}
}

/// Keep gesture/scroll owner and entire root stable during the preview.
/// This first local consumer still renders exact legal geometry, rather
/// than approximating crop or text transforms with a bitmap.
@MainActor
struct EditorRealtimePageSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String
    let base:PersonalPage
    let allowGroup:Bool
    let enabled:Bool
    @ViewBuilder let content:(PersonalPage)->Content
    @State private var sample=EditorRealtimePreview.PageSample()
    var body:some View {
        content(enabled ? sample.applying(to:base,day:day,allowGroup:allowGroup):base)
            .onReceive(presentation.$page){next in
                if next != sample {sample=next}
            }
            .onAppear{sample=presentation.page}
    }
}

@MainActor
struct EditorRealtimeCropSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String?
    let layer:PersonalLayer
    @ViewBuilder let content:(PersonalLayer,PhotoCrop?)->Content
    @State private var sample:EditorRealtimePreview.Crop?
    var body:some View {
        let current=sample.flatMap{$0.day==day && $0.layer.id==layer.id ? $0:nil}
        content(current?.layer ?? layer,current?.window)
            .onReceive(presentation.$crop){next in
                if next != sample {sample=next}
            }
            .onAppear{sample=presentation.crop}
    }
}

/// Each subscriber does one dictionary lookup. Unchanged objects retain their
/// view identity, media task and render graph; only a changed proposal causes
/// a local state write. Keep the durable document outside this clock.
@MainActor
struct EditorRealtimeLayerSurface<Content:View>:View {
    let presentation:EditorRealtimePreview
    let day:String
    let base:PersonalLayer
    let allowGroup:Bool
    let enabled:Bool
    let board:PaperBoardGeometry
    let allowRigid:Bool
    private let baseContent:Content
    // Retain the channel for the mounted lifetime, not just the ephemeral
    // View value that constructs the subscription.
    @State private var signal:EditorRealtimePreview.LayerSignal
    let content:(PersonalLayer)->Content
    @State private var proposal:PersonalLayer?
    init(presentation:EditorRealtimePreview,day:String,base:PersonalLayer,allowGroup:Bool,enabled:Bool,
         board:PaperBoardGeometry,allowRigid:Bool,@ViewBuilder content:@escaping(PersonalLayer)->Content) {
        self.presentation=presentation;self.day=day;self.base=base;self.allowGroup=allowGroup
        self.enabled=enabled;self.board=board;self.allowRigid=allowRigid
        self.content=content;self.baseContent=content(base)
        _signal=State(initialValue:presentation.signal(for:base.id))
    }
    private func refresh(_ sample:EditorRealtimePreview.PageSample) {
        let candidate=enabled ? sample.layer(for:base,day:day,allowGroup:allowGroup):base
        let next=candidate==base ? nil:candidate
        if proposal != next {proposal=next}
    }
    var body:some View {
        let current=enabled ? (proposal ?? base):base
        let pose=allowRigid && current != base ? EditorRigidPose.make(base:base,candidate:current,board:board):nil
        // A stable prebuilt content value avoids re-running image/contour/
        // layout construction just to move an already prepared object.
        Group {
            if current==base || pose != nil {baseContent}
            else {content(current)}
        }
            .modifier(EditorPresentationTransform(scale:pose?.scale ?? 1,
                degrees:CGFloat(pose?.angle ?? 0),offset:pose?.offset ?? .zero,anchor:pose?.anchor ?? .center))
            .onReceive(signal.changes){_ in refresh(presentation.page)}
            .onChange(of:base,initial:true){_,_ in
                if signal.id != base.id {signal=presentation.signal(for:base.id)}
                refresh(presentation.page)
            }
            .onChange(of:ObjectIdentifier(presentation)){_,_ in
                signal=presentation.signal(for:base.id);refresh(presentation.page)
            }
            .onChange(of:allowGroup){_,_ in refresh(presentation.page)}
            .onChange(of:enabled){_,_ in refresh(presentation.page)}
            .onChange(of:day){_,_ in refresh(presentation.page)}
    }
}

/// One presentation-only affine transform, using the actual laid-out size
/// and the same pivot/order as scale -> rotation -> translation. SwiftUI
/// owns compositing and hit testing; this is not a parallel UIKit document.
private struct EditorPresentationTransform:GeometryEffect {
    var scale:CGFloat
    var degrees:CGFloat
    var offset:CGSize
    var anchor:UnitPoint
    typealias AnimatableData=AnimatablePair<AnimatablePair<CGFloat,CGFloat>,
        AnimatablePair<AnimatablePair<CGFloat,CGFloat>,AnimatablePair<CGFloat,CGFloat>>>
    var animatableData:AnimatableData {
        get {.init(.init(scale,degrees),.init(.init(offset.width,offset.height),.init(anchor.x,anchor.y)))}
        set {
            scale=newValue.first.first;degrees=newValue.first.second
            offset=CGSize(width:newValue.second.first.first,height:newValue.second.first.second)
            anchor=UnitPoint(x:newValue.second.second.first,y:newValue.second.second.second)
        }
    }
    func effectValue(size:CGSize)->ProjectionTransform {
        ProjectionTransform(EditorRigidPose.matrix(scale:scale,degrees:degrees,offset:offset,anchor:anchor,size:size))
    }
}

/// Rigid transforms reuse the exact base view and transform its presentation.
/// If appearance, crop, text layout, material or non-uniform geometry changes,
/// retain the exact per-object renderer rather than approximating the edit.
struct EditorRigidPose:Equatable {
    let scale:CGFloat
    let angle:Double
    let offset:CGSize
    let anchor:UnitPoint
    static func matrix(scale:CGFloat,degrees:CGFloat,offset:CGSize,anchor:UnitPoint,size:CGSize)->CGAffineTransform {
        let pivot=CGPoint(x:anchor.x*size.width,y:anchor.y*size.height)
        let radians=degrees * .pi/180
        let a=scale*cos(radians),b=scale*sin(radians)
        return CGAffineTransform(a:a,b:b,c:-b,d:a,
            tx:pivot.x-a*pivot.x+b*pivot.y+offset.width,
            ty:pivot.y-b*pivot.x-a*pivot.y+offset.height)
    }
    static func make(base:PersonalLayer,candidate:PersonalLayer,board:PaperBoardGeometry)->Self? {
        guard base.id==candidate.id,base.hasMedia,!base.isEmptyPhotoFrame,
              base.photoMovie==nil,base.dynamicSticker==nil,
              base.directLayoutGroup==nil,base.studioSlotIndex==nil,base.calendarSlotDate==nil,
              board.size.width>0,board.size.height>0 else{return nil}
        var projected=base
        projected.at=candidate.at;projected.angle=candidate.angle
        projected.authoredPaperOverflow=candidate.authoredPaperOverflow
        let old=base.logicalSize(),new=candidate.logicalSize()
        guard old.width>0,old.height>0,new.width>0,new.height>0 else{return nil}
        let ratio=new.width/old.width
        let uniform=abs(new.height/old.height-ratio)<0.00001
        // The unscaled artwork's intrinsic effects must not change size.
        // Translation/rotation keep even styled media identical; only plain
        // media admit scale reuse. All other scales use the existing renderer.
        if abs(ratio-1)>0.00001 {
            guard uniform,base.material==nil,base.elementMask==nil,base.stickerMask==nil,
                  base.refinement==nil,base.templateStickerTrim==nil,
                  (base.isSticker && base.displayEdge == .original && !base.displayShadow && base.backing==nil && base.outlinePattern==nil ||
                   base.isPhoto && (base.photoFrame ?? .original) == .original && base.shadow != true &&
                   base.photoContour==nil && (base.photoBorderWidth ?? 0)==0 && base.photoGrade==nil && base.photoFilter==nil) else{return nil}
        }
        projected.scale=candidate.scale
        if base.supportsFreeStickerSizing {projected.templateStickerBaseEdge=candidate.templateStickerBaseEdge}
        guard projected==candidate,uniform,ratio.isFinite,ratio>0 else{return nil}
        let start=board.local(base.at),end=board.local(candidate.at)
        guard [start.x,start.y,end.x,end.y,board.size.width,board.size.height,candidate.angle,base.angle].allSatisfy(\.isFinite) else{return nil}
        return .init(scale:ratio,angle:candidate.angle-base.angle,
                     offset:CGSize(width:end.x-start.x,height:end.y-start.y),
                     anchor:UnitPoint(x:start.x/board.size.width,y:start.y/board.size.height))
    }
}
