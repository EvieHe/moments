import Foundation

/// Integer parameters are stable for persistence, equality and cache keys.
struct StickerArtColorGrade: Codable, Hashable, Sendable {
    var brightness = 0
    var contrast = 0
    var saturation = 0
    var temperature = 0
    var tint = 0
    var fade = 0

    var isNeutral: Bool { self == .init() }
    var cacheKey: String { [brightness, contrast, saturation, temperature, tint, fade].map(String.init).joined(separator: ",") }
    private func unit(_ value: Int) -> Float { Float(min(100, max(-100, value))) / 100 }
    func apply(_ pixels: [UInt8], width: Int, height: Int) throws -> [UInt8] {
        guard (1...1600).contains(width), (1...1600).contains(height), pixels.count == width * height * 4 else { throw StickerArtExtensionError.invalid }
        try Task.checkCancellation()
        if isNeutral { return pixels }
        let b = unit(brightness) * 0.25, c = 1 + unit(contrast) * 0.65
        let s = 1 + unit(saturation), t = unit(temperature) * 0.16, m = unit(tint) * 0.12
        let f = max(0, unit(fade)) * 0.32
        var out = pixels
        func channel(_ value: Float, _ shift: Float, _ gray: Float, _ alpha: Float) -> UInt8 {
            let chroma = gray + (value - gray) * s
            let v = ((chroma - 0.5) * c + 0.5 + b + shift) * (1 - f) + f * 0.5
            return UInt8((min(1, max(0, v)) * alpha).rounded())
        }
        for y in 0..<height {
            try Task.checkCancellation()
            for x in 0..<width {
                let i = (y * width + x) * 4, a = Float(pixels[i+3])
                guard a > 0 else { out[i] = 0; out[i+1] = 0; out[i+2] = 0; continue }
                let r = Float(pixels[i])/a, g = Float(pixels[i+1])/a, blue = Float(pixels[i+2])/a
                let gray = r*0.2126 + g*0.7152 + blue*0.0722
                out[i] = channel(r, t + m*0.5, gray, a)
                out[i+1] = channel(g, -m, gray, a)
                out[i+2] = channel(blue, -t + m*0.5, gray, a)
            }
        }
        return out
    }
}

enum StickerArtDrawing: String, CaseIterable, Sendable {
    case graphite, coloredPencil, inkWash, journalInk
}
enum StickerArtExtensionError: Error { case invalid }

