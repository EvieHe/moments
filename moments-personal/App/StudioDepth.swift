import SwiftUI
import Vision
import CoreImage
import UIKit

/// Derived data only. Cache by immutable media digest, never by slot or page.
/// An edited crop reprojects the same mask. A replacement needs a new key.
enum StudioDepth {
    private static let cache:NSCache<NSString,UIImage> = {
        let value=NSCache<NSString,UIImage>()
        value.countLimit=12;value.totalCostLimit=12*1024*1024
        return value
    }()
    private static let context=CIContext(options:[.cacheIntermediates:false])
    static func cached(_ key:String)->UIImage? {cache.object(forKey:key as NSString)}
    static func mask(_ image:UIImage,key:String)->UIImage? {
        if let cached=cached(key){return cached}
        guard let source=image.cgImage else{return nil}
        guard let value=personMask(source),let result=value.cgImage else{return nil}
        cache.setObject(value,forKey:key as NSString,cost:result.bytesPerRow*result.height)
        return value
    }
    static func personMask(_ source:CGImage)->UIImage? {
        let request=VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .balanced
        request.outputPixelFormat=kCVPixelFormatType_OneComponent8
        do {try VNImageRequestHandler(cgImage:source,options:[:]).perform([request])}
        catch {return nil}
        guard let buffer=request.results?.first?.pixelBuffer else{return nil}
        let alpha=CIImage(cvPixelBuffer:buffer).applyingFilter("CIMaskToAlpha")
        guard let result=context.createCGImage(alpha,from:alpha.extent) else{return nil}
        return UIImage(cgImage:result)
    }
    static func exportKey(_ layer:PersonalLayer)->String {"studio-depth-"+layer.id.uuidString}
}
extension PersonalPage {
    var studioDepthSource:PersonalLayer? {
        guard studio?.noelID=="noel-09",studio?.ornaments==true,
              let layer=items.first(where:{$0.studioSlotIndex==0 && $0.isPhoto && !$0.isEmptyPhotoFrame}),
              layer.photoMovie==nil else{return nil}
        return layer
    }
    var studioDepthOrder:Int? {
        guard studio?.noelID=="noel-09" else{return nil}
        guard let source=studioDepthSource,let start=items.firstIndex(where:{$0.id==source.id}),
              let end=items.lastIndex(where:{$0.studioOrnament==true && $0.decoration?.studioAmbient != true}),start<end else{return nil}
        return end
    }
}

/// The foreground is not another stored media layer. It samples the same
/// artwork, grade, crop, eraser and rotation as its source.
@MainActor
struct StudioDepthPass:View {
    let layer:PersonalLayer
    let board:PaperBoardGeometry
    let store:PersonalStore?
    var image:UIImage?=nil
    var exportMask:UIImage?=nil
    var raster=false
    var body:some View {
        let size=layer.logicalSize()
        let width=size.width*board.unit,height=size.height*board.unit
        Group {
            if let image,let exportMask {
                portrait(image,mask:exportMask,width:width,height:height)
            } else if let store {
                JournalThumbnail(store:store,key:layer.sticker,tier:.detail,showProgress:false) { image in
                    StudioDepthMaskView(image:image,key:layer.sticker){ mask in
                        portrait(image,mask:mask,width:width,height:height)
                    }
                }
            }
        }.frame(width:width,height:height)
            .rotationEffect(.degrees(layer.angle))
            .position(board.local(layer.at)).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func portrait(_ image:UIImage,mask:UIImage,width:CGFloat,height:CGFloat)->some View {
        let crop=layer.effectivePhotoCrop
        let w=width/max(0.001,crop.width),h=height/max(0.001,crop.height)
        return PaperObjectArt(layer:layer,image:image,unit:board.unit,rasterGrade:raster,playMedia:false)
            .frame(width:width,height:height)
            .mask {
                Image(uiImage:mask).resizable().frame(width:w,height:h)
                    .offset(x:-crop.minX*w,y:-crop.minY*h)
                    .frame(width:width,height:height,alignment:.topLeading).clipped()
                    .scaleEffect(x:layer.flippedX == true ? -1:1,y:layer.flippedY == true ? -1:1)
            }
    }
}

@MainActor
private struct StudioDepthMaskView<Content:View>:View {
    let image:UIImage
    let key:String
    @ViewBuilder let content:(UIImage)->Content
    @State private var loadedKey:String?
    @State private var loaded:UIImage?
    var body:some View {
        ZStack {
            if let value=(loadedKey==key ? loaded:nil) ?? StudioDepth.cached(key) {content(value)}
        }.task(id:key){
            if let ready=StudioDepth.cached(key) {loaded=ready;loadedKey=key;return}
            let source=image,identity=key
            let result=await Task.detached(priority:.userInitiated) {StudioDepth.mask(source,key:identity)}.value
            guard !Task.isCancelled else{return}
            loaded=result;loadedKey=identity
        }
    }
}

/// Only thumbnails enter this queue. A gallery of cards showing the same
/// subject shares the request, and cancelled, offscreen views skip pending work.
actor StudioPreviewIsolation {
    static let shared=StudioPreviewIsolation()
    private let subjects=NSCache<CGImage,UIImage>()
    private let people=NSCache<CGImage,UIImage>()
    private let context=CIContext(options:[.cacheIntermediates:false])
    private init() {
        subjects.countLimit=24;subjects.totalCostLimit=8*1024*1024
        people.countLimit=4;people.totalCostLimit=4*1024*1024
    }
    func isolate(_ image:CGImage,person:Bool)->UIImage? {
        let cache=person ? people:subjects
        if let ready=cache.object(forKey:image) {return ready}
        guard !Task.isCancelled else{return nil}
        let result:UIImage
        if person {
            guard let mask=StudioDepth.personMask(image) else{return nil}
            result=mask
        } else if let geometry=try? JournalStickerAlpha.analyzeImage(image),geometry.trim != nil {
            result=UIImage(cgImage:image)
        } else {
            let handler=VNImageRequestHandler(cgImage:image,options:[:])
            let request=VNGenerateForegroundInstanceMaskRequest()
            do {
                try handler.perform([request])
                guard let observation=request.results?.first,!observation.allInstances.isEmpty else{return nil}
                let buffer=try observation.generateMaskedImage(ofInstances:observation.allInstances,from:handler,croppedToInstancesExtent:true)
                let ci=CIImage(cvPixelBuffer:buffer)
                guard let cut=context.createCGImage(ci,from:ci.extent) else{return nil}
                result=UIImage(cgImage:cut)
            } catch {return nil}
        }
        cache.setObject(result,forKey:image,cost:(result.cgImage?.bytesPerRow ?? 0)*(result.cgImage?.height ?? 0))
        return result
    }
}

struct StudioIsolatedPreview:View {
    let source:CGImage
    var portraitMask=false
    @State private var result:UIImage?
    @State private var previous:CGImage?
    var body:some View {
        ZStack {
            if previous === source,let result {
                if portraitMask {Image(uiImage:result).resizable().scaledToFill()}
                else {StudioSlotPreview(image:result,sticker:true,trimAlpha:true)}
            } else if !portraitMask {
                Image(systemName:"square.stack").font(.caption).foregroundStyle(.secondary)
            }
        }.task(id:ObjectIdentifier(source)){
            let value=await StudioPreviewIsolation.shared.isolate(source,person:portraitMask)
            guard !Task.isCancelled else{return}
            previous=source;result=value
        }
    }
}
