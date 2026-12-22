import UIKit
import ImageIO

enum JournalStickerAlpha {
    /// Original media pixels, normalized to the same upright orientation as
    /// the existing ImageIO preview/export pipeline. Bound full decode.
    nonisolated static func uprightImage(_ url:URL) throws -> CGImage {
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil) else{throw PersonalStorageError.invalid}
        return try uprightImage(source)
    }

    private nonisolated static func uprightImage(_ source:CGImageSource) throws -> CGImage {
        guard let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let w=(props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h=(props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              w>0,h>0,w<=8192,h<=8192,w*h<=32_000_000 else { throw PersonalStorageError.invalid }
        let orientation=(props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if orientation==1,let image=CGImageSourceCreateImageAtIndex(source,0,nil) { return image }
        guard let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
            kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:max(w,h),
            kCGImageSourceShouldCacheImmediately:true
        ] as CFDictionary),image.width*image.height==w*h else { throw PersonalStorageError.invalid }
        return image
    }

    nonisolated static func analyze(_ url:URL) throws -> KitStickerVisibleGeometry {
        try analyzeImage(uprightImage(url))
    }

    nonisolated static func analyzeCutout(_ data:Data) throws -> KitStickerVisibleGeometry {
        guard let source=CGImageSourceCreateWithData(data as CFData,nil) else{throw PersonalStorageError.invalid}
        return try analyzeImage(uprightImage(source))
    }

    nonisolated static func analyzeImage(_ image:CGImage) throws -> KitStickerVisibleGeometry {
        let w=image.width,h=image.height
        guard w>0,h>0,w<=8192,h<=8192,w*h<=32_000_000 else { throw PersonalStorageError.invalid }
        // The iOS CGContext initializer requires a nonoptional color space.
        // Explicit RGBA byte order also makes alpha extraction independent of
        // the source format (indexed PNG, gray, RGB or premultiplied RGBA).
        // One sticker at a time; reuse the RGBA allocation in place for alpha.
        var pixels=[UInt8](repeating:0,count:w*h*4)
        let drew=pixels.withUnsafeMutableBytes { bytes -> Bool in
            let flags=CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
            guard let context=CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,
                    bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:flags) else { return false }
            context.setBlendMode(.copy)
            context.interpolationQuality = .none
            context.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
            context.flush()
            return true
        }
        guard drew else { throw PersonalStorageError.invalid }
        return try pixels.withUnsafeMutableBufferPointer { bytes in
            guard let base=bytes.baseAddress else { throw PersonalStorageError.invalid }
            // The write index is always earlier than the next read index.
            for index in 0..<(w*h) { base[index]=base[index*4+3] }
            let alpha=UnsafeBufferPointer(start:base,count:w*h)
            return try KitAlphaBounds.analyze(alpha,width:w,height:h)
        }
    }

    /// Display uses a derived crop of the current preview tier, never mutates
    /// its cache entry. All callers share the persisted normalized rectangle.
    static func crop(_ image:UIImage,trim:TemplateStickerTrim?) -> UIImage? {
        guard let trim else { return image }
        guard trim.valid,image.imageOrientation == .up,let source=image.cgImage,
              let part=source.cropping(to:trim.pixelRect(width:source.width,height:source.height)) else { return nil }
        return UIImage(cgImage:part,scale:image.scale,orientation:.up)
    }

    /// Export crops *before* resampling, so transparent padding does not
    /// consume the available resolution budget. Original file stays intact.
    static func exportImage(_ url:URL,trim:TemplateStickerTrim,maximum:Int) throws -> UIImage {
        guard trim.valid,maximum>0 else { throw PersonalStorageError.invalid }
        let image=try uprightImage(url)
        guard let part=image.cropping(to:trim.pixelRect(width:image.width,height:image.height)) else { throw PersonalStorageError.invalid }
        let scale=min(1,CGFloat(maximum)/CGFloat(max(part.width,part.height)))
        let original=UIImage(cgImage:part)
        if scale==1 { return original }
        let size=CGSize(width:max(1,Int((CGFloat(part.width)*scale).rounded())),
                        height:max(1,Int((CGFloat(part.height)*scale).rounded())))
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        return UIGraphicsImageRenderer(size:size,format:format).image { _ in
            original.draw(in:CGRect(origin:.zero,size:size))
        }
    }
}
