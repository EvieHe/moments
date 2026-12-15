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
    private let queue = DispatchQueue(label: "moments.preview.decode", qos: .userInitiated)
    private struct Request {
        let id: UUID
        let task: Task<UIImage?, Never>
    }
    private var requests: [String: Request] = [:]
    private(set) var decodeCount = 0
    private var generation = 0

    init() {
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

    func image(_ url: URL, tier: JournalPreviewTier) async -> UIImage? {
        if Task.isCancelled { return nil }
        if let image = cached(url, tier: tier) { return image }
        let key = cacheKey(url, tier)
        if let request = requests[key] {
            let image = await request.task.value
            return Task.isCancelled ? nil : image
        }
        let version = generation, id = UUID(), queue = self.queue
        decodeCount += 1
        let task = Task<UIImage?, Never> {
            let decoded: CGImage? = await withCheckedContinuation { continuation in
                queue.async {
                    let span = JournalTrace.begin("ThumbnailDecode")
                    defer { JournalTrace.end(span) }
                    let image = autoreleasepool {
                        guard let source = CGImageSourceCreateWithURL(url as CFURL,
                            [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil as CGImage? }
                        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                            kCGImageSourceCreateThumbnailFromImageAlways: true,
                            kCGImageSourceCreateThumbnailWithTransform: true,
                            kCGImageSourceThumbnailMaxPixelSize: tier.rawValue,
                            kCGImageSourceShouldCacheImmediately: true
                        ] as CFDictionary)
                    }
                    continuation.resume(returning: image)
                }
            }
            guard !Task.isCancelled, let decoded else { return nil }
            return UIImage(cgImage: decoded)
        }
        requests[key] = Request(id: id, task: task)
        let image = await task.value
        if requests[key]?.id == id { requests[key] = nil }
        guard version == generation else { return nil }
        if let image {
            prime(image, at: url, tier: tier)
        }
        return Task.isCancelled ? nil : image
    }

    func clear() {
        generation += 1
        for request in requests.values { request.task.cancel() }
        requests.removeAll()
        cache.removeAllObjects()
    }
}

/// List cells load only the resolution they need. View task cancellation
/// prevents an old result from being installed into a reused cell; shared
/// decodes can finish warming the bounded cache.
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
            let image = await store.thumbnail(key, tier: tier)
            guard !Task.isCancelled else { return }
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
        // Reuse the just-confirmed template art until the editor-sized
        // image resolves. Never mask a real decode failure with a preview.
        let visible=cachedImage ?? (loadedAsset == key ? loaded:nil)
            ?? (loadedKey == requestID ? nil : store.cachedThumbnail(key,tier:.small))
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
                guard !Task.isCancelled else{return}
                if let image {loaded=image;loadedAsset=requested}
                loadedKey=requestedID
            }
    }
}
