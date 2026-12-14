import UIKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// J0: analysis is performed on a serial background queue. ImageIO normalizes
// orientation and bounds decoded dimensions before Vision. No cloud service.
enum JournalLiftError: LocalizedError {
    case invalidPhoto, noSubjects, invalidMask
    var errorDescription: String? {
        switch self {
        case .invalidPhoto: return "无法读取照片，或照片超过实验大小限制。"
        case .noSubjects: return "未找到可分离的主体。"
        case .invalidMask: return "当前设备返回了无法读取的主体蒙版。"
        }
    }
}

struct JournalLiftResult {
    let source: CGImage
    let maskWidth: Int
    let maskHeight: Int
    let labels: [UInt8]
    let cutouts: [Int: CGImage]
    let bounds: [Int: CGRect]
    let elapsed: TimeInterval
    var totalSubjects: Int? = nil

    func positionInCutout(_ subject: Int, at point: CGPoint) -> CGPoint {
        guard let rect = bounds[subject], !rect.isEmpty else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: min(1, max(0, (point.x - rect.minX) / rect.width)),
                       y: min(1, max(0, (point.y - rect.minY) / rect.height)))
    }

    // Top-left normalized coordinates; 0 is background.
    func subject(x: CGFloat, y: CGFloat) -> Int? {
        guard x >= 0, x < 1, y >= 0, y < 1 else { return nil }
        let column = min(maskWidth - 1, Int(x * CGFloat(maskWidth)))
        let row = min(maskHeight - 1, Int(y * CGFloat(maskHeight)))
        let index = Int(labels[row * maskWidth + column])
        return index > 0 && cutouts[index] != nil ? index : nil
    }
}

final class JournalSubjectLiftService {
    private let queue = DispatchQueue(label: "moments.journal.subject-lift", qos: .userInitiated)

    func analyze(_ data: Data, completion: @escaping (Result<JournalLiftResult, Error>) -> Void) {
        queue.async {
            let result = Result { try autoreleasepool { try Self.perform(data) } }
            DispatchQueue.main.async { completion(result) }
        }
    }

    static func stickerSizeProperties(_ edge:Double?) -> CFDictionary? {
        guard let edge,edge.isFinite,(0.5...108.8).contains(edge) else{return nil}
        return [kCGImagePropertyPNGDictionary:["Description":"MomentsStickerEdgeV1:\(edge)"]] as CFDictionary
    }

    static func encodePNG(_ image:CGImage,sourceBaseEdge:Double?=nil)throws->Data {
        let output=NSMutableData()
        guard let destination=CGImageDestinationCreateWithData(output,UTType.png.identifier as CFString,1,nil) else {
            throw JournalLiftError.invalidPhoto
        }
        CGImageDestinationAddImage(destination,image,stickerSizeProperties(sourceBaseEdge))
        guard CGImageDestinationFinalize(destination) else {throw JournalLiftError.invalidPhoto}
        return output as Data
    }

