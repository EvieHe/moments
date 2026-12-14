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
