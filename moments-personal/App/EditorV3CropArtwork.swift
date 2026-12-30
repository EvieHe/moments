import SwiftUI
import UIKit

/// Only in Crop mode. Render the same original crop as the final artwork,
/// with a bounded, muted extension of real source pixels outside the mask.
struct EditorV3CropArtwork: View {
    let layer: PersonalLayer
    let image: UIImage
    let size: CGSize
    var body: some View {
        let crop = layer.effectivePhotoCrop
        let mask = JournalPhotoMask(shape:layer.displayPhotoShape,fraction:layer.cornerFraction)
        let w = size.width/max(0.00001,crop.width)
        let h = size.height/max(0.00001,crop.height)
        let expanded = CGSize(width:size.width+64,height:size.height+64)
        ZStack {
            Image(uiImage:image).resizable()
                .frame(width:w,height:h)
                .position(x:32-crop.minX*w+w/2,y:32-crop.minY*h+h/2)
                .frame(width:expanded.width,height:expanded.height)
                .clipped()
                .overlay {
                    Path { path in
                        path.addRect(CGRect(origin:.zero,size:expanded))
                        path.addPath(mask.path(in:CGRect(x:32,y:32,width:size.width,height:size.height)))
                    }.fill(.black.opacity(0.46),style:FillStyle(eoFill:true))
                }
                .mask {
                    // Do not draw dark rectangles where original pixels do not exist.
                    Rectangle()
                        .frame(width:w,height:h)
                        .position(x:32-crop.minX*w+w/2,y:32-crop.minY*h+h/2)
                        .frame(width:expanded.width,height:expanded.height)
                        .clipped()
                }
                .allowsHitTesting(false)
            Image(uiImage:image).resizable()
                .frame(width:w,height:h)
                .position(x:-crop.minX*w+w/2,y:-crop.minY*h+h/2)
                .frame(width:size.width,height:size.height)
                .clipped()
                .clipShape(mask)
        }.frame(width:size.width,height:size.height)
    }
}

/// Fixed editing surface, independent of the final photo's layout size.
/// Derive the complete source transform from the two crop windows.
struct EditorV31CropArtwork: View {
    let image: UIImage
    let source: PhotoCrop
    let window: PhotoCrop
    let size: CGSize
    let shape: JournalPhotoShape
    let fraction: Double?
    var body: some View {
        let mask = JournalPhotoMask(shape:shape,fraction:fraction)
        let frame = CGRect(x:window.x*size.width,y:window.y*size.height,
                           width:window.width*size.width,height:window.height*size.height)
        let w = frame.width/max(0.00001,source.width), h = frame.height/max(0.00001,source.height)
        let x = frame.minX-source.x*w, y = frame.minY-source.y*h
        ZStack(alignment:.topLeading) {
            Image(uiImage:image).resizable().frame(width:w,height:h)
                .position(x:x+w/2,y:y+h/2)
                .opacity(0.42)
            Image(uiImage:image).resizable().frame(width:w,height:h)
                .position(x:x+w/2,y:y+h/2)
                .frame(width:size.width,height:size.height)
                .mask {
                    mask.frame(width:frame.width,height:frame.height)
                        .position(x:frame.midX,y:frame.midY)
                }
        }.frame(width:size.width,height:size.height).clipped()
    }
}


/// Large virtual images must not allocate a SwiftUI/Metal surface at their
/// unbounded destination dimensions. Draw only the actual viewport, using the
/// same original pixels, crop mapping, mask and grading order.
struct EditorBoundedCropArtwork:View {
    let image:UIImage
    let source:PhotoCrop
    let frame:CGRect
    let size:CGSize
    let shape:JournalPhotoShape
    let fraction:Double?
    let contour:JournalPhotoContour?
    let filter:JournalPhotoFilter?
    let grade:ArtStudioColorGrade?
    let brightness:Double
    let saturation:Double

    private var pixels:some View {
        Canvas {context,_ in
            guard source.valid,frame.width>0,frame.height>0 else{return}
            let w=frame.width/source.width,h=frame.height/source.height
            let rect=CGRect(x:frame.minX-source.x*w,y:frame.minY-source.y*h,width:w,height:h)
            guard [rect.minX,rect.minY,w,h].allSatisfy(\.isFinite) else{return}
            context.draw(context.resolve(Image(uiImage:image)),in:rect)
        }.frame(width:size.width,height:size.height)
    }
    private var maskPath:Path {
        if contour?.paired == true {return JournalRainPairMask(positive:false,kind:contour?.kind ?? .rainPair).path(in:frame)}
        return JournalEditorPhotoMask(shape:shape,fraction:fraction,contour:contour).path(in:frame)
    }
    private func composition<V:View>(_ photo:V,opacity:Double)->some View {
        ZStack {
            photo.opacity(opacity)
            photo.mask {maskPath.fill(.white,style:FillStyle(eoFill:contour?.paired == true))}
        }.frame(width:size.width,height:size.height).clipped()
    }
    var body:some View {
        if contour != nil {
            composition(pixels.journalGrade(filter?.grade).journalGrade(grade)
                .brightness(brightness).saturation(saturation),opacity:0.30)
        } else {
            composition(pixels,opacity:0.42).journalGrade(filter?.grade).journalGrade(grade)
                .brightness(brightness).saturation(saturation)
        }
    }
}