    static func decodeCutout(_ url:URL)throws->CGImage {
        let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
        guard attrs.isRegularFile==true,attrs.isSymbolicLink != true,
              let size=attrs.fileSize,(1...40_000_000).contains(size) else{throw JournalLiftError.invalidPhoto}
        let data=try Data(contentsOf:url,options:.mappedIfSafe)
        guard let source=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source)==1,CGImageSourceGetStatus(source) == .statusComplete,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width=(properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height=(properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
              (1...8192).contains(width),(1...8192).contains(height),width<=32_000_000/height,
              let image=CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
        else{throw JournalLiftError.invalidPhoto}
        return image
    }

    static func previewCutouts(_ urls:[URL],maximumPixelSize:Int=512)throws->[CGImage] {
        guard urls.count<=36,(128...1024).contains(maximumPixelSize) else{throw JournalLiftError.invalidMask}
        var output:[CGImage]=[];output.reserveCapacity(urls.count)
        for url in urls {
            try Task.checkCancellation()
            let attrs=try url.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
            guard attrs.isRegularFile==true,attrs.isSymbolicLink != true,
                  let size=attrs.fileSize,(1...40_000_000).contains(size) else{throw JournalLiftError.invalidPhoto}
            let data=try Data(contentsOf:url,options:.mappedIfSafe)
            guard let source=CGImageSourceCreateWithData(data as CFData,nil),
                  CGImageSourceGetCount(source)==1,CGImageSourceGetStatus(source) == .statusComplete,
                  let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
                  let width=(properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
                  let height=(properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue,
                  (1...8192).contains(width),(1...8192).contains(height),width<=32_000_000/height,
                  let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                    kCGImageSourceCreateThumbnailFromImageAlways:true,
                    kCGImageSourceCreateThumbnailWithTransform:true,
                    kCGImageSourceThumbnailMaxPixelSize:maximumPixelSize,
                    kCGImageSourceShouldCacheImmediately:true
                  ] as CFDictionary) else{throw JournalLiftError.invalidPhoto}
            output.append(image)
        }
        return output
    }

    static func renderAnimationFrames(_ samples:[(bounds:CGRect,cutout:Data)],union:CGRect,size:CGSize,sourceBaseEdge:Double?=nil)throws->[Data] {
        guard !samples.isEmpty,!union.isNull,!union.isEmpty,union.width>0,union.height>0 else {
            throw JournalLiftError.invalidMask
        }
        let width=Int(ceil(size.width)),height=Int(ceil(size.height))
        guard (1...640).contains(width),(1...640).contains(height) else {throw JournalLiftError.invalidMask}
        var frames:[Data]=[],total=0
        for sample in samples {
            try Task.checkCancellation()
            guard let source=CGImageSourceCreateWithData(sample.cutout as CFData,nil),
                  CGImageSourceGetCount(source)==1,
                  let image=CGImageSourceCreateImageAtIndex(source,0,nil),
                  let context=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
                      space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {
                throw JournalLiftError.invalidMask
            }
            context.clear(CGRect(x:0,y:0,width:width,height:height))
            context.interpolationQuality = .high
            let box=sample.bounds
            // Vision measures bounds from the top; the bitmap context draws
            // from the bottom. Convert the rectangle, not the image's pixels.
            let target=CGRect(x:(box.minX-union.minX)/union.width*size.width,
                y:CGFloat(height)-(box.maxY-union.minY)/union.height*size.height,
                width:box.width/union.width*size.width,height:box.height/union.height*size.height)
            context.draw(image,in:target)
            guard let rendered=context.makeImage() else {throw JournalLiftError.invalidMask}
            let data=try encodePNG(rendered,sourceBaseEdge:sourceBaseEdge)
            total+=data.count;guard total<=24_000_000 else {throw JournalLiftError.invalidMask}
            frames.append(data)
        }
        return frames
    }

    private static func perform(_ data: Data) throws -> JournalLiftResult {
        let span = JournalTrace.begin("VisionSubjectAnalysis")
        defer { JournalTrace.end(span) }
        let start = ProcessInfo.processInfo.systemUptime
        guard data.count <= 40_000_000, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw JournalLiftError.invalidPhoto }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
            throw JournalLiftError.noSubjects
        }
        let mask = observation.instanceMask
        let width = CVPixelBufferGetWidth(mask), height = CVPixelBufferGetHeight(mask)
        guard width > 0, height > 0, width <= 4096, height <= 4096,
              CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(mask, .readOnly) == kCVReturnSuccess else {
            throw JournalLiftError.invalidMask
        }
        let labels: [UInt8]
        do {
            defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
            guard let address = CVPixelBufferGetBaseAddress(mask) else { throw JournalLiftError.invalidMask }
            let stride = CVPixelBufferGetBytesPerRow(mask)
            guard stride >= width else { throw JournalLiftError.invalidMask }
            var copy = [UInt8]()
            copy.reserveCapacity(width * height)
            for row in 0..<height {
                let bytes = address.advanced(by: row * stride).assumingMemoryBound(to: UInt8.self)
                copy.append(contentsOf: UnsafeBufferPointer(start: bytes, count: width))
            }
            labels = copy
        }
        var bounds: [Int: CGRect] = [:]
        var foregroundPixels: [Int:Int] = [:]
        for (offset, label) in labels.enumerated() where label != 0 {
            let pixel = CGRect(x: offset % width, y: offset / width, width: 1, height: 1)
            let index = Int(label)
            bounds[index] = bounds[index]?.union(pixel) ?? pixel
            foregroundPixels[index,default:0] += 1
        }
        for (index, rect) in bounds {
            bounds[index] = CGRect(x: rect.minX / CGFloat(width), y: rect.minY / CGFloat(height),
                                   width: rect.width / CGFloat(width), height: rect.height / CGFloat(height))
        }
        let context = CIContext(options: [.cacheIntermediates: false])
        var cutouts: [Int: CGImage] = [:]
        // Bounded experiment: pre-render up to eight subjects so lifting
        // does not require another Vision call during the active touch.
        let separateInstances=observation.allInstances.filter { index in
            Self.isSeparatedSubject(pixelCount:foregroundPixels[index,default:0],totalPixels:labels.count)
        }
        for index in separateInstances.prefix(8) {
            try autoreleasepool {
                let buffer = try observation.generateMaskedImage(ofInstances: IndexSet(integer: index),
                    from: handler, croppedToInstancesExtent: true)
                var cutout = CIImage(cvPixelBuffer: buffer)
                let extent = cutout.extent
                guard !extent.isEmpty, !extent.isInfinite else { return }
                let scale = min(1, 1024 / max(extent.width, extent.height))
                cutout = cutout.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                if let rendered = context.createCGImage(cutout, from: cutout.extent.integral,
                    format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()) {
                    cutouts[index] = rendered
                }
            }
        }
        guard !cutouts.isEmpty else { throw JournalLiftError.noSubjects }
        return JournalLiftResult(source: image, maskWidth: width, maskHeight: height,
            labels: labels, cutouts: cutouts, bounds: bounds, elapsed: ProcessInfo.processInfo.systemUptime - start,
            totalSubjects: observation.allInstances.count)
    }
}

 
// Disk-backed batch results: the interactive eight-subject cache stays small.
struct JournalBatchSource: Sendable {
    let original: URL
    let cutouts: [URL]
    var metadata: DailyPhotoMetadata? = nil
    var sourceBounds: [CGRect] = []
    var photoIndex: Int? = nil

