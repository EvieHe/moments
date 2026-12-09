import Foundation

enum StickerArtStyle: String, CaseIterable, Hashable, Codable, Sendable {
    case pastel = "Oil Pastel", crayon = "Soft Crayon", gouache = "Retro Gouache"
    case minimalLine = "Minimal Line", handDrawInk = "Hand Draw Ink", coloredPencil = "Colored Pencil"
    case watercolor = "Watercolor", waxCrayon = "Wax Crayon", colorOnly = "Color only"
    static let legacyCases: [Self] = [.pastel,.crayon,.gouache]
    static var drawingCases: [Self] { allCases.filter{$0 != .colorOnly} }
    var medium: ArtStudioMedium? {
        switch self {
        case .minimalLine: return .minimalLine
        case .handDrawInk: return .handDrawInk
        case .coloredPencil: return .coloredPencil
        case .watercolor: return .watercolor
        case .waxCrayon: return .waxCrayon
        default: return nil
        }
    }
}

enum StickerArtTone: String, CaseIterable, Hashable, Codable, Sendable {
    case warm = "Warm Bread", quiet = "Quiet Diary", forest = "Forest Studio"
    case natural = "Natural", cream = "Cream Linen", rose = "Dusty Rose", sage = "Olive Mist"
    case cool = "Blue Hour", monochrome = "Monochrome"
    static let legacyCases: [Self] = [.warm,.quiet,.forest]
    var colorGrade: ArtStudioColorGrade {
        switch self {
        case .natural: return .init()
        case .warm: return .init(brightness:3,contrast:-8,saturation:-9,temperature:20,tint:2,fade:8)
        case .quiet: return .init(brightness:4,contrast:-10,saturation:-23,temperature:1,tint:7,fade:10)
        case .forest: return .init(brightness:0,contrast:-5,saturation:-14,temperature:3,tint:-13,fade:6)
        case .cream: return .init(brightness:9,contrast:-18,saturation:-27,temperature:14,tint:2,fade:14)
        case .rose: return .init(brightness:4,contrast:-13,saturation:-22,temperature:5,tint:19,fade:10)
        case .sage: return .init(brightness:3,contrast:-13,saturation:-30,temperature:6,tint:-21,fade:9)
        case .cool: return .init(brightness:-3,contrast:5,saturation:-17,temperature:-23,tint:5,fade:6)
        case .monochrome: return .init(contrast:9,saturation:-100)
        }
    }
}

struct StickerArtRecipe: Hashable, Codable, Sendable {
    var style: StickerArtStyle = .pastel
    var tone: StickerArtTone = .quiet
    var customGrade: ArtStudioColorGrade? = nil
    var isLegacy: Bool {
        StickerArtStyle.legacyCases.contains(style) && StickerArtTone.legacyCases.contains(tone) && customGrade == nil
    }
    var isIdentityColor: Bool {
        style == .colorOnly && tone == .natural && (customGrade?.isNeutral ?? true)
    }
    var cacheKey: String {
        let base = style.rawValue + "|" + tone.rawValue
        return customGrade.map { base + "|" + $0.cacheKey } ?? base
    }
    func finish(_ bytes:[UInt8],width:Int,height:Int,applyTone:Bool)throws->[UInt8] {
        let toned=applyTone ? try tone.colorGrade.apply(bytes,width:width,height:height) : bytes
        return try (customGrade ?? .init()).apply(toned,width:width,height:height)
    }
}

enum StickerArtError: LocalizedError {
    case invalid, empty, encoding
    var errorDescription: String? { "Unable to render this sticker. Try again." }
}

