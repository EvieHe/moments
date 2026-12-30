import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit
import SwiftUI
import Vision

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
    private final class ContourEntry {
        let source: UIImage; let path: CGPath
        init(source:UIImage,path:CGPath) { self.source=source; self.path=path }
    }
    private let contourCache = NSCache<NSString,ContourEntry>()
    private lazy var context = CIContext(options: [.cacheIntermediates: false])
    private(set) var renderCount = 0

    init() {
        contourCache.countLimit = 96
        contourCache.totalCostLimit = 32 * 1024 * 1024
        cache.countLimit = 128
        cache.totalCostLimit = 24 * 1024 * 1024
    }

    private var generation:UInt64=0
    private let worker=StickerContourWorker()

    private func cached(_ request:StickerContourRequest)->StickerContourResult? {
        if request.path {
            guard let entry=contourCache.object(forKey:request.key),entry.source === request.image else{return nil}
            return .path(entry.path)
        }
        guard let entry=cache.object(forKey:request.key),entry.source === request.image else{return nil}
        return .mask(entry.image)
    }

    private func install(_ result:StickerContourResult,for request:StickerContourRequest) {
        let source=request.image
        let cost=source.cgImage.map{$0.bytesPerRow * $0.height} ?? 0
        switch result {
        case .mask(let image):
            renderCount += 1
            let bytes=image.cgImage.map{$0.bytesPerRow * $0.height} ?? 0
            cache.setObject(Entry(source:source,image:image),forKey:request.key,cost:cost+bytes)
        case .path(let path):
            contourCache.setObject(ContourEntry(source:source,path:path),forKey:request.key,cost:cost+4096)
        }
    }

    // Synchronous snapshots and exports must include the finished outline.
    private func immediate(_ request:StickerContourRequest)->StickerContourResult? {
        if let hit=cached(request) {return hit}
        guard let result=request.render(context:context) else{return nil}
        install(result,for:request)
        return result
    }

    func mask(image:UIImage,size:CGSize,fitted:CGRect,radius:CGFloat)->UIImage? {
        if case .mask(let value)?=immediate(.init(image:image,size:size,fitted:fitted,radius:radius,path:false)) {return value}
        return nil
    }

    func contour(image:UIImage,size:CGSize,fitted:CGRect,radius:CGFloat)->CGPath? {
        if case .path(let value)?=immediate(.init(image:image,size:size,fitted:fitted,radius:radius,path:true)) {return value}
        return nil
    }

    func preview(_ request:StickerContourRequest) async -> StickerContourResult? {
        if let hit=cached(request) {return hit}
        let epoch=generation
        guard !Task.isCancelled,let result=await worker.render(request),
              !Task.isCancelled,epoch==generation else{return nil}
        if let hit=cached(request) {return hit}
        install(result,for:request)
        return result
    }

    func cachedPreview(_ request:StickerContourRequest)->StickerContourResult? {cached(request)}
    func clear() {
        generation &+= 1
        cache.removeAllObjects();contourCache.removeAllObjects()
    }
}

// The image and returned path are immutable. A serial worker bounds temporary
// CI/Vision memory. A removed or resized leaf skips queued work at admission.
private actor StickerContourWorker {
    private lazy var context=CIContext(options:[.cacheIntermediates:false])
    func render(_ request:StickerContourRequest)->StickerContourResult? {
        guard !Task.isCancelled else{return nil}
        let span=JournalTrace.begin("StickerOutlineWorker")
        defer {JournalTrace.end(span)}
        return autoreleasepool {request.render(context:context)}
    }
}

enum StickerContourResult: @unchecked Sendable {
    case mask(UIImage)
    case path(CGPath)
}