    /// Keep cutout URLs and their geometric metadata in exactly the same order.
    func selectingSubjects(_ indices:Set<Int>)->Self? {
        let kept=cutouts.indices.filter{indices.contains($0)}
        guard !kept.isEmpty else{return nil}
        var result=Self(original:original,cutouts:kept.map{cutouts[$0]})
        result.metadata=metadata;result.photoIndex=photoIndex
        if sourceBounds.count==cutouts.count {result.sourceBounds=kept.map{sourceBounds[$0]}}
        return result
    }
}

extension JournalSubjectLiftService {
    static func extractAll(_ data: Data, into directory: URL, filterFragments:Bool=false) async throws -> JournalBatchSource? {
        let worker = Task.detached(priority: .userInitiated) {
            try Self.renderAll(data, into: directory,filterFragments:filterFragments)
        }
        return try await withTaskCancellationHandler(operation: {
            try await worker.value
        }, onCancel: { worker.cancel() })
    }

    /// Top-left normalized mask coordinates, the same convention as the
    /// interactive lift. Failure only disables the decorative flight.
    static func isReliableDailySubject(pixelCount:Int,totalPixels:Int)->Bool {
        guard totalPixels>0,pixelCount<=totalPixels else {return false}
        // Conservative initial noise floor. Do not filter a subject merely
        // because it has a thin bounding box; count actual foreground pixels.
        return pixelCount>=max(4,Int(ceil(Double(totalPixels)*0.0005)))
    }

    /// Vision can label an entire photo as one instance. Require meaningful
    /// background removal in source-mask coordinates, before cropping to the subject.
    static func isSeparatedSubject(pixelCount:Int,totalPixels:Int)->Bool {
        guard totalPixels>0,pixelCount>0,pixelCount<totalPixels else{return false}
        let minimumBackground=max(1,Int(ceil(Double(totalPixels)*0.01)))
        return totalPixels-pixelCount>=minimumBackground
    }