/// The exact shipping pigment math, independent of ImageIO/UIKit.
enum StickerArtKernel {
    private struct RGB {
        var r: Float
        var g: Float
        var b: Float
        var gray: Float { 0.2126*r+0.7152*g+0.0722*b }
        func mixed(_ other: RGB, _ a: Float) -> RGB {
            RGB(r:r+(other.r-r)*a,g:g+(other.g-g)*a,b:b+(other.b-b)*a)
        }
        func distance(_ o: RGB) -> Float {
            let x=r-o.r,y=g-o.g,z=b-o.b
            return x*x+y*y+z*z
        }
        func offset(_ v: Float) -> RGB { RGB(r:r+v,g:g+v,b:b+v) }
    }
    // D65 CIELAB for perceptual palette assignment, evaluated once per sample.
    private struct Lab {
        let l: Float
        let a: Float
        let b: Float
        init(_ rgb: RGB) {
            func linear(_ v: Float) -> Float {
                let x = min(1, max(0, v))
                return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
            }
            func f(_ v: Float) -> Float {
                v > 0.008856 ? pow(v, 1.0 / 3.0) : 7.787 * v + 16.0 / 116.0
            }
            let r = linear(rgb.r), g = linear(rgb.g), b = linear(rgb.b)
            let x = f((0.4124564*r + 0.3575761*g + 0.1804375*b) / 0.95047)
            let y = f(0.2126729*r + 0.7151522*g + 0.0721750*b)
            let z = f((0.0193339*r + 0.1191920*g + 0.9503041*b) / 1.08883)
            self.l = 116*y - 16
            self.a = 500*(x-y)
            self.b = 200*(y-z)
        }
        func distance(_ other: Lab) -> Float {
            let dl = l-other.l, da = a-other.a, db = b-other.b
            return dl*dl + da*da + db*db
        }
    }
    private struct Random {
        var state: UInt64 = 0x8bf1947ac106d35d
        mutating func next() -> Float {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return Float(state & 0x00ffffff)/16777216
        }
        mutating func signed() -> Float { next()*2-1 }
    }
    struct Raster {
        let width:Int
        let height:Int
        var bytes:[UInt8]
    }
    private struct Preset {
        let colors:Int
        let saturation:Float
        let radii:[Float]
        let width:Float
        let opacity:Float
        let grain:Float
    }
    private static func preset(_ style:StickerArtStyle) -> Preset {
        switch style {
        case .pastel: return .init(colors:14,saturation:1.03,radii:[23,12,5],width:0.72,opacity:0.76,grain:0.15)
        case .crayon: return .init(colors:17,saturation:0.85,radii:[18,9,3],width:0.34,opacity:0.68,grain:0.25)
        case .gouache: return .init(colors:9,saturation:0.91,radii:[29,15,7],width:0.94,opacity:0.91,grain:0.075)
        default: return .init(colors:14,saturation:1.03,radii:[23,12,5],width:0.72,opacity:0.76,grain:0.15)
        }
    }
    private static func clamp(_ v:Float,_ a:Float=0,_ b:Float=1)->Float { min(b,max(a,v)) }
    private static func grade(_ c:RGB,recipe:StickerArtRecipe,preset:Preset)->RGB {
        // Preserve hue relationships; compress extremes, not a monochrome tint.
        let l=c.gray
        let legacyTone=StickerArtTone.legacyCases.contains(recipe.tone)
        let sat:Float = preset.saturation * (legacyTone ? (recipe.tone == .quiet ? 0.78 : recipe.tone == .warm ? 0.91 : 0.89):1)
        let neutral=RGB(r:l,g:l,b:l)
        var t=neutral.mixed(c,sat)
        t=RGB(r:0.90*t.r+0.052,g:0.90*t.g+0.052,b:0.90*t.b+0.052)
        switch recipe.tone {
        case .warm: t.r+=0.022; t.g+=0.010; t.b-=0.018
        case .quiet: t.r+=0.010; t.g-=0.006; t.b+=0.008
        case .forest: t.r-=0.010; t.g+=0.013; t.b-=0.006
        default: break
        }
        return RGB(r:clamp(t.r),g:clamp(t.g),b:clamp(t.b))
    }
    private static func color(_ bytes:[UInt8],_ i:Int)->RGB {
        let a=max(Float(bytes[i+3]),1)
        return RGB(r:clamp(Float(bytes[i])/a),g:clamp(Float(bytes[i+1])/a),b:clamp(Float(bytes[i+2])/a))
    }
    static func analysisSize(width w:Int,height h:Int)->(Int,Int) {
        let reduction=min(1,Float(360)/Float(max(w,h)))
        let sw=max(1,Int((Float(w)*reduction).rounded())),sh=max(1,Int((Float(h)*reduction).rounded()))
        return (sw,sh)
    }
    static func paint(original:Raster,small:Raster,recipe:StickerArtRecipe)throws->[UInt8] {
        let w=original.width,h=original.height,sw=small.width,sh=small.height
        guard w>0,h>0,w<=1600,h<=1600,sw>0,sh>0,sw<=360,sh<=360,
              original.bytes.count==w*h*4,small.bytes.count==sw*sh*4,
              stride(from:3,to:original.bytes.count,by:4).contains(where:{original.bytes[$0]>0}) else {throw StickerArtError.empty}
        if recipe.style == .colorOnly {return try recipe.finish(original.bytes,width:w,height:h,applyTone:true)}
        if let medium=recipe.style.medium {
            let rendered=try ArtStudioNativeRenderer.render(original.bytes,width:w,height:h,medium:medium)
            return try recipe.finish(rendered,width:w,height:h,applyTone:true)
        }
        let p=preset(recipe.style)
        // The straight-alpha conversion depends only on the input pixel.
        // Compute it once instead of repeating 25 divisions per neighborhood.
        let smallColors=(0..<(sw*sh)).map{color(small.bytes,$0*4)}
        let paper=RGB(r:0.965,g:0.946,b:0.906)
        var smooth=[RGB](repeating:paper,count:sw*sh)
        var valid=[Bool](repeating:false,count:sw*sh)
        // Alpha-aware colour averaging: do not pull black from transparency.
        for y in 0..<sh {
            try Task.checkCancellation()
            for x in 0..<sw {
                let i=y*sw+x
                guard small.bytes[i*4+3]>0 else { continue }
                valid[i]=true
                let center=smallColors[i]
                var sum=RGB(r:0,g:0,b:0),weight:Float=0
                for yy in max(0,y-2)...min(sh-1,y+2) {
                    for xx in max(0,x-2)...min(sw-1,x+2) {
                        let j=(yy*sw+xx)*4
                        let a=Float(small.bytes[j+3])/255
                        let sample=smallColors[j/4]
                        let f=a/(1+sample.distance(center)*18)
                        sum.r+=sample.r*f;sum.g+=sample.g*f;sum.b+=sample.b*f;weight+=f
                    }
                }
                smooth[i]=grade(weight>0 ? RGB(r:sum.r/weight,g:sum.g/weight,b:sum.b/weight):center,recipe:recipe,preset:p)
            }
        }
        let ids=valid.indices.filter{valid[$0]}
        guard !ids.isEmpty else { throw StickerArtError.empty }
        // Deterministic per-image palette. Sorted lightness seeds followed by
        // bounded perceptual clustering, with no external learned data.
        let samples=stride(from:0,to:ids.count,by:max(1,ids.count/3500)).map{smooth[ids[$0]]}.sorted{$0.gray<$1.gray}
        let k=min(p.colors,samples.count)
        let sampleCount=samples.count
        var palette=(0..<k).map { index -> RGB in
            let position=(index*sampleCount+sampleCount/2)/k
            return samples[min(sampleCount-1,position)]
        }
        let sampleLabs = samples.map { Lab($0) }
        var paletteLabs = palette.map { Lab($0) }
        func nearest(_ c:Lab,_ centers:[Lab])->Int {
            var best=0,d=Float.greatestFiniteMagnitude
            for i in centers.indices { let q=c.distance(centers[i]);if q<d {d=q;best=i} }
            return best
        }
        for _ in 0..<6 {
            try Task.checkCancellation()
            var sums=[RGB](repeating:.init(r:0,g:0,b:0),count:k),counts=[Int](repeating:0,count:k)
            for (index,c) in samples.enumerated() { let j=nearest(sampleLabs[index],paletteLabs);sums[j].r+=c.r;sums[j].g+=c.g;sums[j].b+=c.b;counts[j]+=1 }
            for j in 0..<k where counts[j]>0 { let n=Float(counts[j]);palette[j]=RGB(r:sums[j].r/n,g:sums[j].g/n,b:sums[j].b/n) }
            paletteLabs = palette.map { Lab($0) }
        }
        var target=smooth
        for i in ids {
            let c=smooth[i],q=palette[nearest(Lab(c),paletteLabs)]
            target[i]=c.mixed(q,recipe.style == .gouache ? 0.94:0.79)
        }
        // Use normalized coordinates for the same mark scale at preview/save.
        let columns=(0..<w).map{min(sw-1,$0*sw/w)}
        let rows=(0..<h).map{min(sh-1,$0*sh/h)*sw}
        func sampleIndex(_ x:Int,_ y:Int)->Int { rows[y]+columns[x] }
        func sample(_ x:Int,_ y:Int)->RGB {
            let j=sampleIndex(x,y)
            if valid[j] { return target[j] }
            let c=grade(color(original.bytes,(y*w+x)*4),recipe:recipe,preset:p)
            return palette[nearest(Lab(c),paletteLabs)]
        }
        var canvas=[RGB](repeating:paper,count:w*h)
        var random=Random()
        // Flat underpainting on blank paper; all pigment comes from the
        // reduced region palette, never by compositing the original photo.
        for y in 0..<h {
            try Task.checkCancellation()
            for x in 0..<w where original.bytes[(y*w+x)*4+3]>0 {
                let c=sample(x,y)
                canvas[y*w+x]=paper.mixed(c,recipe.style == .crayon ? 0.76:0.91)
            }
        }
        let scale=Float(max(w,h))/480
        for base in p.radii {
            let radius=max(1.5,base*scale)
            let step=max(2,Int(radius*0.85))
            for y0 in stride(from:0,to:h,by:step) {
                try Task.checkCancellation()
                for x0 in stride(from:0,to:w,by:step) {
                    let x=min(w-1,x0+Int(random.next()*Float(step))),y=min(h-1,y0+Int(random.next()*Float(step)))
                    guard original.bytes[(y*w+x)*4+3]>12 else {continue}
                    let j=sampleIndex(x,y),sx=j%sw,sy=j/sw
                    let gx=target[sy*sw+min(sw-1,sx+1)].gray-target[sy*sw+max(0,sx-1)].gray
                    let gy=target[min(sh-1,sy+1)*sw+sx].gray-target[max(0,sy-1)*sw+sx].gray
                    let angle:Float=(abs(gx)+abs(gy)>0.015 ? atan2(gy,gx)+Float.pi/2 : random.next()*Float.pi)+random.signed()*0.20
                    let c=cos(angle),s=sin(angle)
                    let a=radius*(1.05+random.next()*0.35),b=max(1,radius*p.width)
                    let pad=Int(ceil(a+2))
                    let pigment=sample(x,y).offset(random.signed()*0.035)
                    let bounds=StickerArtStrokeBounds(major:a,minor:b,cosine:c,sine:s,pad:pad)
                    for yy in max(0,y-pad)...min(h-1,y+pad) {
                        guard let row=bounds.row(yy-y) else {continue}
                        let left=max(0,x+row.lowerBound),right=min(w-1,x+row.upperBound)
                        guard left<=right else {continue}
                        for xx in left...right {
                            let i=yy*w+xx
                            guard original.bytes[i*4+3]>0 else {continue}
                            let dx=Float(xx-x),dy=Float(yy-y)
                            let u=(c*dx+s*dy)/a,v=(-s*dx+c*dy)/b
                            let d=u*u+v*v
                            guard d<1.16 else {continue}
                            let tooth=random.next()
                            let edge=clamp((1-d+(tooth-0.5)*0.22)*3)
                            let ridge:Float=recipe.style == .crayon ? 0.48+0.52*abs(sin(v*9)):1
                            let affinity=1/(1+sample(xx,yy).distance(pigment)*12)
                            let amount=edge*ridge*p.opacity*affinity*(1-tooth*p.grain)
                            canvas[i]=canvas[i].mixed(pigment,amount)
                        }
                    }
                }
            }
        }
        var output=original.bytes
        for y in 0..<h {
            try Task.checkCancellation()
            for x in 0..<w {
                let i=y*w+x,a=Float(original.bytes[i*4+3])/255
                // Dry pigment gaps at pixel scale; retain decoded alpha exactly.
                let n=random.next(),g=random.signed()
                let c=canvas[i].mixed(paper,max(0,n-0.58)*p.grain*2).offset(g*p.grain*0.09)
                output[i*4]=UInt8((clamp(c.r)*a*255).rounded())
                output[i*4+1]=UInt8((clamp(c.g)*a*255).rounded())
                output[i*4+2]=UInt8((clamp(c.b)*a*255).rounded())
            }
        }
        try Task.checkCancellation()
        return try recipe.finish(output,width:w,height:h,applyTone:!StickerArtTone.legacyCases.contains(recipe.tone))
    }
}
