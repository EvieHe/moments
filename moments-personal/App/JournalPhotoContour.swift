import SwiftUI

/// Optional normalized contour; old JournalPhotoShape remains readable.
struct JournalPhotoContour:Codable,Equatable {
    enum Kind:String,Codable,CaseIterable {case flower,ellipse,rounded,custom,rainPair,sunsetPair,petalPair}
    var paired:Bool {kind == .rainPair || kind == .sunsetPair || kind == .petalPair}
    var positiveFirst:Bool {kind == .rainPair}
    var cropDirection:Double {positiveFirst ? 1 : -1}
    struct Point:Codable,Equatable {
        var x:Double,y:Double
        var valid:Bool{x.isFinite && y.isFinite && (0...1).contains(x) && (0...1).contains(y)}
    }
    var kind:Kind
    var points:[Point]=[]
    var valid:Bool {
        guard kind == .custom else{return points.isEmpty}
        guard (3...256).contains(points.count),points.allSatisfy(\.valid) else{return false}
        var area=0.0
        func cross(_ a:Point,_ b:Point,_ c:Point)->Double {(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x)}
        for i in points.indices {
            let j=(i+1)%points.count
            if hypot(points[i].x-points[j].x,points[i].y-points[j].y)<0.0001{return false}
            area+=points[i].x*points[j].y-points[j].x*points[i].y
            for k in points.indices where k>i {
                let l=(k+1)%points.count
                if k==j || l==i {continue}
                let a=points[i],b=points[j],c=points[k],d=points[l]
                let p=cross(a,b,c),q=cross(a,b,d),u=cross(c,d,a),v=cross(c,d,b)
                if p*q<0 && u*v<0 {return false}
                func on(_ x:Point,_ y:Point,_ z:Point,_ cross:Double)->Bool {
                    abs(cross)<1e-9 && z.x>=min(x.x,y.x)-1e-9 && z.x<=max(x.x,y.x)+1e-9 && z.y>=min(x.y,y.y)-1e-9 && z.y<=max(x.y,y.y)+1e-9
                }
                if on(a,b,c,p)||on(a,b,d,q)||on(c,d,a,u)||on(c,d,b,v){return false}
            }
        }
        return abs(area)>0.015
    }
}
/// One reusable functional cutout layout. Not decorative illustration.
/// The exact same normalized seven drops define both complementary panels.
struct JournalRainPairMask:Shape {
    let positive:Bool
    var kind:JournalPhotoContour.Kind = .rainPair
    private static let petals:[(Double,Double,Double,Double,Double)] = [
        (0.08,0.19,0.08,0.07,-0.3),(0.30,0.22,0.10,0.09,0.6),(0.46,0.09,0.07,0.06,-0.8),
        (0.75,0.16,0.12,0.08,0.5),(0.94,0.28,0.09,0.10,-0.6),(0.63,0.38,0.10,0.07,-0.9),
        (0.22,0.41,0.08,0.08,0.2),(0.83,0.54,0.10,0.07,0.6),(0.43,0.60,0.13,0.10,-0.6),
        (0.09,0.71,0.10,0.08,0.9),(0.58,0.81,0.07,0.06,0.4),(0.30,0.88,0.09,0.08,-0.4),
        (0.89,0.86,0.12,0.08,-0.7)]
    private static let sunset:[(Double,Double,Double,Double)] = [
        (0.14,0.26,0.07,0.14),(0.39,0.10,0.045,0.10),(0.66,0.23,0.07,0.15),
        (0.91,0.40,0.055,0.11),(0.48,0.41,0.052,0.12),(0.24,0.49,0.04,0.09),
        (0.57,0.71,0.06,0.13),(0.77,0.62,0.042,0.09),(0.12,0.85,0.065,0.14),
        (0.35,0.76,0.055,0.13),(0.68,0.91,0.047,0.11),(0.90,0.81,0.065,0.14)]
    static let drops:[(Double,Double,Double,Double)]=[
        (0.14,0.22,0.065,0.14),(0.40,0.13,0.105,0.20),(0.76,0.17,0.075,0.16),
        (0.88,0.46,0.052,0.10),(0.58,0.50,0.085,0.17),(0.25,0.67,0.092,0.18),(0.74,0.80,0.060,0.13)]
    func path(in rect:CGRect)->Path {
        var p=Path()
        if !positive {p.addRect(rect)}
        if kind == .petalPair {
            for (x,y,w,h,angle) in Self.petals {
                var petal = Path()
                petal.move(to:CGPoint(x:-0.5,y:0))
                petal.addCurve(to:CGPoint(x:0.5,y:0),control1:CGPoint(x:-0.15,y:-0.5),control2:CGPoint(x:0.42,y:-0.9))
                petal.addCurve(to:CGPoint(x:-0.5,y:0),control1:CGPoint(x:0.54,y:0.45),control2:CGPoint(x:-0.20,y:0.72))
                petal.closeSubpath()
                let t = CGAffineTransform(translationX:rect.minX+x*rect.width,y:rect.minY+y*rect.height)
                    .rotated(by:angle).scaledBy(x:w*rect.width,y:h*rect.height)
                let outline = positive ? petal : Path(UIBezierPath(cgPath:petal.cgPath).reversing().cgPath)
                p.addPath(outline,transform:t)
            }
            return p
        }
        for (cx,cy,w,h) in (kind == .sunsetPair ? Self.sunset : Self.drops) {
            let x=rect.minX+(cx-w/2)*rect.width,y=rect.minY+(cy-h/2)*rect.height
            let width=w*rect.width,height=h*rect.height
            let top=CGPoint(x:x+width/2,y:y)
            let bottom=CGPoint(x:x+width/2,y:y+height)
            p.move(to:top)
            // Reverse holes relative to the rectangle so nonzero fills work
            // for existing editor hit-test/outline paths too.
            let sign:Double=positive ? 1:-1
            let mid=x+width/2
            p.addCurve(to:bottom,control1:CGPoint(x:mid+sign*width*0.20,y:y+height*0.33),control2:CGPoint(x:mid+sign*width*0.95,y:y+height))
            p.addCurve(to:top,control1:CGPoint(x:mid-sign*width*0.95,y:y+height),control2:CGPoint(x:mid-sign*width*0.20,y:y+height*0.33))
            p.closeSubpath()
        }
        return p
    }
}
struct JournalEditorPhotoMask:Shape {
    var shape:JournalPhotoShape
    var fraction:Double?
    var legacyRadius:CGFloat=0
    var contour:JournalPhotoContour?=nil
    func path(in rect:CGRect)->Path {
        guard let contour,contour.valid else{return JournalPhotoMask(shape:shape,fraction:fraction,legacyRadius:legacyRadius).path(in:rect)}
        switch contour.kind {
        case .rainPair,.petalPair,.sunsetPair:
            let h=rect.height/2
            var p=JournalRainPairMask(positive:contour.positiveFirst,kind:contour.kind).path(in:CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:h))
            p.addPath(JournalRainPairMask(positive:!contour.positiveFirst,kind:contour.kind).path(in:CGRect(x:rect.minX,y:rect.minY+h,width:rect.width,height:h)))
            return p
        case .ellipse:return Path(ellipseIn:rect)
        case .rounded:return RoundedRectangle(cornerRadius:min(rect.width,rect.height)*CGFloat(fraction ?? 0.16)).path(in:rect)
        case .flower:
            var p=Path()
            for i in 0...180 {
                let t=Double(i)*2*Double.pi/180
                let radius:Double=0.40+0.095*Foundation.cos(t*5)
                let dx:Double=radius*Foundation.cos(t)
                let dy:Double=radius*Foundation.sin(t)
                let point=CGPoint(x:rect.midX+rect.width*CGFloat(dx),y:rect.midY+rect.height*CGFloat(dy))
                if i==0 {p.move(to:point)}else{p.addLine(to:point)}
            }
            p.closeSubpath();return p
        case .custom:
            var p=Path()
            for (i,v) in contour.points.enumerated() {
                let point=CGPoint(x:rect.minX+rect.width*v.x,y:rect.minY+rect.height*v.y)
                if i==0{p.move(to:point)}else{p.addLine(to:point)}
            }
            p.closeSubpath();return p
        }
    }
}
struct JournalContourEditor:View {
    let image:UIImage?
    let initial:JournalPhotoContour?
    var frameAspect:Double=1
    var crop:CGRect=CGRect(x:0,y:0,width:1,height:1)
    let apply:(JournalPhotoContour)->Bool
    @Environment(\.dismiss) private var dismiss
    @State private var points:[JournalPhotoContour.Point]=[]
    @State private var checkpoints:[Int]=[]
    @State private var drawing=false
    @State private var error=false
    @State private var saveFailed=false
    var contour:JournalPhotoContour {.init(kind:.custom,points:points)}
    private func croppedImage(_ image:UIImage,size:CGSize)->some View {
        let w=size.width/max(0.00001,crop.width),h=size.height/max(0.00001,crop.height)
        return Image(uiImage:image).resizable().frame(width:w,height:h)
            .offset(x:-crop.minX*w,y:-crop.minY*h)
            .frame(width:size.width,height:size.height,alignment:.topLeading).clipped()
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:12) {
                Text("Trace a closed outline. The original photo is preserved.").font(.footnote).foregroundStyle(.secondary)
                GeometryReader {geo in
                    ZStack {
                        Color.secondary.opacity(0.08)
                        if let image {croppedImage(image,size:geo.size).opacity(0.45)}
                        if contour.valid {
                            if let image {croppedImage(image,size:geo.size).clipShape(JournalEditorPhotoMask(shape:.original,fraction:nil,contour:contour))}
                        }
                        Path {p in
                            for (i,v) in points.enumerated() {
                                let pt=CGPoint(x:geo.size.width*v.x,y:geo.size.height*v.y)
                                if i==0{p.move(to:pt)}else{p.addLine(to:pt)}
                            }
                            if !drawing && points.count>2{p.closeSubpath()}
                        }.stroke(.white,style:StrokeStyle(lineWidth:2,lineJoin:.round))
                    }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged {v in
                        if !drawing{drawing=true;checkpoints.append(points.count);error=false}
                        guard geo.size.width>0,geo.size.height>0,points.count<256 else{return}
                        let pt=JournalPhotoContour.Point(x:min(1,max(0,Double(v.location.x/geo.size.width))),y:min(1,max(0,Double(v.location.y/geo.size.height))))
                        if let last=points.last,hypot(last.x-pt.x,last.y-pt.y)<0.012{return}
                        points.append(pt)
                    }.onEnded{_ in
                        drawing=false
                        if points.count>3,let a=points.first,let b=points.last,hypot(a.x-b.x,a.y-b.y)<0.012 {points.removeLast()}
                    })
                }.aspectRatio(CGFloat(min(10,max(0.1,frameAspect))),contentMode:.fit).padding()
                HStack {
                    Button("Undo"){if let count=checkpoints.popLast(){points=Array(points.prefix(count))}else if !points.isEmpty{points.removeLast()}}
                    Spacer()
                    Button("Reset"){points=[];checkpoints=[];error=false}
                }.padding(.horizontal)
                if saveFailed {Text("Could not save. Retry or cancel.").font(.footnote).foregroundStyle(.red)}
                if error || (!points.isEmpty && !drawing && !contour.valid){Text("Draw a simple outline without crossed edges.").font(.footnote).foregroundStyle(.red)}
                Spacer()
            }.navigationTitle("Custom shape").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                    ToolbarItem(placement:.confirmationAction){Button("Done"){guard contour.valid else{error=true;return};if apply(contour){dismiss()}else{saveFailed=true}}.disabled(!contour.valid)}
                }
        }.onAppear{points=initial?.kind == .custom ? initial?.points ?? []:[]}
    }
}

