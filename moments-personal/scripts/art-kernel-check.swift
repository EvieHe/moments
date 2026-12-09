import Foundation

@main struct ArtKernelCheck {
    static func main() async throws {
        let w=96,h=72
        var bytes=[UInt8](repeating:0,count:w*h*4)
        for y in 0..<h {for x in 0..<w {
            let i=(y*w+x)*4
            let dx=x-48,dy=y-36
            let alpha:Int = dx*dx+dy*dy<900 && (dx-8)*(dx-8)+(dy-4)*(dy-4)>64 ? (x%11==0 ? 127:255):0
            bytes[i]=UInt8((x*2+20)*alpha/255)
            bytes[i+1]=UInt8((y*3+12)*alpha/255)
            bytes[i+2]=UInt8((x+y+40)*alpha/255)
            bytes[i+3]=UInt8(alpha)
        }}
        let input=StickerArtKernel.Raster(width:w,height:h,bytes:bytes)
        var outputs=Set<Data>()
        for style in StickerArtStyle.legacyCases {for tone in StickerArtTone.legacyCases {
            let recipe=StickerArtRecipe(style:style,tone:tone)
            let result=try StickerArtKernel.paint(original:input,small:input,recipe:recipe)
            let repeatResult=try StickerArtKernel.paint(original:input,small:input,recipe:recipe)
            precondition(result==repeatResult && result != bytes && result.count==bytes.count)
            for i in stride(from:0,to:bytes.count,by:4) {
                precondition(result[i+3]==bytes[i+3])
                precondition(result[i]<=result[i+3] && result[i+1]<=result[i+3] && result[i+2]<=result[i+3])
            }
            precondition(outputs.insert(Data(result)).inserted)
        }}
        precondition(outputs.count==9)
        let empty=StickerArtKernel.Raster(width:1,height:1,bytes:[0,0,0,0])
        do {_=try StickerArtKernel.paint(original:empty,small:empty,recipe:.init());fatalError("Accepted empty raster")} catch StickerArtError.empty {}
        let invalid=StickerArtKernel.Raster(width:96,height:72,bytes:[0])
        do {_=try StickerArtKernel.paint(original:invalid,small:input,recipe:.init());fatalError("Accepted invalid buffer")} catch StickerArtError.empty {}
        let canceled=Task {
            withUnsafeCurrentTask{$0?.cancel()}
            return try StickerArtKernel.paint(original:input,small:input,recipe:.init())
        }
        do {_=try await canceled.value;fatalError("Accepted canceled render")} catch is CancellationError {}
        let hd=StickerArtKernel.analysisSize(width:1600,height:960)
        precondition(hd.0==360 && hd.1==216)
        print("PASS: 9 distinct deterministic recipes, exact alpha, premultiplication, empty/invalid rejection, cancellation and HD analysis size")
    }
}
