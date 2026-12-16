import SwiftUI
import UIKit

/// Merge only consecutive immutable objects; never reorder across a live
/// object, remove a reader action, or bake authored animation.
struct JournalPreparedLayerRun:Identifiable {
    let layers:[PersonalLayer]
    let prepared:Bool
    var id:UUID {layers[0].id}
    static func eligible(_ layer:PersonalLayer)->Bool {
        NotebookStickerMotion.zero.weight(layer,order:0)==0 &&
        !NotebookArrivalPolicy.eligible(layer,authored:nil) && artworkEligible(layer)
    }
    static func artworkEligible(_ layer:PersonalLayer)->Bool {
        !layer.isEmptyPhotoFrame && layer.photoMovie==nil && layer.dynamicSticker==nil &&
        layer.decorationMotion==nil && layer.photoGrade==nil && layer.photoFilter==nil &&
        layer.textMask==nil && layer.stickerMask==nil && layer.elementMask==nil
    }
    static func partition(_ layers:[PersonalLayer],enabled:Bool)->[Self] {
        var output:[Self]=[],pending:[PersonalLayer]=[]
        var count=0
        func flush() {
            guard !pending.isEmpty else{return}
            if pending.count>=3 && count<2 {
                output.append(.init(layers:pending,prepared:true));count+=1
            } else {output.append(contentsOf:pending.map{.init(layers:[$0],prepared:false)})}
            pending.removeAll()
        }
        for layer in layers {
            if enabled && eligible(layer) {pending.append(layer)}
            else {flush();output.append(.init(layers:[layer],prepared:false))}
        }
        flush()
        return output
    }
}

struct JournalRasterInput:Hashable {
    let key:String
    let tier:JournalPreviewTier
}

enum JournalRasterSignature:Equatable {
    case objects([PersonalLayer])
    case surface(PersonalPage)
}
private struct JournalRasterRequest:Equatable {
    let key:String
    let signature:JournalRasterSignature
}
private struct JournalRasterTaskID:Equatable {
    let request:JournalRasterRequest
    let enabled:Bool
}

/// One admission clock for every mounted paper/object. Offscreen candidates
/// do not each run a polling task. Prioritize the focused page and adapt the
/// spacing to the last actual raster cost; never queue work on a scroll tick.
@MainActor
private final class JournalRasterAdmission {
    static let shared=JournalRasterAdmission()
    private struct Waiter {
        let id:UUID
        let ready:()->Bool
        let priority:()->CGFloat
        let raster:Bool
        let continuation:CheckedContinuation<Bool,Never>
    }
    private var waiters:[Waiter]=[]
    private var pump:Task<Void,Never>?
    private var nextRaster:TimeInterval=0
    private var suspendedUntil:TimeInterval=0
    func wait(raster:Bool,ready:@escaping()->Bool,priority:@escaping()->CGFloat) async -> Bool {
        guard !Task.isCancelled,ProcessInfo.processInfo.systemUptime>=suspendedUntil else{return false}
        let id=UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else{continuation.resume(returning:false);return}
                if waiters.count>=128 {
                    // A full queue must not exclude a newly focused page.
                    guard let worst=waiters.indices.max(by:{waiters[$0].priority()<waiters[$1].priority()}),
                          priority()<waiters[worst].priority() else{continuation.resume(returning:false);return}
                    waiters.remove(at:worst).continuation.resume(returning:false)
                }
                waiters.append(.init(id:id,ready:ready,priority:priority,raster:raster,continuation:continuation))
                start()
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel(id) }
        }
    }
    private func cancel(_ id:UUID) {
        guard let i=waiters.firstIndex(where:{$0.id==id}) else{return}
        waiters.remove(at:i).continuation.resume(returning:false)
    }
    private func start() {
        guard pump==nil else{return}
        pump=Task { @MainActor [weak self] in
            guard let self else{return}
            while !self.waiters.isEmpty {
                let now=ProcessInfo.processInfo.systemUptime
                if now>=self.suspendedUntil {
                    var best:Int?
                    for i in self.waiters.indices {
                        let w=self.waiters[i]
                        if w.raster && now<self.nextRaster {continue}
                        guard w.ready() else{continue}
                        if let old=best {
                            if w.priority()<self.waiters[old].priority(){best=i}
                        } else {best=i}
                    }
                    if let best {
                        let w=self.waiters.remove(at:best)
                        if w.raster {self.nextRaster=now+0.15}
                        w.continuation.resume(returning:true)
                    }
                }
                if self.waiters.isEmpty {break}
                try? await Task.sleep(for:.milliseconds(75))
            }
            self.pump=nil
        }
    }
    func finished(milliseconds:Double) {
        guard milliseconds.isFinite,milliseconds>=0 else{return}
        // Expensive cold renders receive a longer quiet interval rather
        // than forcing a backlog into the next few frames.
        nextRaster=max(nextRaster,ProcessInfo.processInfo.systemUptime+min(1.2,max(0.15,milliseconds*0.025)))
    }
    func pressure() {
        suspendedUntil=ProcessInfo.processInfo.systemUptime+5
        let pending=waiters;waiters.removeAll()
        for w in pending {w.continuation.resume(returning:false)}
    }
}