/// Bounded, deterministic non-photorealistic rendering on premultiplied RGBA.
/// Analysis is small; output keeps exact decoded alpha and raster dimensions.
enum StickerArtExtendedKernel {
    private struct RGB {
        var r: Float; var g: Float; var b: Float
        var gray: Float { r*0.2126 + g*0.7152 + b*0.0722 }
        func mix(_ other: RGB, _ t: Float) -> RGB { .init(r:r+(other.r-r)*t,g:g+(other.g-g)*t,b:b+(other.b-b)*t) }
        func distance(_ other: RGB) -> Float { let x=r-other.r,y=g-other.g,z=b-other.b; return x*x+y*y+z*z }
        func quantized(_ n: Float) -> RGB { .init(r:(r*n).rounded()/n,g:(g*n).rounded()/n,b:(b*n).rounded()/n) }
    }
    private static func clamp(_ x: Float) -> Float { min(1,max(0,x)) }
    private static func noise(_ x: Int,_ y: Int) -> Float {
        var z = UInt32(truncatingIfNeeded: x) &* 0x9e3779b9 ^ UInt32(truncatingIfNeeded: y) &* 0x85ebca6b
        z ^= z >> 16; z = z &* 0x7feb352d; z ^= z >> 15
        return Float(z & 65535)/65535
    }
    static func render(_ pixels:[UInt8], width w:Int, height h:Int, analysis:[UInt8], analysisWidth sw:Int, analysisHeight sh:Int, drawing:StickerArtDrawing) throws -> [UInt8] {
        guard (1...1600).contains(w),(1...1600).contains(h),(1...360).contains(sw),(1...360).contains(sh),pixels.count==w*h*4,analysis.count==sw*sh*4 else { throw StickerArtExtensionError.invalid }
        try Task.checkCancellation()
        let paper=RGB(r:0.98,g:0.961,b:0.922), ink=RGB(r:0.16,g:0.13,b:0.105)
        let colors=(0..<(sw*sh)).map { i -> RGB in
            let j=i*4,a=Float(analysis[j+3]); guard a>0 else { return paper }
            return .init(r:clamp(Float(analysis[j])/a),g:clamp(Float(analysis[j+1])/a),b:clamp(Float(analysis[j+2])/a))
        }
        var smooth=colors
        for y in 0..<sh {
            try Task.checkCancellation()
            for x in 0..<sw {
                let i=y*sw+x,center=colors[i]; guard analysis[i*4+3]>0 else { continue }
                var r:Float=0,g:Float=0,b:Float=0,total:Float=0
                for yy in max(0,y-2)...min(sh-1,y+2) {
                    for xx in max(0,x-2)...min(sw-1,x+2) {
                        let j=yy*sw+xx, a=Float(analysis[j*4+3])/255, sample=colors[j]
                        let weight=a/(1+center.distance(sample)*18)
                        r += sample.r*weight;g += sample.g*weight;b += sample.b*weight;total += weight
                    }
                }
                if total>0 { smooth[i] = .init(r:r/total,g:g/total,b:b/total) }
            }
        }
        var edge=[Float](repeating:0,count:sw*sh)
        for y in 0..<sh {
            try Task.checkCancellation()
            for x in 0..<sw {
                let i=y*sw+x; guard analysis[i*4+3]>0 else { continue }
                let center=smooth[i]
                func neighbor(_ xx:Int,_ yy:Int)->RGB {
                    let j=min(sh-1,max(0,yy))*sw+min(sw-1,max(0,xx)); return analysis[j*4+3]>0 ? smooth[j]:center
                }
                let gx=neighbor(x+1,y).distance(neighbor(x-1,y)),gy=neighbor(x,y+1).distance(neighbor(x,y-1))
                edge[i]=clamp((sqrt(gx+gy)-0.045)*2.6)
            }
        }
        var out=pixels
        let normalized=480/Float(max(w,h))
        for y in 0..<h {
            try Task.checkCancellation()
            for x in 0..<w {
                let i=(y*w+x)*4,a=Float(pixels[i+3]); guard a>0 else { out[i]=0;out[i+1]=0;out[i+2]=0;continue }
                let px=Float(x)*Float(sw-1)/Float(max(1,w-1)),py=Float(y)*Float(sh-1)/Float(max(1,h-1))
                let ix=Int(px),iy=Int(py),jx=min(sw-1,ix+1),jy=min(sh-1,iy+1),u=px-Float(ix),v=py-Float(iy)
                let p=iy*sw+ix,q=iy*sw+jx,r=jy*sw+ix,s=jy*sw+jx
                // For partially covered edge samples, prefer the actual straight pixel.
                let actual=RGB(r:clamp(Float(pixels[i])/a),g:clamp(Float(pixels[i+1])/a),b:clamp(Float(pixels[i+2])/a))
                func sample(_ j:Int)->RGB { analysis[j*4+3]>0 ? smooth[j]:actual }
                let base=sample(p).mix(sample(q),u).mix(sample(r).mix(sample(s),u),v)
                let line=(edge[p]*(1-u)+edge[q]*u)*(1-v)+(edge[r]*(1-u)+edge[s]*u)*v
                let nx=Float(x)*normalized,ny=Float(y)*normalized
                let grain=noise(Int(nx*2),Int(ny*2)), jitter=(grain-0.5)*0.7
                let hatch=1-clamp(abs(sin((nx+ny*0.72+jitter)*1.15))*3.1)
                let cross=1-clamp(abs(sin((nx*0.73-ny+jitter)*0.91))*3.4)
                let shade=clamp(1-base.gray)
                let hatching=clamp(hatch*shade*0.68+cross*max(0,shade-0.34)*0.62)
                var result=paper
                switch drawing {
                case .graphite:
                    let graphite=RGB(r:0.23,g:0.23,b:0.22)
                    result=paper.mix(graphite,clamp(shade*0.34+hatching+line*0.76+(grain-0.5)*0.09))
                case .coloredPencil:
                    let pigment=base.mix(.init(r:base.gray,g:base.gray,b:base.gray),0.14)
                    result=paper.mix(pigment,clamp(0.51+hatching*0.48+(grain-0.5)*0.23)).mix(ink,clamp(line*0.42))
                case .inkWash:
                    let pigment=base.quantized(13).mix(base,0.4)
                    let wash=0.66+(grain-0.5)*0.13+0.09*sin(nx*0.05+ny*0.09)
                    result=paper.mix(pigment,clamp(wash)).mix(ink,clamp(line*0.71))
                case .journalInk:
                    let pigment=base.quantized(7).mix(base,0.23)
                    result=paper.mix(pigment,clamp(0.82+(grain-0.5)*0.09)).mix(ink,clamp(line*0.92))
                }
                out[i]=UInt8((clamp(result.r)*a).rounded());out[i+1]=UInt8((clamp(result.g)*a).rounded());out[i+2]=UInt8((clamp(result.b)*a).rounded())
            }
        }
        try Task.checkCancellation()
        return out
    }
}
