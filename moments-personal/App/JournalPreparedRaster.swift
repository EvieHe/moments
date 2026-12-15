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

@MainActor
private final class JournalPreparedRasterCache {
    static let shared=JournalPreparedRasterCache()
    private final class Entry:NSObject {
        let signature:JournalRasterSignature
        let image:UIImage
        init(signature:JournalRasterSignature,image:UIImage){self.signature=signature;self.image=image}
    }
    private let cache=NSCache<NSString,Entry>()
    private var lastAdmission:TimeInterval = -.infinity
    private init(){cache.totalCostLimit=32*1024*1024;cache.countLimit=32}
    func image(_ request:JournalRasterRequest)->UIImage? {
        guard let entry=cache.object(forKey:request.key as NSString),entry.signature==request.signature else{return nil}
        return entry.image
    }
    func put(_ image:UIImage,request:JournalRasterRequest){
        guard let cg=image.cgImage else{return}
        cache.setObject(Entry(signature:request.signature,image:image),forKey:request.key as NSString,cost:cg.bytesPerRow*cg.height)
    }
    func clear(){cache.removeAllObjects()}
    func reserve()->Bool {
        let now=ProcessInfo.processInfo.systemUptime
        guard now-lastAdmission>=0.10 else{return false}
        lastAdmission=now;return true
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
        let key="\(ObjectIdentifier(store))|\(store.previewCacheEpoch)|\(identity)|\(size.width)|\(size.height)|\(displayScale)|\(colorScheme)|\(dynamicType)|\(locale.identifier)"
        return JournalRasterRequest(key:key,signature:signature)
    }
    static func fitsBudget(size:CGSize,scale:CGFloat)->Bool {
        let w=size.width*scale,h=size.height*scale
        return w.isFinite && h.isFinite && w>0 && h>0 && max(w,h)<=1600 && w*h<=1_600_000
    }
    var body:some View {
        let request=self.request
        Group {
            if !suspended,let image=JournalPreparedRasterCache.shared.image(request) {
                // Reading the state token makes the completed raster visible
                // without retaining an extra unbounded bitmap per mounted view.
                let _=resolvedRequest
                Image(uiImage:image).resizable().interpolation(.high).frame(width:size.width,height:size.height)
                    .allowsHitTesting(false).accessibilityHidden(true)
            } else {fallback()}
        }
        .task(id:JournalRasterTaskID(request:request,enabled:!suspended && scenePhase == .active)) {
            guard !suspended,scenePhase == .active,Self.fitsBudget(size:size,scale:displayScale) else{return}
            if let image=JournalPreparedRasterCache.shared.image(request) {resolvedRequest=request;return}
            let epoch=store.previewCacheEpoch
            do {
                try await Task.sleep(for:.milliseconds(250))
                while !canPrepare() {try await Task.sleep(for:.milliseconds(100))}
                try Task.checkCancellation()
            } catch{return}
            var loaded:[String:UIImage]=[:]
            let tiers=Dictionary(inputs.map{($0.key,$0.tier)},uniquingKeysWith:{ $0.rawValue >= $1.rawValue ? $0:$1 })
            for (asset,tier) in tiers {
                guard !Task.isCancelled,let image=await store.thumbnail(asset,tier:tier,prefetch:true) else{return}
                loaded[asset]=image
            }
            // One-shot main-actor rendering only during an idle window.
            do {
                while !canPrepare() || !JournalPreparedRasterCache.shared.reserve() {
                    try await Task.sleep(for:.milliseconds(100))
                }
                try Task.checkCancellation()
            } catch {return}
            guard epoch==store.previewCacheEpoch,!Task.isCancelled else{return}
            let span=JournalTrace.begin("PreparedPaperRaster")
            defer {JournalTrace.end(span)}
            let renderer=ImageRenderer(content:snapshot(loaded)
                .frame(width:size.width,height:size.height)
                .environment(\.colorScheme,colorScheme).environment(\.dynamicTypeSize,dynamicType).environment(\.locale,locale))
            renderer.scale=displayScale
            renderer.proposedSize=ProposedViewSize(size)
            guard let image=renderer.uiImage,!Task.isCancelled,epoch==store.previewCacheEpoch else{return}
            JournalPreparedRasterCache.shared.put(image,request:request)
            resolvedRequest=request
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)){_ in
            JournalPreparedRasterCache.shared.clear();suspended=true;resolvedRequest=nil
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