    private struct InstanceGeometry {
        let bounds:CGRect
        let pixels:Int
        let total:Int
    }
    private static func normalizedInstanceBounds(_ mask:CVPixelBuffer)->[Int:InstanceGeometry] {
        let width=CVPixelBufferGetWidth(mask),height=CVPixelBufferGetHeight(mask)
        guard width>0,height>0,width<=4096,height<=4096,
              CVPixelBufferGetPixelFormatType(mask)==kCVPixelFormatType_OneComponent8,
              CVPixelBufferLockBaseAddress(mask,.readOnly)==kCVReturnSuccess else {return [:]}
        defer {CVPixelBufferUnlockBaseAddress(mask,.readOnly)}
        guard let base=CVPixelBufferGetBaseAddress(mask) else {return [:]}
        let stride=CVPixelBufferGetBytesPerRow(mask)
        guard stride>=width else {return [:]}
        struct Bounds {var left:Int;var top:Int;var right:Int;var bottom:Int;var count:Int}
        var bounds:[Int:Bounds]=[:]
        for row in 0..<height {
            let bytes=base.advanced(by:row*stride).assumingMemoryBound(to:UInt8.self)
            for col in 0..<width {
                let id=Int(bytes[col]);guard id>0 else {continue}
                if var b=bounds[id] {
                    b.left=min(b.left,col);b.top=min(b.top,row);b.right=max(b.right,col);b.bottom=max(b.bottom,row)
                    b.count+=1;bounds[id]=b
                } else {bounds[id]=Bounds(left:col,top:row,right:col,bottom:row,count:1)}
            }
        }
        return bounds.mapValues {b in InstanceGeometry(bounds:CGRect(x:CGFloat(b.left)/CGFloat(width),y:CGFloat(b.top)/CGFloat(height),
            width:CGFloat(b.right-b.left+1)/CGFloat(width),height:CGFloat(b.bottom-b.top+1)/CGFloat(height)),
            pixels:b.count,total:width*height)}
    }

    private static func renderAll(_ data: Data, into directory: URL,filterFragments:Bool) throws -> JournalBatchSource? {
        try Task.checkCancellation()
        guard data.count <= 40_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1600
              ] as CFDictionary) else { throw JournalLiftError.invalidPhoto }
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        try handler.perform([request])
        try Task.checkCancellation()
        guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let original = directory.appendingPathComponent("original")
        try data.write(to: original, options: .atomic)
        let context = CIContext(options: [.cacheIntermediates: false])
        var urls: [URL] = []
        let instanceBounds=normalizedInstanceBounds(observation.instanceMask)
        var sourceBounds:[CGRect]=[]
        for index in observation.allInstances {
            try Task.checkCancellation()
            guard let geometry=instanceBounds[index],
                  Self.isSeparatedSubject(pixelCount:geometry.pixels,totalPixels:geometry.total),
                  !filterFragments || Self.isReliableDailySubject(pixelCount:geometry.pixels,totalPixels:geometry.total)
            else{continue}
            let url = directory.appendingPathComponent("subject-\(index).png")
            try autoreleasepool {
                let buffer = try observation.generateMaskedImage(ofInstances: IndexSet(integer: index),
                    from: handler, croppedToInstancesExtent: true)
                var cutout = CIImage(cvPixelBuffer: buffer)
                let extent = cutout.extent
                guard !extent.isEmpty, !extent.isInfinite, extent.width > 0, extent.height > 0 else {
                    throw JournalLiftError.invalidMask
                }
                let scale = min(1, 1024 / max(extent.width, extent.height))
                cutout = cutout.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                guard let rendered = context.createCGImage(cutout, from: cutout.extent.integral,
                        format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB()),
                      let encoder = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
                else { throw JournalLiftError.invalidMask }
                let sourceEdge=Double(max(image.width,image.height))
                let edge=JournalFreeStickerImport.baseEdge(subjectPixels:Double(max(extent.width,extent.height)),sourcePixels:sourceEdge)
                CGImageDestinationAddImage(encoder, rendered, stickerSizeProperties(edge))
                guard CGImageDestinationFinalize(encoder) else { throw JournalLiftError.invalidMask }
            }
            urls.append(url)
            sourceBounds.append(geometry.bounds)
        }
        try Task.checkCancellation()
        return urls.isEmpty ? nil:JournalBatchSource(original:original,cutouts:urls,sourceBounds:sourceBounds)
    }
}


