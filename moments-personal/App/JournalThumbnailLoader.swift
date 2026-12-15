import SwiftUI
import UIKit
import ImageIO

enum JournalPreviewTier: Int, Hashable {
    case small = 160
    case medium = 512
    case detail = 1600
}

@MainActor
final class JournalThumbnailLoader {
    private let cache = NSCache<NSString, UIImage>()
    // Two serial lanes: speculative warming cannot queue ahead of a visible
    // cell. Same-asset requests still share a single decode across both lanes.
    private let queue:DispatchQueue
    private let prefetchQueue:DispatchQueue
    // One pending operation, claimable by either lane. Promotion of a queued
    // prefetch never starts a second decode, and cancellation releases a
    // waiting continuation even when its original lane has a backlog.
    private final class DecodeTicket: @unchecked Sendable {
        private let lock=NSLock()
        private var cancelled=false
        private var promoted=false
        private var pending:(@Sendable ()->Void)?
        var isCancelled: Bool { lock.lock(); defer {lock.unlock()}; return cancelled }
        func install(_ work:@escaping @Sendable ()->Void,initial:DispatchQueue,visible:DispatchQueue) {
            lock.lock()
            if cancelled {lock.unlock();work();return}
            pending=work
            let lane=promoted ? visible:initial
            lock.unlock()
            lane.async {self.run()}
        }
        func promote(to lane:DispatchQueue) {
            lock.lock()
            let enqueue = !promoted && pending != nil && !cancelled
            promoted=true
            lock.unlock()
            if enqueue {lane.async {self.run()}}
        }
        private func run() {
            lock.lock();let work=pending;pending=nil;lock.unlock()
            work?()
        }
        func cancel() {
            lock.lock();cancelled=true;let work=pending;pending=nil;lock.unlock()
            work?()
        }
    }
    private struct Request {
        let id: UUID
        let task: Task<UIImage?, Never>
        let ticket: DecodeTicket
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
            let id=UUID(), ticket=DecodeTicket(), lane=prefetch ? prefetchQueue:queue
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
    @ViewBuilder let content: (UIImage) -> Content
    @State private var loaded: UIImage?
    @State private var loadedKey: String?
    private var requestID: String { key + ":" + String(tier.rawValue) }

    var body: some View {
        Group {
            if let image = store.cachedThumbnail(key, tier: tier) ?? (loadedKey == requestID ? loaded : nil) {
                content(image)
            } else {
                Color.clear
                    .overlay {
                        if showProgress { ProgressView().controlSize(.mini).opacity(0.45) }
                    }
                    .accessibilityHidden(true)
            }
        }
        .task(id: requestID) {
            let request = requestID
            if loadedKey != request {loaded=nil;loadedKey=nil}
            let image = await store.thumbnail(key, tier: tier)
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
    @ViewBuilder let content: (UIImage?) -> Content
    @State private var loaded: UIImage?
    @State private var loadedKey: String?
    @State private var loadedAsset: String?

    private var requestID: String { key + ":" + String(tier.rawValue) }
    private var cachedImage: UIImage? {
        if tier == .detail {
            return store.cachedPaperImage(key) ?? store.cachedThumbnail(key, tier: .medium)
        }
        return store.cachedThumbnail(key, tier: tier) ?? store.cachedPaperImage(key)
    }

    var body: some View {
        let visible=cachedImage ?? (loadedAsset == key ? loaded:nil)
            ?? (loadedKey == requestID ? nil:store.cachedThumbnail(key,tier:.small))
        // A still-loading resource is transparent; an actual failed decode
        // may show the existing missing-media affordance. A tier change
        // keeps only the previous image of this exact asset, never another
        // photo that happened to occupy the same template slot.
        content(visible)
            .opacity(visible != nil || loadedKey == requestID ? 1:0)
            .task(id: requestID) {
                let requested=key,requestedID=requestID,requestedTier=tier
                if loadedAsset != requested {loaded=nil;loadedAsset=nil;loadedKey=nil}
                let image=await store.paperImage(requested,tier:requestedTier)
                guard !Task.isCancelled,requestedID==requestID else{return}
                if let image {loaded=image;loadedAsset=requested}
                loadedKey=requestedID
            }
    }
}
