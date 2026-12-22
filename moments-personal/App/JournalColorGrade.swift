import SwiftUI
import UIKit
import CoreImage

enum JournalGradeChannel:String,CaseIterable,Identifiable {
    case brightness="Brightness",contrast="Contrast",saturation="Saturation"
    case temperature="Temperature",tint="Tint",fade="Fade"
    var id:String {rawValue}
    var key:WritableKeyPath<ArtStudioColorGrade,Int> {
        switch self {
        case .brightness:return \.brightness
        case .contrast:return \.contrast
        case .saturation:return \.saturation
        case .temperature:return \.temperature
        case .tint:return \.tint
        case .fade:return \.fade
        }
    }
    var range:ClosedRange<Double> {self == .fade ? 0...100 : -100...100}
}
extension ArtStudioColorGrade {
    var journalValid:Bool {
        (-100...100).contains(brightness) && (-100...100).contains(contrast) &&
        (-100...100).contains(saturation) && (-100...100).contains(temperature) &&
        (-100...100).contains(tint) && (0...100).contains(fade)
    }
    var journalUniforms:[Float] {
        func u(_ v:Int)->Float {Float(min(100,max(-100,v)))/100}
        return [u(brightness)*0.25,1+u(contrast)*0.65,1+u(saturation),u(temperature)*0.16,u(tint)*0.12,max(0,u(fade))*0.32]
    }
    func adjusting(_ channel:JournalGradeChannel,_ value:Double)->Self {
        guard value.isFinite else{return self}
        var next=self
        next[keyPath:channel.key]=Int(min(channel.range.upperBound,max(channel.range.lowerBound,value)).rounded())
        return next
    }
    var nonNeutral:Self? {isNeutral ? nil:self}
    @MainActor func transformedColor(_ color:Color)->Color {
        var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0
        guard UIColor(color).getRed(&r,green:&g,blue:&b,alpha:&a) else{return color}
        let u=journalUniforms.map(Double.init), y=0.2126*Double(r)+0.7152*Double(g)+0.0722*Double(b)
        func channel(_ x:CGFloat,_ shift:Double)->Double {min(1,max(0,((y+(Double(x)-y)*u[2]-0.5)*u[1]+0.5+u[0]+shift)*(1-u[5])+0.5*u[5]))}
        return Color(red:channel(r,u[3]+u[4]*0.5),green:channel(g,-u[4]),blue:channel(b,-u[3]+u[4]*0.5),opacity:Double(a))
    }
}
struct JournalPhotoFilter:Codable,Equatable {
    enum Preset:String,CaseIterable,Codable,Identifiable {
        case original="Original",soft="Soft",vivid="Vivid",mono="Mono",warm="Warm",film="Film"
        var id:String {rawValue}
        var grade:ArtStudioColorGrade {
            switch self {
            case .original:return .init()
            case .soft:return .init(brightness:22,contrast:-15,saturation:-25,temperature:0,tint:0,fade:10)
            case .vivid:return .init(brightness:8,contrast:15,saturation:35,temperature:0,tint:0,fade:0)
            case .mono:return .init(brightness:0,contrast:0,saturation:-100,temperature:0,tint:0,fade:0)
            case .warm:return .init(brightness:5,contrast:0,saturation:-8,temperature:30,tint:0,fade:8)
            case .film:return .init(brightness:4,contrast:15,saturation:-30,temperature:15,tint:5,fade:18)
            }
        }
    }
    var preset:Preset = .original
    var intensity:Int = 100
    var valid:Bool {(0...100).contains(intensity)}
    var grade:ArtStudioColorGrade {
        let amount=Double(min(100,max(0,intensity)))/100
        var value=preset.grade
        for channel in JournalGradeChannel.allCases {
            value[keyPath:channel.key]=Int((Double(value[keyPath:channel.key])*amount).rounded())
        }
        return value
    }
}
extension View {
    @ViewBuilder func journalGrade(_ grade:ArtStudioColorGrade?)->some View {
        if let value=grade, !value.isNeutral {
            let u=value.journalUniforms
            self.colorEffect(ShaderLibrary.journalColorGrade(.float(u[0]),.float(u[1]),.float(u[2]),.float(u[3]),.float(u[4]),.float(u[5])))
        } else {self}
    }
}
/// Same premultiplied color math at full export resolution. Identity is
/// returned unchanged. No Art 1600px limit or silent downsampling.
enum JournalGradeRaster {
    private static let colorSpace=CGColorSpace(name:CGColorSpace.sRGB)!
    private static let context=CIContext(options:[.workingColorSpace:colorSpace,.outputColorSpace:colorSpace])
    private static let kernel=CIColorKernel(source:
        """
        kernel vec4 journalGrade(__sample pixel, float b, float c, float s, float t, float m, float f) {
            if (pixel.a <= 0.0) return vec4(0.0);
            vec4 p=unpremultiply(pixel);
            float gray=dot(p.rgb,vec3(0.2126,0.7152,0.0722));
            vec3 rgb=mix(vec3(gray),p.rgb,s);
            rgb=((rgb-vec3(0.5))*c+vec3(0.5+b)+vec3(t+m*0.5,-m,-t+m*0.5))*(1.0-f)+vec3(f*0.5);
            return premultiply(vec4(clamp(rgb,0.0,1.0),p.a));
        }
        """)
    static func apply(_ image:UIImage,grade:ArtStudioColorGrade?)throws->UIImage {
        guard let grade,!grade.isNeutral else{return image}
        guard grade.journalValid,let input=image.cgImage,let kernel else{throw PersonalStorageError.invalid}
        let source=CIImage(cgImage:input,options:[.colorSpace:colorSpace])
        let u=grade.journalUniforms
        guard let result=kernel.apply(extent:source.extent,arguments:[source,u[0],u[1],u[2],u[3],u[4],u[5]]),
              let cg=context.createCGImage(result,from:source.extent,format:.RGBA8,colorSpace:colorSpace)
        else{throw PersonalStorageError.invalid}
        return UIImage(cgImage:cg,scale:image.scale,orientation:image.imageOrientation)
    }
}


