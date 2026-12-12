import SwiftUI
import UIKit
import ImageIO

/// Ephemeral share appearance, deliberately independent of collection and page instances.
struct StickerShareStyle {
    var pattern: JournalStrokePattern? = nil // nil preserves approved legacy white contour
    var color: Color = .white
    var thickness: Double = 3
    var gap: Double = 0
    var background = Color(red: 223.0/255, green: 177.0/255, blue: 126.0/255)
    static var transparent: Self { Self(pattern: JournalStrokePattern.none) }
}

@MainActor
enum StickerShareExport {
    nonisolated static let targetWidth: CGFloat = 2160
    /// Decode directly from immutable media bytes, not PersonalStore's 1600px cache.
    /// ImageIO applies EXIF orientation and bounds allocation before decoding.
    static func decode(_ data: Data, maximum: Int = 4096) throws -> UIImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: maximum,
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw PersonalStorageError.invalid }
        return UIImage(cgImage: cg)
    }

    /// Single-sticker export never uses the card's 4096px preview tier.
    /// Reject oversized decoded sources explicitly rather than silently resizing.
    static func decodeOriginalPixels(_ data: Data) throws -> UIImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 24_000_000 / height else {
            throw PersonalStorageError.invalid
        }
        let image = try decode(data, maximum: max(width,height))
        guard let cg = image.cgImage,
              (cg.width == width && cg.height == height) || (cg.width == height && cg.height == width) else {
            throw PersonalStorageError.invalid
        }
        return image
    }

    static func singleStickerPNG(_ data: Data, style: StickerShareStyle) throws -> Data {
        if style.pattern == JournalStrokePattern.none { return try rawPNG(data) }
        return try styledPNG(image: decodeOriginalPixels(data), style: style)
    }

    static func rawPNG(_ data: Data) throws -> Data {
        // Generated stickers are PNG. Keep original bytes including actual alpha and dimensions.
        if data.starts(with: [137,80,78,71,13,10,26,10]),
           let source = CGImageSourceCreateWithData(data as CFData,nil),
           CGImageSourceGetCount(source) == 1,
           CGImageSourceGetStatus(source) == .statusComplete {
            // Preserve lossless pixel chunks and dimensions, not private
            // textual/EXIF chunks a user-supplied PNG may contain.
            return try WorkPackageCodec.canonicalEncodedPNG(data)
        }
        let image = try decodeOriginalPixels(data)
        guard let png = image.pngData() else { throw PersonalStorageError.invalid }
        return try WorkPackageCodec.canonicalEncodedPNG(png)
    }

    static func card(image: UIImage, original: UIImage?, caption: String,
                     framing: StickerSourceFraming, placement: StickerSharePlacement,
                     style: StickerShareStyle, pixelWidth: CGFloat = targetWidth) throws -> Data {
        let logicalWidth = StickerShareLayout.canvasWidth
        let renderer = ImageRenderer(content: StickerShareArtwork(image: image, original: original,
            caption: caption, framing: framing, width: logicalWidth, placement: placement, appearance: style))
        renderer.scale = pixelWidth / logicalWidth
        renderer.isOpaque = false
        guard let raster = renderer.uiImage else { throw PersonalStorageError.invalid }
        // Explicit nonopaque final surface and mask; do not depend on display background.
        let format = UIGraphicsImageRendererFormat()
        format.scale = raster.scale
        format.opaque = false
        let masked = UIGraphicsImageRenderer(size: raster.size, format: format).image { context in
            let rect = CGRect(origin: .zero, size: raster.size)
            let path = RoundedRectangle(cornerRadius: raster.size.width * StickerShareLayout.cornerRatio,
                                        style: .continuous).path(in: rect)
            context.cgContext.addPath(path.cgPath)
            context.cgContext.clip()
            raster.draw(in: rect)
        }
        guard let png = masked.pngData() else { throw PersonalStorageError.invalid }
        return try WorkPackageCodec.canonicalEncodedPNG(png)
    }

    static func styledPNG(image: UIImage, style: StickerShareStyle) throws -> Data {
        guard image.size.width > 0, image.size.height > 0 else { throw PersonalStorageError.invalid }
        // Normalize line widths to the same 320pt design scale as cards.
        let long = max(image.size.width, image.size.height)
        let scale = long / 320
        let art = CGSize(width: image.size.width / scale, height: image.size.height / scale)
        let pad = style.thickness + style.gap + 4
        let renderer = ImageRenderer(content:
            PersonalCutout(image: image, edge: .original, width: style.thickness,
                hasShadow: false, customTint: style.color, outlinePattern: style.pattern,
                outlineGap: style.gap)
            .frame(width: art.width, height: art.height)
            .padding(pad))
        renderer.scale = scale
        renderer.isOpaque = false
        guard let png = renderer.uiImage?.pngData() else { throw PersonalStorageError.invalid }
        return try WorkPackageCodec.canonicalEncodedPNG(png)
    }
}