struct StickerContourRequest:Equatable, @unchecked Sendable {
    let image:UIImage
    let size:CGSize
    let fitted:CGRect
    let radius:CGFloat
    let path:Bool
    static func fittedRect(image:UIImage,size:CGSize,inset:CGFloat)->CGRect {
        let available=CGSize(width:max(1,size.width-2*inset),height:max(1,size.height-2*inset))
        let ratio=min(available.width/max(1,image.size.width),available.height/max(1,image.size.height))
        let fitted=CGSize(width:image.size.width*ratio,height:image.size.height*ratio)
        return CGRect(x:(size.width-fitted.width)/2,y:(size.height-fitted.height)/2,width:fitted.width,height:fitted.height)
    }
    static func ==(lhs:Self,rhs:Self)->Bool {
        lhs.image === rhs.image && lhs.size==rhs.size && lhs.fitted==rhs.fitted &&
        lhs.radius==rhs.radius && lhs.path==rhs.path
    }
    var key:NSString {
        "\(ObjectIdentifier(image))|\(size.width)|\(size.height)|\(fitted.minX)|\(fitted.minY)|\(fitted.width)|\(fitted.height)|\(radius)" as NSString
    }
    func render(context:CIContext)->StickerContourResult? {
        guard let cg=image.cgImage,size.width>0,size.height>0,size.width.isFinite,size.height.isFinite,
              radius.isFinite,radius>0,fitted.width>0,fitted.height>0,
              [fitted.minX,fitted.minY,fitted.width,fitted.height].allSatisfy(\.isFinite) else{return nil}
        let scale=min(2,1024/max(size.width,size.height))
        let width=max(1,Int((size.width*scale).rounded(.up)))
        let height=max(1,Int((size.height*scale).rounded(.up)))
        let x=fitted.minX*scale,y=(size.height-fitted.maxY)*scale
        let w=fitted.width*scale,h=fitted.height*scale,r=(path ? max(0.25,radius):radius)*scale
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
        if !path {return .mask(UIImage(cgImage:result))}
        return Self.trace(result,size:size,context:context).map(StickerContourResult.path)
    }

    private static func trace(_ alpha:CGImage,size:CGSize,context:CIContext)->CGPath? {
        // Discard original colors; only the alpha silhouette is analyzed.
        let width=alpha.width,height=alpha.height
        guard let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let bounds=CGRect(x:0,y:0,width:width,height:height)
        ctx.setFillColor(UIColor.black.cgColor); ctx.fill(bounds)
        ctx.saveGState()
        // A black/white alpha image is generated from the padded dilation.
        if let whiteMask=CIImage(cgImage:alpha).applyingFilter("CIColorMatrix",parameters:[
            "inputRVector":CIVector(x:0,y:0,z:0,w:1),
            "inputGVector":CIVector(x:0,y:0,z:0,w:1),
            "inputBVector":CIVector(x:0,y:0,z:0,w:1),
            "inputAVector":CIVector(x:0,y:0,z:0,w:0),
            "inputBiasVector":CIVector(x:0,y:0,z:0,w:1)
        ]).cropped(to:bounds) as CIImage?,
           let binary=context.createCGImage(whiteMask,from:bounds) {
            ctx.draw(binary,in:bounds)
        } else { ctx.restoreGState(); return nil }
        ctx.restoreGState()
        guard let silhouette=ctx.makeImage() else { return nil }
        let request=VNDetectContoursRequest()
        request.detectsDarkOnLight=false
        request.contrastAdjustment=1
        request.maximumImageDimension=512
        do {
            try VNImageRequestHandler(cgImage:silhouette,options:[:]).perform([request])
            guard let observation=request.results?.first else { return nil }
            var transform=CGAffineTransform(a:size.width,b:0,c:0,d:-size.height,tx:0,ty:size.height)
            guard let path=observation.normalizedPath.copy(using:&transform) else { return nil }
            return path
        } catch { return nil }
    }
}

private struct InteractiveStickerOutlineKey:EnvironmentKey {
    static let defaultValue=false
}
extension EnvironmentValues {
    var interactiveStickerOutlines:Bool {
        get {self[InteractiveStickerOutlineKey.self]}
        set {self[InteractiveStickerOutlineKey.self]=newValue}
    }
}

/// A cold preview shows the original pixels immediately. The outline never
/// participates in hit testing, changes the measured size or delays a turn.
struct InteractiveStickerOutline:View {
    let request:StickerContourRequest
    let tint:Color
    var stroke:StrokeStyle?=nil
    @State private var resolved:StickerContourRequest?
    @State private var pixels:StickerContourResult?
    var body:some View {
        let result=resolved==request ? pixels:StickerContourCache.shared.cachedPreview(request)
        Group {
            switch result {
            case .mask(let mask):tint.mask {Image(uiImage:mask).resizable()}
            case .path(let path):
                Path(path).stroke(tint,style:stroke ?? StrokeStyle())
            case nil:Color.clear
            }
        }
        .frame(width:request.size.width,height:request.size.height)
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id:request) {
            guard resolved != request || pixels == nil else{return}
            guard let output=await StickerContourCache.shared.preview(request),!Task.isCancelled else{return}
            pixels=output;resolved=request
        }
    }
}