/// Hard cache accounting instead of relying only on NSCache's advisory cost.
/// The displayed Image may retain its current pixels until unmounted, but the
/// cache itself never accumulates an unbounded history of visited pages.
@MainActor
private final class JournalPreparedRasterCache {
    static let shared=JournalPreparedRasterCache()
    private struct Entry {
        let signature:JournalRasterSignature
        let image:UIImage
        let cost:Int
        var access:UInt64
    }
    private var entries:[String:Entry]=[:]
    private var cost=0
    private var access:UInt64=0
    private let limit=32*1024*1024
    func image(_ request:JournalRasterRequest)->UIImage? {
        guard var entry=entries[request.key],entry.signature==request.signature else{return nil}
        access &+= 1;entry.access=access;entries[request.key]=entry
        return entry.image
    }
    func put(_ image:UIImage,request:JournalRasterRequest) {
        guard let cg=image.cgImage else{return}
        let bytes=cg.bytesPerRow*cg.height
        guard bytes>0,bytes<=limit else{return}
        if let old=entries.removeValue(forKey:request.key){cost-=old.cost}
        while cost+bytes>limit || entries.count>=160 {
            guard let key=entries.min(by:{$0.value.access<$1.value.access})?.key,
                  let old=entries.removeValue(forKey:key) else{break}
            cost-=old.cost
        }
        access &+= 1
        entries[request.key]=Entry(signature:request.signature,image:image,cost:bytes,access:access)
        cost+=bytes
    }
    func clear(){entries.removeAll();cost=0}
}

@MainActor
enum JournalPreparedRasterResources {
    static func memoryPressure(){
        JournalPreparedRasterCache.shared.clear()
        JournalRasterAdmission.shared.pressure()
    }
}

