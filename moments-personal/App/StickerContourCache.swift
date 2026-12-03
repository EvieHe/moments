import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// Rasterized padded alpha dilation. A single mask draw replaces repeated
/// ring sampling in the hot rendering path. Original color stays separate.
/// Source identity is safe because entries retain the source image.
@MainActor
final class StickerContourCache {
    static let shared = StickerContourCache()
    private final class Entry {
        let source: UIImage
        let image: UIImage
        init(source: UIImage, image: UIImage) { self.source = source; self.image = image }
    }
    private let cache = NSCache<NSString, Entry>()
    private let context = CIContext(options: [.cacheIntermediates: false])
    private(set) var renderCount = 0

    init() {
        cache.countLimit = 128
        cache.totalCostLimit = 24 * 1024 * 1024
    }

    func mask(image: UIImage, size: CGSize, fitted: CGRect, radius: CGFloat) -> UIImage? {
        guard let cg = image.cgImage, size.width > 0, size.height > 0,
              size.width.isFinite, size.height.isFinite, radius.isFinite, radius > 0,
              fitted.width > 0, fitted.height > 0 else { return nil }
        // 2 pixels/point for small/medium art; cap large paper/export masks.
        let scale = min(2, 1024 / max(size.width, size.height))
        let width = max(1, Int((size.width * scale).rounded(.up)))
        let height = max(1, Int((size.height * scale).rounded(.up)))
        let x = fitted.minX * scale, y = (size.height - fitted.maxY) * scale
        let w = fitted.width * scale, h = fitted.height * scale
        let r = radius * scale
        let key = "\(ObjectIdentifier(image))-\(width)-\(height)-\(x)-\(y)-\(w)-\(h)-\(r)" as NSString
        if let entry = cache.object(forKey: key), entry.source === image { return entry.image }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let art = CIImage(cgImage: cg)
            .transformed(by: CGAffineTransform(scaleX: w / CGFloat(cg.width), y: h / CGFloat(cg.height)))
            .transformed(by: CGAffineTransform(translationX: x, y: y))
        let padded = art.composited(over: CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: bounds))
            .cropped(to: bounds)
        let filter = CIFilter.morphologyMaximum()
        filter.inputImage = padded
        filter.radius = Float(r)
        guard let output = filter.outputImage,
              let result = context.createCGImage(output, from: bounds) else { return nil }
        let mask = UIImage(cgImage: result)
        renderCount += 1
        cache.setObject(Entry(source: image, image: mask), forKey: key,
                        cost: result.bytesPerRow * result.height + cg.bytesPerRow * cg.height)
        return mask
    }

    func clear() { cache.removeAllObjects() }
}
