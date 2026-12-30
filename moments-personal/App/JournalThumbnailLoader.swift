import SwiftUI
import UIKit
import ImageIO

enum JournalPreviewTier: Int, Hashable {
    case small = 160
    case medium = 512
    case detail = 1600
}

/// Reader pixels follow the actual displayed footprint; dense overlapping
/// pages cannot admit an unbounded number of large source textures.
enum NotebookReaderImageBudget {
    static func pixelEdge(_ size:CGSize,unit:CGFloat,scale:CGFloat)->CGFloat {
        let edge=max(size.width,size.height)*unit*scale
        return edge.isFinite ? max(0,edge):0
    }
    static func tier(edge:CGFloat,detailAllowed:Bool)->JournalPreviewTier {
        if edge<=CGFloat(JournalPreviewTier.small.rawValue) {return .small}
        if detailAllowed && edge>CGFloat(JournalPreviewTier.medium.rawValue) {return .detail}
        return .medium
    }
    static func editorTier(_ item:PersonalLayer,unit:CGFloat,scale:CGFloat,cropping:Bool)->JournalPreviewTier {
        guard !cropping else{return .detail}
        // Size is based on the committed board, never the live gesture scale.
        // Crops and effects may require pixels outside the visible stamp.
        guard NotebookCutoutStyle.supports(item) else{return .medium}
        let edge=pixelEdge(item.logicalSize(),unit:unit,scale:scale)
        return edge>0 ? tier(edge:edge,detailAllowed:false):.medium
    }
    static func tiers(_ layers:[PersonalLayer],unit:CGFloat,scale:CGFloat,allowDetail:Bool)->[UUID:JournalPreviewTier] {
        let media=layers.filter(\.hasMedia)
        let candidates=media.map{($0.id,pixelEdge($0.logicalSize(),unit:unit,scale:scale))}
        let detailLimit=media.count>12 ? 2:4
        let detailIDs:Set<UUID>=allowDetail ? Set(candidates.filter{$0.1>CGFloat(JournalPreviewTier.medium.rawValue)}
            .sorted{$0.1>$1.1}.prefix(detailLimit).map{$0.0}):[]
        return Dictionary(candidates.map{($0.0,tier(edge:$0.1,detailAllowed:detailIDs.contains($0.0)))},
            uniquingKeysWith:{first,_ in first})
    }
}

@MainActor
final class JournalThumbnailLoader {
    private let cache = NSCache<NSString, UIImage>()
    // Two serial lanes: speculative warming cannot queue ahead of a visible
    // cell. Same-asset requests still share a single decode across both lanes.
    private let queue:DispatchQueue
    private let prefetchQueue:DispatchQueue
    private struct Request {
        let id: UUID
        let task: Task<UIImage?, Never>
        let ticket: JournalDecodeTicket
        var waiters: Set<UUID>
    }
    private var requests: [String: Request] = [:]
    private(set) var decodeCount = 0
    private var generation = 0

    init(visibleQueue:DispatchQueue=DispatchQueue(label:"moments.preview.decode",qos:.userInitiated),
         prefetchQueue:DispatchQueue=DispatchQueue(label:"moments.preview.prefetch",qos:.utility)) {
        self.queue=visibleQueue;self.prefetchQueue=prefetchQueue
        cache.countLimit = 180
        cache.totalCostLimit = 24 * 1024 * 1024
    }

    private func cacheKey(_ url: URL, _ tier: JournalPreviewTier) -> String {
        url.path + ":" + String(tier.rawValue)
    }

    func cached(_ url: URL, tier: JournalPreviewTier) -> UIImage? {
        cache.object(forKey: cacheKey(url, tier) as NSString)
    }

    func prime(_ image: UIImage, at url: URL, tier: JournalPreviewTier) {
        cache.setObject(image, forKey: cacheKey(url, tier) as NSString,
                        cost: image.cgImage.map { $0.bytesPerRow * $0.height } ?? 1)
    }

