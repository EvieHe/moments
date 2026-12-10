import Foundation

/// Deterministic, bounded silhouette packing on a 340pt logical page.
/// Masks sample the actual alpha footprint; unknown/cropped art uses a
/// conservative rectangle. No persistent mutations or media decoding here.
enum CompositionV3Packing {
    typealias Preset = CompositionV3Planner.Preset
    typealias Style = CompositionV3Planner.Style
    struct Input: Sendable {
        var size: CGSize // unrotated size at scale 1
        var angle: Double = 0
        var shape: ObjectAtlasShape? = nil
        var padding: CGFloat = 0 // outline/shadow, conservative logical points
    }
    struct Placement: Equatable, Sendable {
        let index: Int
        let section: Int
        let center: CGPoint
        let scale: CGFloat
        let angle: Double
        let bounds: CGRect
    }
    struct Section: Equatable, Sendable {
        let top: CGFloat
        let height: CGFloat
        let count: Int
    }
    struct Plan: Equatable, Sendable {
        let placements: [Placement]
        let sections: [Section]
    }
    struct Anchor {
        let x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat
        let angle: Double
        init(_ x: CGFloat,_ y: CGFloat,_ w: CGFloat,_ h: CGFloat,_ angle: Double = 0) {
            self.x=x;self.y=y;self.w=w;self.h=h;self.angle=angle
        }
    }
    static let width: CGFloat = 340
    private static let cell: CGFloat = 4.25
    private static let stride = 256
    static func capacity(_ style: Style, preset: Preset?) -> Int {
        preset?.capacity ?? (style == .scatter ? 6 : style == .focus ? 5 : 12)
    }
    static func overlap(_ style:Style, preset:Preset?) -> Double {
        if preset == .objectStory {return 0.12}
        if preset == .moodboard {return 0.14}
        return preset == nil && style == .collage ? 0.12 : 0
    }
    static func plan(_ inputs:[Input], style:Style, preset:Preset?=nil, height:CGFloat=340*4/3,
                     avoiding fixed:[CGRect]=[], variant:Int=0, density:Double=0.5, layoutOverride:Style?=nil, decorations:Bool=true) throws -> Plan {
        guard inputs.count <= 10_000, height.isFinite, (340...680).contains(height),
              (0...1000).contains(variant),density.isFinite,(0...1).contains(density),
              inputs.allSatisfy({ $0.size.width.isFinite && $0.size.height.isFinite && $0.size.width>0 && $0.size.height>0 && $0.angle.isFinite && $0.padding.isFinite && (0...40).contains($0.padding) && ($0.shape?.valid ?? true) }),
              fixed.allSatisfy({ !$0.isNull && !$0.isInfinite && $0.minX.isFinite && $0.minY.isFinite && $0.width.isFinite && $0.height.isFinite }) else {throw CompositionV3Planner.Failure.invalidInput}
        guard !inputs.isEmpty else { return Plan(placements:[],sections:[]) }
        let kind=layoutOverride ?? preset?.style ?? style
        let cap=capacity(kind,preset:preset)
        // Reduce per-section count only when the native minimum scale cannot fit.
        // Rebalance all sections (rather than a last orphan page) on each attempt.
        let candidates=Array(Set((1...cap).map{1+(inputs.count-1)/$0})).sorted()
        for pageCount in candidates {
            try Task.checkCancellation()
            let counts=(0..<pageCount).map{inputs.count/pageCount+($0<inputs.count%pageCount ? 1:0)}
            var output:[Placement]=[],sections:[Section]=[]
            var offset=0, top:CGFloat=0, failed=false
            for (section,n) in counts.enumerated() {
                try Task.checkCancellation()
                let chunk=Array(inputs[offset..<offset+n])
                var local:[Placement]?
                // Try current paper first. If a protected object prevents this
                // complete section from fitting, put it below that obstacle.
                let obstacles=fixed.filter{$0.intersects(CGRect(x:0,y:top,width:width,height:height))}
                local=arrange(chunk,style:kind,preset:preset,height:height,obstacles:obstacles.map{$0.offsetBy(dx:0,dy:-top)},variant:variant,density:density,override:layoutOverride != nil,decorations:decorations)
                if local == nil && !obstacles.isEmpty {
                    top=max(top, (obstacles.map(\.maxY).max() ?? top)+24)
                    for _ in 0...fixed.count {
                        let next=fixed.filter{$0.intersects(CGRect(x:0,y:top,width:width,height:height))}
                        if next.isEmpty {break}
                        top=max(top+4,(next.map(\.maxY).max() ?? top)+24)
                    }
                    local=arrange(chunk,style:kind,preset:preset,height:height,obstacles:fixed.map{$0.offsetBy(dx:0,dy:-top)},variant:variant,density:density,override:layoutOverride != nil,decorations:decorations)
                }
                guard let local,top+height<=339_976 else {failed=true;break}
                for p in local { output.append(Placement(index:offset+p.index,section:section,center:CGPoint(x:p.center.x,y:p.center.y+top),scale:p.scale,angle:p.angle,bounds:p.bounds.offsetBy(dx:0,dy:top))) }
                sections.append(Section(top:top,height:height,count:n))
                offset+=n;top+=height+16
            }
            if !failed && output.count == inputs.count {return Plan(placements:output,sections:sections)}
            // At most capacity different count distributions are useful. If an
            // isolated item cannot fit, do not spin over an enormous page list.
            if counts.max()==1 {break}
        }
        throw CompositionV3Planner.Failure.insufficientSpace
    }
    static func eventYs(_ count:Int,voyage:Bool)->[CGFloat] {
        guard count>0 else{return []}
        if count==1 {return [voyage ? 0.40:0.48]}
        let lo:CGFloat=voyage ? (count<=3 ? 0.25:0.19):(count<=3 ? 0.27:0.24)
        let hi:CGFloat=voyage ? (count<=3 ? 0.61:0.66):(count<=3 ? 0.74:0.77)
        return (0..<count).map{lo+(hi-lo)*CGFloat($0)/CGFloat(count-1)}
    }
    static func anchors(_ n:Int,style:Style,preset:Preset?,variant:Int=0)->[Anchor] {
        guard n>0 else{return []}
        var result:[Anchor]
        switch preset {
        case .littleThings where n==9:
            result=[]
            for i in 0..<9 {
                let col=CGFloat(i % 3)
                let row=CGFloat(i / 3)
                let x:CGFloat=0.23 + col * 0.27
                let y:CGFloat=0.29 + row * 0.22
                let angle:Double=i.isMultiple(of:2) ? 2 : -2
                result.append(Anchor(x,y,0.24,0.20,angle))
            }
        case .foodDiary where n==5:
            result=[.init(0.26,0.29,0.38,0.25,5),.init(0.72,0.30,0.42,0.25,-4),.init(0.44,0.52,0.32,0.22,-6),.init(0.29,0.76,0.39,0.24,4),.init(0.75,0.76,0.29,0.25,-3)]
        case .slowDays where n==3:
            result=[.init(0.25,0.25,0.38,0.22,7),.init(0.74,0.49,0.29,0.30),.init(0.28,0.77,0.39,0.32,-3)]
        case .slowDays where n==2:
            result=[.init(0.29,0.30,0.43,0.30,7),.init(0.71,0.71,0.37,0.34,-4)]
        case .objectStory where n==10:
            result=[.init(0.78,0.16,0.29,0.20),.init(0.66,0.28,0.21,0.19,4),.init(0.27,0.32,0.32,0.22,-3),.init(0.51,0.36,0.23,0.20,-4),.init(0.57,0.46,0.29,0.23),.init(0.26,0.49,0.34,0.25,4),.init(0.44,0.62,0.28,0.16,7),.init(0.66,0.66,0.30,0.25),.init(0.28,0.81,0.31,0.23,1),.init(0.72,0.82,0.34,0.23)]
        case .moodboard where n==5:
            result=[.init(0.355,0.275,0.29,0.24),.init(0.65,0.31,0.32,0.25),.init(0.345,0.485,0.35,0.28),.init(0.65,0.565,0.35,0.30),.init(0.365,0.683,0.31,0.25)]
        case .dayByDay,.paperJourney:
            let voyage=preset == .paperJourney
            result=eventYs(n,voyage:voyage).enumerated().map{i,y in
                Anchor(i%2==0 ? (voyage ? 0.28:0.305):(voyage ? 0.72:0.695),y,n<=2 ? 0.23:(voyage ? 0.17:0.18),n<=2 ? 0.18:(voyage ? 0.095:0.115))
            }
        default:
            if n==1 {return [.init(0.5,0.51,0.55,0.45)]}
            if style == .focus || (style == .editorial && n<=4) {
                let cols=min(3,n-1),rows=(n-1+cols-1)/cols
                let rowCounts=CompositionV3Planner.sectionCounts(n-1,capacity:cols)
                result=[.init(0.5,0.33,0.72,0.38)]
                for (j,count) in rowCounts.enumerated() {for i in 0..<count {result.append(.init(0.5+(CGFloat(i)-CGFloat(count-1)/2)*(0.82/CGFloat(count)),0.62+0.28*(CGFloat(j)+0.5)/CGFloat(rows),0.77/CGFloat(count),0.26/CGFloat(rows)))}}
            } else if style == .scatter && n<=3 {
                result=Array([Anchor(0.27,0.25,0.39,0.30,7),Anchor(0.73,0.52,0.36,0.30,-4),Anchor(0.27,0.77,0.39,0.26,3)].prefix(n))
            } else {
                let cols=n<=4 ? 2:(n<=12 ? 3:4)
                let counts=CompositionV3Planner.sectionCounts(n,capacity:cols)
                let start:CGFloat=preset == nil ? 0.07:0.16, end:CGFloat=0.88
                let margin:CGFloat=style == .collage ? 0.12:0.07
                let rowH=(end-start)/CGFloat(counts.count)
                result=[]
                for (j,count) in counts.enumerated() {
                    let step=(1-2*margin)/CGFloat(count)
                    let center:CGFloat=style == .flow ? (j%2==0 ? 0.54:0.46):0.5
                    for k in 0..<count {
                        let compact=style == .flow || style == .collage
                        let x=center+(CGFloat(k)-CGFloat(count-1)/2)*step*(compact ? 0.86:1)
                        let y=start+(CGFloat(j)+0.5)*rowH+(style == .scatter || style == .flow ? (k%2==0 ? -0.045:0.045)*rowH:0)
                        let w=step*(compact ? 1.12:0.90)*(style == .editorial && k==j%count ? 1.06:1)
                        result.append(.init(x,y,w,rowH*(compact ? 0.98:0.86),style == .collection ? 0:(k%2==0 ? 5:-5)))
                    }
                }
            }
        }
        if variant%2==1 && preset != .dayByDay && preset != .paperJourney {
            result=result.map{Anchor(1-$0.x,$0.y,$0.w,$0.h,-$0.angle)}
        }
        if variant>=2 && preset != .dayByDay && preset != .paperJourney {
            result=result.enumerated().map{ i,a in
                let d=Double((i+1)*(variant+3));return Anchor(a.x+sin(d*1.71)*0.027,a.y+cos(d*1.23)*0.021,a.w,a.h,a.angle+sin(d)*3)
            }
        }
        return result
    }
    // Reserved title/arc text areas are protected in the geometry search.
    static func reserved(_ preset:Preset?,height:CGFloat,count:Int)->[CGRect] {
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->CGRect{CGRect(x:x*width,y:y*height,width:w*width,height:h*height)}
        switch preset {
        case .littleThings: return [rect(0.24,0.042,0.52,0.095),rect(0.43,0.91,0.14,0.055)]
        case .foodDiary: return [rect(0.07,0.036,0.86,0.093),rect(0.09,0.923,0.82,0.016)]
        case .slowDays: return [rect(0.48,0.105,0.45,0.095),rect(0.49,0.22,0.42,0.085),rect(0.49,0.82,0.44,0.10)]
        case .objectStory: return [rect(0.10,0.095,0.40,0.07)]
        case .moodboard:
            return count==5 ? [rect(0.505,0.398,0.29,0.044),rect(0.43,0.805,0.43,0.063)] : [rect(0.34,0.103,0.32,0.06),rect(0.31,0.86,0.38,0.065)]
        case .dayByDay,.paperJourney:
            let voyage=preset == .paperJourney
            // Central river / time path and the real folded paper endpoint.
            return [rect(voyage ? 0.405:0.46,0,voyage ? 0.19:0.08,1)]+(voyage ? [rect(0.25,0.72,0.50,0.25)]:[rect(0.54,0.06,0.34,0.09)])
        default:return []
        }
    }
    private struct Placed {
        let value:Placement
        let cells:Set<Int>
        var covered:Set<Int>
        let known:Bool
    }
    private static func arrange(_ inputs:[Input],style:Style,preset:Preset?,height:CGFloat,obstacles:[CGRect],variant:Int,density:Double,override:Bool,decorations:Bool)->[Placement]? {
        let targets=anchors(inputs.count,style:style,preset:override ? nil:preset,variant:variant)
        guard targets.count==inputs.count else{return nil}
        let margin:CGFloat=preset == .moodboard || preset == .dayByDay ? 0.10:0.055
        let field=CGRect(x:width*margin,y:height*margin,width:width*(1-2*margin),height:height*(1-2*margin))
        let blocked=obstacles+((decorations || preset == .paperJourney) ? reserved(preset,height:height,count:inputs.count):[])
        let budget=overlap(style,preset:preset)
        let temporal=preset == .dayByDay || preset == .paperJourney
        let decorationClearance:CGFloat=temporal ? 0:1.25
        var placed:[Placed]=[],occupied=Set<Int>()
        for (i,input) in inputs.enumerated() {
            let a=targets[i]
            let angle=preset != nil && abs(input.angle)<0.001 ? a.angle:input.angle
            let rad=angle*Double.pi/180,c=abs(cos(rad)),s=abs(sin(rad))
            let rw=input.size.width*c+input.size.height*s,rh=input.size.width*s+input.size.height*c
            let factor=CGFloat(1.0+(density-0.5)*0.25)
            let initial=min(2.5,a.w*width*factor/(rw+2*input.padding),a.h*height*factor/(rh+2*input.padding))
            guard initial>=0.25 else{return nil}
            var chosen:(Placed,[(Int,Set<Int>)])?
            let radii:[CGFloat]=temporal ? [0,0.012,0.025]:[0,0.012,0.024,0.04,0.06,0.085,0.12,0.17,0.23,0.30]
            for fraction in [CGFloat(1),0.94,0.88,0.80,0.70,0.60,0.50,0.40,0.30,0.22] {
                let scale=max(0.25,initial*fraction)
                let w=rw*scale,h=rh*scale,pad=input.padding*scale+decorationClearance
                let mask=input.shape ?? ObjectAtlasShape(occupied:Array(repeating:true,count:ObjectAtlasShape.side*ObjectAtlasShape.side),darkness:0.5)
                let fp=ObjectAtlasFootprint.make(mask,size:CGSize(width:input.size.width*scale,height:input.size.height*scale),rotation:angle,cell:cell,padding:pad)
                var best:(Double,Placed,[(Int,Set<Int>)])?
                for radius in radii {
                    let count=radius==0 ? 1:16
                    for k in 0..<count {
                        let phi=Double(k)*2*Double.pi/Double(count)
                        let x=a.x*width+radius*width*cos(phi),y=a.y*height+radius*height*sin(phi)
                        let box=CGRect(x:x-w/2-pad,y:y-h/2-pad,width:w+2*pad,height:h+2*pad)
                        guard field.contains(box), !blocked.contains(where:{$0.intersects(box)}) else{continue}
                        let real=CGRect(x:x-w/2,y:y-h/2,width:w,height:h)
                        // Unknown contours never overlap. The sampled footprint
                        // is deliberately padded; the permitted fractions apply
                        // to this conservative raster, not a claim of pixel exactness.
                        if placed.contains(where:{$0.value.bounds.intersects(box) && (budget==0 || !$0.known || input.shape==nil)}) {continue}
                        let cells=footprint(fp,box:box,center:CGPoint(x:x,y:y))
                        let hit=cells.intersection(occupied)
                        guard Double(hit.count)<=budget*Double(max(1,cells.count))+1e-9 else{continue}
                        var updates:[(Int,Set<Int>)]=[],ok=true
                        for (j,old) in placed.enumerated() {
                            let more=old.cells.intersection(cells)
                            if Double(old.covered.union(more).count)>budget*Double(max(1,old.cells.count))+1e-9 {ok=false;break}
                            if !more.isEmpty{updates.append((j,more))}
                        }
                        guard ok else{continue}
                        let p=Placement(index:i,section:0,center:CGPoint(x:x,y:y),scale:scale,angle:angle,bounds:box)
                        let value=Placed(value:p,cells:cells,covered:[],known:input.shape != nil)
                        var score=Double(radius*radius)*2
                        if budget>0 && !placed.isEmpty {
                            let near=placed.map { old -> CGFloat in
                                let a=old.value.bounds
                                let dx=max(0,max(a.minX-real.maxX,real.minX-a.maxX)),dy=max(0,max(a.minY-real.maxY,real.minY-a.maxY))
                                return hypot(dx,dy)
                            }.min() ?? 0
                            score+=Double(near/width)*0.035
                        }
                        if best == nil || score<best!.0 {best=(score,value,updates)}
                        if budget==0{break}
                    }
                    if budget==0 && best != nil{break}
                }
                if let best {chosen=(best.1,best.2);break}
                if scale==0.25{break}
            }
            guard let (value,updates)=chosen else{return nil}
            for (j,extra) in updates {placed[j].covered.formUnion(extra)}
            occupied.formUnion(value.cells);placed.append(value)
        }
        return placed.map(\.value)
    }
    private static func footprint(_ fp:ObjectAtlasFootprint?,box:CGRect,center:CGPoint)->Set<Int> {
        var cells=Set<Int>()
        if let fp {
            let cx=Int((center.x/cell).rounded()),cy=Int((center.y/cell).rounded())
            for (row,bits) in fp.rows.enumerated() {
                var bits=bits
                while bits != 0 {
                    let col=bits.trailingZeroBitCount
                    let x=cx+fp.minX+col,y=cy+fp.minY+row
                    cells.insert(y*stride+x)
                    bits &= bits-1
                }
            }
        } else {
            for y in Int(floor(box.minY/cell))..<Int(ceil(box.maxY/cell)) {for x in Int(floor(box.minX/cell))..<Int(ceil(box.maxX/cell)){cells.insert(y*stride+x)}}
        }
        return cells
    }
}
