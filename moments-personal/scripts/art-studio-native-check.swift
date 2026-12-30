import Foundation
@main struct Check {
    static func fixture(width w:Int,height h:Int)->[UInt8]{
        var out=[UInt8](repeating:0,count:w*h*4)
        for y in 0..<h {
            for x in 0..<w {
                let i=(y*w+x)*4
                let dx=(Float(x)+0.5)/Float(w)-0.5
                let dy=(Float(y)+0.5)/Float(h)-0.5
                let inside=dx*dx+dy*dy < 0.20
                let a=inside ? (x%13==0 ? 128:255):0
                let r=32+x*190/max(1,w)
                let g=42+y*170/max(1,h)
                let b=120+(x+y)%90
                out[i]=UInt8(r*a/255)
                out[i+1]=UInt8(g*a/255)
                out[i+2]=UInt8(b*a/255)
                out[i+3]=UInt8(a)
            }
        }
        return out
    }
    static func valid(_ output:[UInt8],_ input:[UInt8]) {
        precondition(output.count==input.count)
        for i in stride(from:0,to:output.count,by:4){let a=output[i+3];precondition(a<=input[i+3] && output[i]<=a && output[i+1]<=a && output[i+2]<=a)}
    }
    static func checkBoundaryCases() throws {
        // Coverage may be missed entirely by a reduced bilinear analysis grid.
        // Exercise opaque, translucent, disconnected and extreme aspect masks,
        // including a pixel at (3,3) missed by the 1600 -> 448 reduction.
        let boundaryCases:[(Int,Int,Int)] = [(64,64,0),(64,32,1),(1600,1,0),(1,1600,0),(1600,960,2),(1600,960,3),(1600,960,4),(96,72,5)]
        for (bw,bh,mode) in boundaryCases {
            var boundary=[UInt8](repeating:0,count:bw*bh*4)
            for y in 0..<bh {for x in 0..<bw {
                let i=(y*bw+x)*4
                let a:Int
                switch mode {
                case 1:a=18
                case 2:a=x==1 && y==1 ? 255:0
                case 3:a=x==3 && y==3 ? 255:0
                case 4:a=x==1 ? 255:0
                case 5:
                    let left=x<20 && y<20
                    let right=x>60 && y>45
                    a=(left || right) ? 255:0
                default:a=255
                }
                boundary[i]=UInt8(175*a/255);boundary[i+1]=UInt8(88*a/255);boundary[i+2]=UInt8(121*a/255);boundary[i+3]=UInt8(a)
            }}
            for medium in ArtStudioMedium.allCases {
                let result=try ArtStudioNativeRenderer.render(boundary,width:bw,height:bh,medium:medium)
                valid(result,boundary)
                precondition(stride(from:3,to:result.count,by:4).contains(where:{result[$0]>0}))
                if mode==3 {let i=(3*bw+3)*4+3;precondition(result[i]==255)}
            }
        }
        print("PASS 40 edge cases, including sparse downsample coverage")
    }
    static func main() async throws {
        let w=96,h=72,input=fixture(width:w,height:h),start=Date();var outputs=Set<Data>()
        for medium in ArtStudioMedium.allCases{
            let result=try ArtStudioNativeRenderer.render(input,width:w,height:h,medium:medium),again=try ArtStudioNativeRenderer.render(input,width:w,height:h,medium:medium);valid(result,input);precondition(result==again && result != input);outputs.insert(Data(result));print("preview",medium.rawValue,"passed")
        };precondition(outputs.count==5)
        let hd=fixture(width:1600,height:960)
        for medium in ArtStudioMedium.allCases{let t=Date(),result=try ArtStudioNativeRenderer.render(hd,width:1600,height:960,medium:medium);valid(result,hd);let center=(480*1600+800)*4+3;precondition(result[center]==hd[center]);print("HD",medium.rawValue,Date().timeIntervalSince(t),"s")}
        for medium in ArtStudioMedium.allCases{valid(try ArtStudioNativeRenderer.render([127,0,0,127],width:1,height:1,medium:medium),[127,0,0,127])}
        try checkBoundaryCases()
        let neutral=try ArtStudioColorGrade().apply(input,width:w,height:h);precondition(neutral==input)
        var grade=ArtStudioColorGrade();grade.brightness=Int.max;grade.temperature=Int.min;valid(try grade.apply(input,width:w,height:h),input)
        for field in 0..<6{for v in [-100,-30,30,100]{var g=ArtStudioColorGrade();switch field{case 0:g.brightness=v;case 1:g.contrast=v;case 2:g.saturation=v;case 3:g.temperature=v;case 4:g.tint=v;default:g.fade=v};let x=try g.apply(input,width:w,height:h);valid(x,input);for i in stride(from:3,to:x.count,by:4){precondition(x[i]==input[i])}}}
        do{_=try ArtStudioNativeRenderer.render([0],width:1,height:1,medium:.minimalLine);fatalError("invalid accepted")}catch ArtStudioPencilStage.Failure.invalid{}
        let job=Task{withUnsafeCurrentTask{$0?.cancel()};return try ArtStudioNativeRenderer.render(input,width:w,height:h,medium:.coloredPencil)}
        do{_=try await job.value;fatalError("cancel accepted")}catch is CancellationError{}
        print("PASS 5 distinct deterministic media, five HD renders, 1x1 translucency, 24 grades, invalid input, cancellation; total",Date().timeIntervalSince(start),"s")
    }
}
