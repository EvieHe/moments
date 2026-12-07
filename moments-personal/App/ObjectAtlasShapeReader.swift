import UIKit
import ImageIO

/// Original media is the authority; ImageIO applies EXIF orientation before
/// sampling, without decoding full-resolution photo-sized buffers.
enum ObjectAtlasShapeReader {
    static func read(_ data: Data) -> ObjectAtlasShape? {
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                  kCGImageSourceCreateThumbnailFromImageAlways:true,
                  kCGImageSourceCreateThumbnailWithTransform:true,
                  kCGImageSourceThumbnailMaxPixelSize:128,
                  kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary) else { return nil }
        let side=ObjectAtlasShape.side
        var pixels=[UInt8](repeating:0,count:side*side*4)
        let ok=pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context=CGContext(data:buffer.baseAddress,width:side,height:side,
                bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpaceCreateDeviceRGB(),
                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image,in:CGRect(x:0,y:0,width:side,height:side))
            return true
        }
        guard ok else { return nil }
        var occupied=[Bool](), alphaTotal=0.0, luminanceTotal=0.0
        for i in stride(from:0,to:pixels.count,by:4) {
            let alpha=Double(pixels[i+3])/255
            occupied.append(pixels[i+3]>=8)
            alphaTotal += alpha
            luminanceTotal += (0.2126*Double(pixels[i])+0.7152*Double(pixels[i+1])+0.0722*Double(pixels[i+2]))/255
        }
        let darkness=CGFloat(min(1,max(0,1-luminanceTotal/max(alphaTotal,0.00001))))
        let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any]
        let width=(properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let height=(properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        let major=max(width,height)
        let shape=ObjectAtlasShape(occupied:occupied,darkness:darkness,sourceLongEdge:major>0 ? CGFloat(major) : nil)
        return shape.valid ? shape : nil
    }
}