/// The same normalized crop and mask as the final photo. The image's pixel
/// scale comes from the existing frame, not the available drawer height.
struct JournalContourCropArtwork:View {
    let image:UIImage
    let source:PhotoCrop
    let frame:CGRect
    let size:CGSize
    let shape:JournalPhotoShape
    let contour:JournalPhotoContour
    let fraction:Double?
    var brightness:Double=0
    var saturation:Double=1
    var filter:JournalPhotoFilter?=nil
    var grade:ArtStudioColorGrade?=nil
    private var width:CGFloat {frame.width/max(0.00001,source.width)}
    private var height:CGFloat {frame.height/max(0.00001,source.height)}
    private var photo:some View {
        Image(uiImage:image).resizable().frame(width:width,height:height)
            .journalGrade(filter?.grade).journalGrade(grade).brightness(brightness).saturation(saturation)
    }
    var body:some View {
        ZStack(alignment:.topLeading) {
            photo.opacity(0.30).position(x:frame.minX-source.x*width+width/2,y:frame.minY-source.y*height+height/2)
            photo.offset(x:-source.x*width,y:-source.y*height)
                .frame(width:frame.width,height:frame.height,alignment:.topLeading)
                .clipped()
                .mask {
                    if contour.paired {JournalRainPairMask(positive:false,kind:contour.kind).fill(.white,style:FillStyle(eoFill:true))}
                    else {JournalEditorPhotoMask(shape:shape,fraction:fraction,contour:contour).fill(.white)}
                }
                .position(x:frame.midX,y:frame.midY)
        }.frame(width:size.width,height:size.height).clipped()
    }
}
