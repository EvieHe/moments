import Foundation
@main struct Check {
    static func main() throws {
        let w=96,h=72
        var bytes=[UInt8](repeating:0,count:w*h*4)
        for y in 0..<h { for x in 0..<w {
            let i=(y*w+x)*4,dx=x-48,dy=y-36
            let a=dx*dx+dy*dy<900 && (dx-8)*(dx-8)+(dy-4)*(dy-4)>64 ? (x%11==0 ? 127:255):0
            bytes[i]=UInt8((30+x*2)*a/255);bytes[i+1]=UInt8((35+y*2)*a/255);bytes[i+2]=UInt8((150+((x+y)%70))*a/255);bytes[i+3]=UInt8(a)
        }}
        func validate(_ v:[UInt8]) { precondition(v.count==bytes.count);for i in stride(from:0,to:v.count,by:4) {precondition(v[i+3]==bytes[i+3]);precondition(v[i]<=v[i+3] && v[i+1]<=v[i+3] && v[i+2]<=v[i+3])} }
        var outputs=Set<Data>()
        for drawing in StickerArtDrawing.allCases {
            let a=try StickerArtExtendedKernel.render(bytes,width:w,height:h,analysis:bytes,analysisWidth:w,analysisHeight:h,drawing:drawing)
            let b=try StickerArtExtendedKernel.render(bytes,width:w,height:h,analysis:bytes,analysisWidth:w,analysisHeight:h,drawing:drawing)
            precondition(a==b && a != bytes);validate(a);outputs.insert(Data(a))
        }
        precondition(outputs.count==4)
        let identity=try StickerArtColorGrade().apply(bytes,width:w,height:h);precondition(identity==bytes)
        let neutral=StickerArtColorGrade();let saved=try JSONEncoder().encode(neutral);let decoded=try JSONDecoder().decode(StickerArtColorGrade.self,from:saved);precondition(decoded==neutral)
        for field in 0..<6 { for value in [-100,-30,30,100] {
            var grade=StickerArtColorGrade();switch field {case 0:grade.brightness=value;case 1:grade.contrast=value;case 2:grade.saturation=value;case 3:grade.temperature=value;case 4:grade.tint=value;default:grade.fade=value}
            let result=try grade.apply(bytes,width:w,height:h);validate(result);if field != 5 || value > 0 {precondition(result != bytes)}
        }}
        var extreme=StickerArtColorGrade();extreme.brightness=Int.max;extreme.temperature=Int.min;validate(try extreme.apply(bytes,width:w,height:h))
        do { _=try StickerArtExtendedKernel.render([0],width:w,height:h,analysis:bytes,analysisWidth:w,analysisHeight:h,drawing:.graphite);fatalError("accepted invalid") } catch StickerArtExtensionError.invalid {}
        let tiny=try StickerArtExtendedKernel.render([127,0,0,127],width:1,height:1,analysis:[127,0,0,127],analysisWidth:1,analysisHeight:1,drawing:.graphite);precondition(tiny.count==4 && tiny[3]==127)
        print("PASS: 4 deterministic distinct drawings, 24 color settings, exact alpha, premultiplication, identity, Codable, bounds, invalid buffer and 1x1")
    }
}