    func image(_ url: URL, tier: JournalPreviewTier, prefetch: Bool = false) async -> UIImage? {
        if Task.isCancelled { return nil }
        if let image = cached(url, tier: tier) { return image }
        let key=cacheKey(url,tier), version=generation, waiter=UUID()
        let request: Request
        if var existing=requests[key] {
            existing.waiters.insert(waiter)
            requests[key]=existing
            request=existing
            if !prefetch {existing.ticket.promote(to:queue)}
        } else {
            let id=UUID(), ticket=JournalDecodeTicket(), lane=prefetch ? prefetchQueue:queue
            let visibleLane=queue
            decodeCount += 1
            let task=Task<UIImage?,Never> {
                guard !Task.isCancelled else {return nil}
                let decoded:CGImage?=await withCheckedContinuation { continuation in
                    ticket.install({
                        guard !ticket.isCancelled else {continuation.resume(returning:nil);return}
                        let span=JournalTrace.begin("ThumbnailDecode")
                        defer {JournalTrace.end(span)}
                        let image=autoreleasepool {
                            guard let source=CGImageSourceCreateWithURL(url as CFURL,
                                [kCGImageSourceShouldCache:false] as CFDictionary) else {return nil as CGImage?}
                            return CGImageSourceCreateThumbnailAtIndex(source,0,[
                                kCGImageSourceCreateThumbnailFromImageAlways:true,
                                kCGImageSourceCreateThumbnailWithTransform:true,
                                kCGImageSourceThumbnailMaxPixelSize:tier.rawValue,
                                kCGImageSourceShouldCacheImmediately:true
                            ] as CFDictionary)
                        }
                        continuation.resume(returning:ticket.isCancelled ? nil:image)
                    },initial:lane,visible:visibleLane)
                }
                guard !Task.isCancelled,let decoded else{return nil}
                return UIImage(cgImage:decoded)
            }
            request=Request(id:id,task:task,ticket:ticket,waiters:[waiter])
            requests[key]=request
        }
        let requestID=request.id
        return await withTaskCancellationHandler {
            let image=await request.task.value
            guard version==generation else{return nil}
            if requests[key]?.id==requestID {
                requests[key]=nil
                if let image {prime(image,at:url,tier:tier)}
            }
            return Task.isCancelled ? nil:image
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelWaiter(key:key,requestID:requestID,waiter:waiter)
            }
        }
    }

    private func cancelWaiter(key:String,requestID:UUID,waiter:UUID) {
        guard var request=requests[key],request.id==requestID else{return}
        request.waiters.remove(waiter)
        if request.waiters.isEmpty {
            requests[key]=nil
            request.ticket.cancel()
            request.task.cancel()
        } else { requests[key]=request }
    }

    /// Drop resident cache entries without cancelling a visible decode.
    func releaseMemory() {cache.removeAllObjects()}

    func clear() {
        generation += 1
        for request in requests.values { request.ticket.cancel(); request.task.cancel() }
        requests.removeAll()
        cache.removeAllObjects()
    }
}

/// List cells load only the resolution they need. View task cancellation
/// prevents an old result from being installed into a reused cell. A decode
/// remains alive while at least one view or prefetch still needs it.
@MainActor
struct JournalThumbnail<Content: View>: View {
    let store: PersonalStore
    let key: String
    let tier: JournalPreviewTier
    var showProgress = true
    var useMediumFallback=false
    var speculative=false
    @ViewBuilder let content: (UIImage) -> Content
    @State private var loaded: UIImage?
    @State private var loadedKey: String?
    private var requestID: String { key + ":" + String(tier.rawValue) }

    var body: some View {
        Group {
            if let image = store.cachedThumbnail(key, tier: tier) ?? (loadedKey == requestID ? loaded : nil) ??
                (useMediumFallback && tier == .small ? store.cachedThumbnail(key,tier:.medium):nil) {
                content(image)
            } else {
                Color.clear
                    .overlay {
                        if showProgress { ProgressView().controlSize(.mini).opacity(0.45) }
                    }
                    .accessibilityHidden(true)
            }
        }
        .task(id: requestID+(speculative ? "|warm":"|visible")) {
            let request = requestID
            if loadedKey != request {loaded=nil;loadedKey=nil}
            let image = await store.thumbnail(key, tier: tier,prefetch:speculative)
            guard !Task.isCancelled, request == requestID else { return }
            loaded = image
            loadedKey = request
        }
    }
}


/// Each paper object owns its image load instead of forcing the root to
/// synchronously decode the complete page. A previously loaded medium tier
/// may be drawn immediately while full preview resolution is prepared.
@MainActor
struct JournalPaperMedia<Content: View>: View {
    let store: PersonalStore
    let key: String
    var tier: JournalPreviewTier = .detail
    var boundedPreview=false
    @ViewBuilder let content: (UIImage?) -> Content
    @State private var loaded: UIImage?
    @State private var loadedKey: String?
    @State private var loadedAsset: String?

    private var requestID: String { key + ":" + String(tier.rawValue) }
    private var cachedImage: UIImage? {
        if boundedPreview {
            return store.cachedThumbnail(key,tier:tier)
                ?? (tier == .detail ? store.cachedThumbnail(key,tier:.medium):nil)
                ?? (tier != .small ? store.cachedThumbnail(key,tier:.small):nil)
        }
        if tier == .detail {
            return store.cachedPaperImage(key) ?? store.cachedThumbnail(key, tier: .medium)
        }
        return store.cachedThumbnail(key,tier:tier)
            ?? (tier == .small ? store.cachedThumbnail(key,tier:.medium):nil)
            ?? store.cachedPaperImage(key)
    }

    var body: some View {
        let visible=cachedImage ?? (loadedAsset == key && (!boundedPreview || loadedKey == requestID) ? loaded:nil)
            ?? (loadedKey == requestID ? nil:store.cachedThumbnail(key,tier:.small))
        // A still-loading resource is transparent; an actual failed decode
        // may show the existing missing-media affordance. A tier change
        // keeps only the previous image of this exact asset, never another
        // photo that happened to occupy the same template slot.
        content(visible)
            .opacity(visible != nil || loadedKey == requestID ? 1:0)
            .task(id: requestID) {
                let requested=key,requestedID=requestID,requestedTier=tier
                if loadedAsset != requested || (boundedPreview && loadedKey != requestedID) {loaded=nil;loadedAsset=nil;loadedKey=nil}
                let image:UIImage?
                if boundedPreview {image=await store.thumbnail(requested,tier:requestedTier)}
                else {image=await store.paperImage(requested,tier:requestedTier)}
                guard !Task.isCancelled,requestedID==requestID else{return}
                if let image {loaded=image;loadedAsset=requested}
                loadedKey=requestedID
            }
            .onDisappear {
                if boundedPreview {loaded=nil;loadedAsset=nil;loadedKey=nil}
            }
    }
}