/// Explicit user-drawn subject contour, using the same top-left normalized
/// source coordinates as Vision. No automatic full-photo fallback.
enum JournalManualContour {
    static func bounds(_ points:[CGPoint])->CGRect? {
        guard (3...1024).contains(points.count),points.allSatisfy({
            $0.x.isFinite && $0.y.isFinite && (0...1).contains($0.x) && (0...1).contains($0.y)
        }),let first=points.first else {return nil}
        var left=first.x,right=first.x,top=first.y,bottom=first.y
        var signedArea:CGFloat=0
        for i in points.indices {
            let p=points[i],q=points[(i+1)%points.count]
            left=min(left,p.x);right=max(right,p.x);top=min(top,p.y);bottom=max(bottom,p.y)
            signedArea += p.x*q.y-q.x*p.y
        }
        let area=abs(signedArea)/2
        let rect=CGRect(x:left,y:top,width:right-left,height:bottom-top)
        guard area>=0.001,area<0.92,rect.width>=0.02,rect.height>=0.02,
              !(rect.width>=0.98 && rect.height>=0.98) else {return nil}
        return rect
    }
}

extension JournalSubjectLiftService {
    static func extractManual(_ data:Data,points:[CGPoint],into directory:URL) async throws -> JournalBatchSource {
        let worker=Task.detached(priority:.userInitiated) {
            try Task.checkCancellation()
            guard let bounds=JournalManualContour.bounds(points),data.count<=40_000_000,
                  let source=CGImageSourceCreateWithData(data as CFData,nil),
                  let image=CGImageSourceCreateThumbnailAtIndex(source,0,[
                    kCGImageSourceCreateThumbnailFromImageAlways:true,
                    kCGImageSourceCreateThumbnailWithTransform:true,
                    kCGImageSourceThumbnailMaxPixelSize:1600
                  ] as CFDictionary) else {throw JournalLiftError.invalidMask}
            let width=CGFloat(image.width),height=CGFloat(image.height)
            // Avoid expanding an exact pixel edge because of normalized
            // floating-point round-off (e.g. 0.8 * 100).
            let left=floor(bounds.minX*width+0.000001),top=floor(bounds.minY*height+0.000001)
            let right=min(width,ceil(bounds.maxX*width-0.000001)),bottom=min(height,ceil(bounds.maxY*height-0.000001))
            let crop=CGRect(x:left,y:top,width:max(1,right-left),height:max(1,bottom-top))
            let scale=min(1,1024/max(crop.width,crop.height))
            let size=CGSize(width:max(1,ceil(crop.width*scale)),height:max(1,ceil(crop.height*scale)))
            let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
            let output=UIGraphicsImageRenderer(size:size,format:format).image {context in
                let path=CGMutablePath()
                for (index,point) in points.enumerated() {
                    let p=CGPoint(x:(point.x*width-crop.minX)*scale,y:(point.y*height-crop.minY)*scale)
                    if index==0 {path.move(to:p)} else {path.addLine(to:p)}
                }
                path.closeSubpath()
                context.cgContext.addPath(path)
                context.cgContext.clip(using:.evenOdd)
                UIImage(cgImage:image).draw(in:CGRect(x:-crop.minX*scale,y:-crop.minY*scale,width:width*scale,height:height*scale))
            }
            guard let png=output.pngData() else {throw JournalLiftError.invalidMask}
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
            let original=directory.appendingPathComponent("original")
            let subject=directory.appendingPathComponent("manual.png")
            try data.write(to:original,options:.atomic)
            try png.write(to:subject,options:.atomic)
            try Task.checkCancellation()
            return JournalBatchSource(original:original,cutouts:[subject],sourceBounds:[bounds])
        }
        return try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
    }
}