// MARK: - Local surface material (versioned, non-destructive)
enum JournalMaterialPreset:String,CaseIterable,Codable,Hashable {
    case finePaper, watercolor, handmade, linen, matte, gloss
    var title:String {
        switch self {
        case .finePaper:studioText("细纹纸","Fine paper")
        case .watercolor:studioText("水彩纸","Watercolor paper")
        case .handmade:studioText("手工纸","Handmade paper")
        case .linen:studioText("亚麻","Linen")
        case .matte:studioText("磨砂","Matte")
        case .gloss:studioText("光面","Gloss")
        }
    }
}
struct JournalMaterial:Codable,Equatable {
    var preset:JournalMaterialPreset
    var strength:Double=0.6
    var valid:Bool {strength.isFinite && (0...1).contains(strength)}
    var active:Bool {valid && strength>0}
}

// Deterministic periodic relief and albedo. Bake once, never per frame or
// slider tick. Signed micro-shading is stored as premultiplied black/white
// opacity, so source-atop can preserve even fractional source alpha.
enum JournalMaterialMap {
    static let side=192
    static func hash(_ x:Int,_ y:Int,_ seed:UInt32)->Double {
        var v=UInt32(truncatingIfNeeded:x) &* 0x9E3779B1
        v ^= UInt32(truncatingIfNeeded:y) &* 0x85EBCA77
        v ^= seed &* 0xC2B2AE3D
        v ^= v >> 16;v = v &* 0x7FEB352D;v ^= v >> 15;v = v &* 0x846CA68B;v ^= v >> 16
        return Double(v)/Double(UInt32.max)*2-1
    }
    static func noise(_ u:Double,_ v:Double,_ px:Int,_ py:Int,_ seed:UInt32)->Double {
        let x=u*Double(px),y=v*Double(py)
        let ix=Int(floor(x)),iy=Int(floor(y))
        let fx=x-floor(x),fy=y-floor(y)
        let a=fx*fx*(3-2*fx),b=fy*fy*(3-2*fy)
        func h(_ x:Int,_ y:Int)->Double {hash((x%px+px)%px,(y%py+py)%py,seed)}
        let top=h(ix,iy)*(1-a)+h(ix+1,iy)*a
        let bottom=h(ix,iy+1)*(1-a)+h(ix+1,iy+1)*a
        return top*(1-b)+bottom*b
    }
    static func channels(_ preset:JournalMaterialPreset,u:Double,v:Double)->(height:Double,albedo:Double) {
        let micro=noise(u,v,96,96,17),medium=noise(u,v,34,34,29),coarse=noise(u,v,9,9,43)
        let f1=noise(u+v,v,12,92,71),f2=noise(u-v,v,10,78,89)
        switch preset {
        case .finePaper:
            return (0.74*micro+0.32*medium+0.20*f1,0.54*micro+0.25*medium+0.18*f2)
        case .watercolor:
            return (0.86*noise(u,v,24,24,61)+0.46*noise(u,v,11,11,101)+0.18*micro,0.58*medium+0.30*micro)
        case .handmade:
            let fiber=0.52*f1+0.38*f2+0.28*noise(u,v,90,16,83)
            return (0.58*medium+fiber+0.20*coarse,0.55*fiber+0.38*coarse+0.15*micro)
        case .linen:
            let x=u*32+0.13*noise(u,v,7,7,53),y=v*32+0.14*noise(u,v,8,8,59)
            let warp=cos(2*Double.pi*x),weft=cos(2*Double.pi*y)
            let over=(Int(floor(x))+Int(floor(y))).isMultiple(of:2) ? 1.0:-1.0
            let weave=0.59*max(warp,weft)+0.25*over*(warp-weft)
            return (weave+0.22*micro+0.18*medium,0.62*weave+0.20*micro+0.12*coarse)
        case .matte:return (0.86*micro+0.15*medium,0.68*micro+0.16*medium)
        case .gloss:return (0.25*micro+0.08*medium,0.18*micro+0.08*medium)
        }
    }
    static func rgba(_ preset:JournalMaterialPreset)->[UInt8] {
        let n=side,count=n*n
        var height=[Double](repeating:0,count:count),albedo=height
        for y in 0..<n {for x in 0..<n {
            let c=channels(preset,u:Double(x)/Double(n),v:Double(y)/Double(n))
            height[y*n+x]=c.height;albedo[y*n+x]=c.albedo
        }}
        let amounts:(Double,Double)
        switch preset {
        case .finePaper:amounts=(0.054,0.075)
        case .watercolor:amounts=(0.049,0.146)
        case .handmade:amounts=(0.079,0.090)
        case .linen:amounts=(0.076,0.109)
        case .matte:amounts=(0.034,0.028)
        case .gloss:amounts=(0.014,0.014)
        }
        var signed=[Double](repeating:0,count:count)
        for y in 0..<n {for x in 0..<n {
            let dx=(height[y*n+(x+1)%n]-height[y*n+(x+n-1)%n])*0.72
            let dy=(height[((y+1)%n)*n+x]-height[((y+n-1)%n)*n+x])*0.72
            let light=(-0.40*dx+0.51*dy+0.76)/sqrt(1+dx*dx+dy*dy)
            signed[y*n+x]=amounts.0*albedo[y*n+x]+amounts.1*(light-0.76)
        }}
        let mean=signed.reduce(0,+)/Double(count)
        var out=[UInt8](repeating:0,count:count*4)
        for i in signed.indices {
            let q=signed[i]-mean
            let alpha=UInt8((min(0.28,abs(q)*2.5)*255).rounded())
            let rgb:UInt8=q>0 ? alpha:0
            out[i*4]=rgb;out[i*4+1]=rgb;out[i*4+2]=rgb;out[i*4+3]=alpha
        }
        return out
    }
    private static let cache:NSCache<NSString,UIImage> = {
        let cache=NSCache<NSString,UIImage>()
        cache.countLimit=6;cache.totalCostLimit=6*side*side*4
        return cache
    }()
    static func image(_ preset:JournalMaterialPreset)->UIImage? {
        let key=preset.rawValue as NSString
        if let value=cache.object(forKey:key) {return value}
        let bytes=Data(rgba(preset))
        guard let provider=CGDataProvider(data:bytes as CFData),
              let cg=CGImage(width:side,height:side,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:side*4,
                  space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return nil}
        let image=UIImage(cgImage:cg)
        cache.setObject(image,forKey:key,cost:side*side*4)
        return image
    }
}