@MainActor
struct JournalPreparedRaster<Snapshot:View,Fallback:View>:View {
    let store:PersonalStore
    let identity:String
    let signature:JournalRasterSignature
    let size:CGSize
    let inputs:[JournalRasterInput]
    let canPrepare:()->Bool
    var priority:()->CGFloat = {0}
    var cachedArtwork:((UIImage)->AnyView)?=nil
    var prepareInputs: (([String:UIImage]) async -> Void)?=nil
    @ViewBuilder let snapshot:([String:UIImage])->Snapshot
    @ViewBuilder let fallback:()->Fallback
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.locale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    // Keep one cache authority; the state holds only its publication token.
    @State private var resolvedRequest:JournalRasterRequest?
    @State private var suspended=false
    private var request:JournalRasterRequest {
        // A last-page anchor write is not a visual change. Content equality
        // and the separate media epoch guard cache reuse across navigation.
        let key="\(store.root.path)|\(ObjectIdentifier(store))|\(store.previewCacheEpoch)|\(identity)|\(size.width)|\(size.height)|\(displayScale)|\(colorScheme)|\(dynamicType)|\(locale.identifier)"
        return JournalRasterRequest(key:key,signature:signature)
    }
    static func fitsBudget(size:CGSize,scale:CGFloat)->Bool {
        let w=size.width*scale,h=size.height*scale
        return w.isFinite && h.isFinite && w>0 && h>0 && max(w,h)<=1600 && w*h<=1_600_000
    }
    var body:some View {
        let request=self.request
        // Read even on a cold miss so completion invalidates the fallback.
        let _=resolvedRequest
        Group {
            if !suspended,let image=JournalPreparedRasterCache.shared.image(request) {
                if let cachedArtwork {cachedArtwork(image)}
                else {
                    Image(uiImage:image).resizable().interpolation(.high).frame(width:size.width,height:size.height)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            } else {fallback()}
        }
        .task(id:JournalRasterTaskID(request:request,enabled:!suspended && scenePhase == .active)) {
            guard !suspended,scenePhase == .active,Self.fitsBudget(size:size,scale:displayScale) else{return}
            if JournalPreparedRasterCache.shared.image(request) != nil {resolvedRequest=request;return}
            let epoch=store.previewCacheEpoch
            guard await JournalRasterAdmission.shared.wait(raster:false,ready:canPrepare,priority:priority),
                  !Task.isCancelled else{return}
            if JournalPreparedRasterCache.shared.image(request) != nil {resolvedRequest=request;return}
            var loaded:[String:UIImage]=[:]
            let tiers=Dictionary(inputs.map{($0.key,$0.tier)},uniquingKeysWith:{ $0.rawValue >= $1.rawValue ? $0:$1 })
            for (asset,tier) in tiers {
                guard !Task.isCancelled,let image=await store.thumbnail(asset,tier:tier,prefetch:true) else{return}
                loaded[asset]=image
            }
            if let prepareInputs {
                await prepareInputs(loaded)
                guard !Task.isCancelled,epoch==store.previewCacheEpoch else{return}
            }
            // A single global queue prioritizes visible work and deduplicates
            // a cache hit that arrived while this view was waiting.
            guard await JournalRasterAdmission.shared.wait(raster:true,ready:canPrepare,priority:priority),
                  epoch==store.previewCacheEpoch,!Task.isCancelled,canPrepare() else{return}
            if JournalPreparedRasterCache.shared.image(request) != nil {resolvedRequest=request;return}
            let span=JournalTrace.begin("PreparedPaperRaster")
            defer {JournalRasterAdmission.shared.finished(milliseconds:JournalTrace.end(span))}
            let renderer=ImageRenderer(content:AnyView(snapshot(loaded))
                .frame(width:size.width,height:size.height)
                .environment(\.colorScheme,colorScheme).environment(\.dynamicTypeSize,dynamicType).environment(\.locale,locale))
            renderer.scale=displayScale
            renderer.proposedSize=ProposedViewSize(size)
            guard let image=renderer.uiImage,!Task.isCancelled,epoch==store.previewCacheEpoch else{return}
            JournalPreparedRasterCache.shared.put(image,request:request)
            resolvedRequest=request
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in
            suspended=true;resolvedRequest=nil
        }
    }
}

@MainActor
struct JournalFixedRunArtwork:View {
    let layers:[PersonalLayer]
    let board:PaperBoardGeometry
    let height:CGFloat
    let images:[String:UIImage]
    var body:some View {
        ZStack(alignment:.topLeading) {
            ForEach(layers) {item in
                let image=images[item.sticker]
                let aspect=image.map{Double($0.size.width/max(1,$0.size.height))} ?? 1
                let logical=item.logicalSize(aspect:aspect)
                let size=CGSize(width:logical.width*board.unit,height:logical.height*board.unit)
                PaperObjectArt(layer:item,image:image,unit:board.unit)
                    .frame(width:size.width,height:size.height,alignment:.top)
                    .journalRotatedArtwork(size:size,angle:item.angle)
                    .position(board.local(item.at))
            }
        }.frame(width:board.size.width,height:height).clipped()
    }
}


/// The common imported sticker needs no SwiftUI snapshot. Keep the original
/// pixels, white edge and shadow together underneath its arrival transform.
/// All authored overrides outside this subset stay on PaperObjectArt.
struct NotebookCutoutStyle:Equatable {
    let rect:CGRect
    let edge:CGFloat
    let shadow:Bool

    static func supports(_ item:PersonalLayer)->Bool {
        item.isSticker && JournalPreparedLayerRun.artworkEligible(item) &&
        item.outlinePattern==nil && item.customEdge==nil && item.backing==nil &&
        item.raisedShadow != true && item.material?.active != true &&
        item.stickerFilter==nil && item.refinement==nil && item.templateStickerTrim==nil &&
        item.flippedX != true && item.flippedY != true && item.displayOpacity==1 &&
        (item.displayEdge == .original || item.displayEdge == .white)
    }
    init?(item:PersonalLayer,image:UIImage,stamp:CGSize) {
        guard Self.supports(item),image.imageOrientation == .up,image.cgImage != nil,
              stamp.width>0,stamp.height>0,stamp.width.isFinite,stamp.height.isFinite else{return nil}
        let inset:CGFloat=item.displayEdge == .original ? 0:item.displayEdgeWidth
        edge=inset
        shadow=item.displayShadow
        rect=StickerContourRequest.fittedRect(image:image,size:stamp,inset:inset)
    }
}

/// Fixed-size, noninteractive texture host. It owns no document state,
/// display link, decoding, gesture or layout work on the scrolling clock.
/// Separate layer transforms retain arrival -> authored rotation -> inertia.
@MainActor
struct NotebookPreparedTexture:UIViewRepresentable {
    let image:UIImage
    let stamp:CGSize
    let margin:CGFloat
    let angle:Double
    let driver:NotebookPagerLayerDriver
    let index:Int
    let weight:CGFloat
    let order:Int
    let reduced:Bool
    let phase:NotebookArrivalPresentation
    let track:NotebookArrivalTrack?
    var cutout:NotebookCutoutStyle?=nil