struct JournalMaterialTexture:View {
    let material:JournalMaterial
    let unit:CGFloat
    var body:some View {
        Canvas { context,size in
            guard material.active,size.width>0,size.height>0,
                  let image=JournalMaterialMap.image(material.preset) else{return}
            // Use paper/object logical units, not screen pixels, and bound
            // draws on tiny thumbnails and unusually large legacy paper.
            let tile=max(12,96*max(0.001,unit),max(size.width,size.height)/32)
            var ctx=context
            ctx.opacity=material.strength
            // Native repeating-image shading replaces up to 32×32
            // individual draw submissions. Same texture, period and opacity.
            ctx.fill(Path(CGRect(origin:.zero,size:size)),with:.tiledImage(Image(uiImage:image),
                origin:.zero,sourceRect:CGRect(x:0,y:0,width:1,height:1),scale:tile/max(1,image.size.width)))
            if material.preset == .gloss {
                let gradient=Gradient(stops:[.init(color:.clear,location:0),
                    .init(color:.clear,location:0.29),.init(color:.white.opacity(0.11),location:0.45),
                    .init(color:.white.opacity(0.035),location:0.55),.init(color:.clear,location:0.67),.init(color:.clear,location:1)])
                ctx.fill(Path(CGRect(origin:.zero,size:size)),with:.linearGradient(gradient,startPoint:.zero,endPoint:CGPoint(x:size.width,y:size.height)))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
extension View {
    @ViewBuilder func journalMaterial(_ material:JournalMaterial?,unit:CGFloat)->some View {
        if let material,material.active {
            self.overlay {
                JournalMaterialTexture(material:material,unit:unit)
                    .blendMode(.sourceAtop)
            }.compositingGroup()
        } else {self}
    }
}
extension PersonalPage {
    // Special backgrounds already receive their own surface material.
    var basePaperMaterial:JournalMaterial? {
        paperBackground == nil && compositionPaper == nil && (studio == nil || paperColor != nil) ? paperMaterial:nil
    }
}
struct JournalMaterialPresets:View {
    let value:JournalMaterial?
    let ink:Color
    let choose:(JournalMaterialPreset?)->Void
    var body:some View {
        ScrollView(.horizontal) {
            HStack(spacing:6) {
                tile(nil)
                ForEach(JournalMaterialPreset.allCases,id:\.self){tile($0)}
            }
        }.scrollIndicators(.hidden)
    }
    private func tile(_ preset:JournalMaterialPreset?)->some View {
        let selected=value?.preset==preset
        return Button {choose(preset)} label:{
            VStack(spacing:3) {
                RoundedRectangle(cornerRadius:6).fill(Color(red:0.86,green:0.78,blue:0.67))
                    .journalMaterial(preset.map{JournalMaterial(preset:$0,strength:0.8)},unit:0.75)
                    .frame(width:58,height:38)
                    .overlay {RoundedRectangle(cornerRadius:6).strokeBorder(ink.opacity(selected ? 0.85:0.15),lineWidth:selected ? 2:1)}
                Text(preset?.title ?? studioText("原始","Original")).font(.caption2).lineLimit(1)
            }.padding(3).frame(minWidth:64,minHeight:55)
                .background(ink.opacity(selected ? 0.10:0),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain)
            .accessibilityIdentifier("material-preset-"+(preset?.rawValue ?? "original"))
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
}


/// Grading is applied to source alpha pixels, never to a colored outline.
/// Reuse the existing export-quality shader math; bounded cache keys include
/// content address, resolution and mask/trim so changing an object is local.
@MainActor enum JournalStickerGradeRaster {
    private static let cache:NSCache<NSString,UIImage> = {
        let value=NSCache<NSString,UIImage>();value.totalCostLimit=24_000_000;return value
    }()
    static func apply(_ image:UIImage,layer:PersonalLayer,frameKey:String?=nil)->UIImage {
        guard let filter=layer.stickerFilter,filter.valid,!filter.grade.isNeutral else{return image}
        let refinement=layer.refinement.flatMap{try? JSONEncoder().encode($0)}?.base64EncodedString() ?? ""
        let source: String = frameKey ?? layer.sticker
        let width: String = String(Double(image.size.width))
        let height: String = String(Double(image.size.height))
        let scale: String = String(Double(image.scale))
        let trim: String = String(describing: layer.templateStickerTrim)
        let preset: String = filter.preset.rawValue
        let intensity: String = String(filter.intensity)
        let fields: [String] = [source, width, height, scale, trim, refinement, preset, intensity]
        let key = fields.joined(separator: "|") as NSString
        if let found=cache.object(forKey:key){return found}
        guard let graded=try? JournalGradeRaster.apply(image,grade:filter.grade) else{return image}
        cache.setObject(graded,forKey:key,cost:(graded.cgImage?.bytesPerRow ?? 0)*(graded.cgImage?.height ?? 0))
        return graded
    }
}