    func makeUIView(context:Context)->NotebookPreparedTextureView {NotebookPreparedTextureView()}
    func updateUIView(_ view:NotebookPreparedTextureView,context:Context) {
        view.configure(image:image,stamp:stamp,margin:margin,angle:angle,
                       driver:driver,index:index,weight:weight,order:order,reduced:reduced,phase:phase,track:track,cutout:cutout)
    }
    static func dismantleUIView(_ view:NotebookPreparedTextureView,coordinator:()) {view.detach()}
}

@MainActor
final class NotebookPreparedTextureView:UIView {
    private let inertiaLayer=CALayer()
    private let rotationLayer=CALayer()
    private let arrivalLayer=CALayer()
    private let pixels=CALayer()
    private var edgeLayer:CALayer?
    private var outlineTask:Task<Void,Never>?
    private var cutout:NotebookCutoutStyle?
    private weak var driver:NotebookPagerLayerDriver?
    private var stamp=CGSize.zero
    private var margin:CGFloat=0
    private var angle:Double=0
    private var lastImage:UIImage?
    private var lastPhase:NotebookArrivalPresentation?
    private var lastTrack:NotebookArrivalTrack?

    init() {
        super.init(frame:.zero)
        isUserInteractionEnabled=false;isAccessibilityElement=false
        backgroundColor = .clear;isOpaque=false;clipsToBounds=false
        [inertiaLayer,rotationLayer,arrivalLayer,pixels].forEach{$0.masksToBounds=false}
        layer.addSublayer(inertiaLayer)
        inertiaLayer.addSublayer(rotationLayer)
        rotationLayer.addSublayer(arrivalLayer)
        arrivalLayer.addSublayer(pixels)
        pixels.contentsGravity = .resize
        pixels.minificationFilter = .linear
        pixels.magnificationFilter = .linear
    }
    required init?(coder:NSCoder){fatalError("init(coder:) has not been implemented")}
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin();CATransaction.setDisableActions(true)
        inertiaLayer.bounds=CGRect(origin:.zero,size:bounds.size)
        inertiaLayer.position=CGPoint(x:bounds.midX,y:bounds.midY)
        rotationLayer.bounds=CGRect(origin:.zero,size:stamp)
        rotationLayer.position=CGPoint(x:bounds.width/2,y:bounds.height/2)
        rotationLayer.setAffineTransform(CGAffineTransform(rotationAngle:CGFloat(angle * .pi/180)))
        arrivalLayer.bounds=CGRect(origin:.zero,size:stamp)
        arrivalLayer.position=CGPoint(x:stamp.width/2,y:stamp.height/2)
        let rect=cutout?.rect ?? CGRect(x:-margin,y:-margin,width:stamp.width+2*margin,height:stamp.height+2*margin)
        pixels.frame=rect
        edgeLayer?.frame=arrivalLayer.bounds
        edgeLayer?.mask?.frame=arrivalLayer.bounds
        CATransaction.commit()
    }
    func configure(image:UIImage,stamp:CGSize,margin:CGFloat,angle:Double,driver:NotebookPagerLayerDriver,
                   index:Int,weight:CGFloat,order:Int,reduced:Bool,phase:NotebookArrivalPresentation,track:NotebookArrivalTrack?,cutout:NotebookCutoutStyle?=nil) {
        if self.cutout != cutout || (cutout != nil && (lastImage !== image || self.stamp != stamp)) {
            self.cutout=cutout
            updateOutline(image:image,stamp:stamp,style:cutout)
            setNeedsLayout()
        }
        if lastImage !== image {
            CATransaction.begin();CATransaction.setDisableActions(true)
            pixels.contents=image.cgImage
            pixels.contentsScale=max(1,image.scale)
            CATransaction.commit()
            lastImage=image
        }
        if self.stamp != stamp || self.margin != margin || self.angle != angle {
            self.stamp=stamp;self.margin=margin;self.angle=angle;setNeedsLayout()
        }
        if self.driver !== driver {self.driver?.remove(inertiaLayer);self.driver=driver}
        driver.register(inertiaLayer,index:index,weight:weight,order:order,reduced:reduced)
        let effective:NotebookArrivalPresentation=track==nil ? .complete:phase
        guard lastPhase != effective || lastTrack != track else{return}
        lastPhase=effective;lastTrack=track
        applyArrival(effective,track:track)
    }
    private func updateOutline(image:UIImage,stamp:CGSize,style:NotebookCutoutStyle?) {
        outlineTask?.cancel();outlineTask=nil
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        edgeLayer?.removeFromSuperlayer();edgeLayer=nil
        arrivalLayer.shadowOpacity=style?.shadow == true ? 0.15:0
        arrivalLayer.shadowOffset=CGSize(width:0,height:2)
        arrivalLayer.shadowRadius=1
        guard let style,style.edge>0 else{return}
        let request=StickerContourRequest(image:image,size:stamp,fitted:style.rect,radius:style.edge,path:false)
        let edge=CALayer(),mask=CALayer()
        edge.backgroundColor=UIColor.white.cgColor
        edge.mask=mask
        arrivalLayer.insertSublayer(edge,below:pixels)
        edgeLayer=edge
        if case .mask(let cached)?=StickerContourCache.shared.cachedPreview(request) {
            mask.contents=cached.cgImage
            return
        }
        outlineTask=Task { @MainActor [weak self] in
            guard case .mask(let output)?=await StickerContourCache.shared.preview(request),
                  !Task.isCancelled,self?.edgeLayer === edge else{return}
            CATransaction.begin();CATransaction.setDisableActions(true)
            mask.contents=output.cgImage
            CATransaction.commit()
        }
    }
    private func transform(_ track:NotebookArrivalTrack,progress:Double)->CATransform3D {
        let q=CGFloat(progress),scale=track.scale+(1-track.scale)*q
        return CATransform3DMakeAffineTransform(CGAffineTransform(translationX:0,y:track.lift*(1-q)).scaledBy(x:scale,y:scale))
    }
    private func applyArrival(_ phase:NotebookArrivalPresentation,track:NotebookArrivalTrack?) {
        arrivalLayer.removeAnimation(forKey:"notebook.arrival")
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer{CATransaction.commit()}
        guard let track else {arrivalLayer.opacity=1;arrivalLayer.transform=CATransform3DIdentity;return}
        switch phase {
        case .pending:
            arrivalLayer.opacity=Float(track.previewOpacity);arrivalLayer.transform=transform(track,progress:0)
        case .complete:
            arrivalLayer.opacity=1;arrivalLayer.transform=CATransform3DIdentity
        case .admitted(let epoch):
            let elapsed=max(0,ProcessInfo.processInfo.systemUptime-epoch)
            let q=track.progress(elapsed:elapsed)
            arrivalLayer.opacity=1;arrivalLayer.transform=CATransform3DIdentity
            guard elapsed<track.end else{return}
            let duration=max(0.001,track.end-max(track.delay,elapsed))
            let fade=CABasicAnimation(keyPath:"opacity")
            fade.fromValue=track.opacity(progress:q);fade.toValue=1;fade.duration=duration
            fade.timingFunction=CAMediaTimingFunction(name:.easeOut)
            let movement:CABasicAnimation
            if track.pop {
                let spring=CASpringAnimation(keyPath:"transform")
                let response=max(0.05,duration),frequency=2*Double.pi/response
                spring.mass=1;spring.stiffness=frequency*frequency
                spring.damping=2*0.68*frequency;spring.initialVelocity=0
                spring.duration=min(duration+0.25,spring.settlingDuration)
                movement=spring
            } else {
                movement=CABasicAnimation(keyPath:"transform")
                movement.duration=duration;movement.timingFunction=CAMediaTimingFunction(name:.easeOut)
            }
            movement.fromValue=NSValue(caTransform3D:transform(track,progress:q))
            movement.toValue=NSValue(caTransform3D:CATransform3DIdentity)
            // Freeze the final opacity/transform in the model layer. During
            // a delayed start the backwards fill holds only the initial pose.
            let group=CAAnimationGroup()
            group.animations=[fade,movement]
            group.duration=max(fade.duration,movement.duration)
            group.beginTime=arrivalLayer.convertTime(CACurrentMediaTime(),from:nil)+max(0,track.delay-elapsed)
            group.fillMode = .backwards
            arrivalLayer.add(group,forKey:"notebook.arrival")
        }
    }
    func detach() {
        outlineTask?.cancel();outlineTask=nil
        edgeLayer?.removeFromSuperlayer();edgeLayer=nil;cutout=nil
        lastPhase=nil;lastTrack=nil
        driver?.remove(inertiaLayer);driver=nil
        arrivalLayer.removeAllAnimations();pixels.contents=nil;lastImage=nil
    }
}
