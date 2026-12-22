import Foundation

/// A draft keeps its preview object identities through parameter changes and
/// final commit without putting page-specific IDs into reusable templates.
enum JournalDraftIdentity {
    static func id(seed:UUID,key:String)->UUID {
        var hash:UInt64=14695981039346656037
        for byte in key.utf8 {hash=(hash ^ UInt64(byte)) &* 1099511628211}
        var bytes=seed.uuid
        bytes.8=UInt8(truncatingIfNeeded:hash >> 56)
        bytes.9=UInt8(truncatingIfNeeded:hash >> 48)
        bytes.10=UInt8(truncatingIfNeeded:hash >> 40)
        bytes.11=UInt8(truncatingIfNeeded:hash >> 32)
        bytes.12=UInt8(truncatingIfNeeded:hash >> 24)
        bytes.13=UInt8(truncatingIfNeeded:hash >> 16)
        bytes.14=UInt8(truncatingIfNeeded:hash >> 8)
        bytes.15=UInt8(truncatingIfNeeded:hash)
        return UUID(uuid:bytes)
    }
}

/// Pure geometry for deterministic fixed-paper layout recipes.
/// Inputs and results use the same 340pt logical coordinate system.
enum JournalRecipeGeometry {
    enum Kind: String, Codable, CaseIterable { case cluster, grid, stack }
    enum Alignment: String, Codable, CaseIterable { case center, top, bottom }
    enum HorizontalAlignment: String, Codable, CaseIterable { case leading, center, trailing }
    enum Direction: String, Codable, CaseIterable { case horizontal, vertical, diagonal }
    enum Shape:String,Codable,CaseIterable {case natural="Natural",rectangle="Rectangle",circle="Circle",square="Square",rounded="Rounded",star="Star"}
    struct Margins:Codable,Equatable {
        var top:Double
        var right:Double
        var bottom:Double
        var left:Double
        init(_ value:Double){top=value;right=value;bottom=value;left=value}
        var valid:Bool {[top,right,bottom,left].allSatisfy{(0...48).contains($0)}}
        func inset(_ paper:CGRect)->CGRect {
            CGRect(x:paper.minX+left,y:paper.minY+top,width:paper.width-left-right,height:paper.height-top-bottom)
        }
    }
    struct StackPath:Codable,Equatable {
        var startX:Double
        var startY:Double
        var endX:Double
        var endY:Double
        var valid:Bool {
            [startX,startY,endX,endY].allSatisfy{(0...1).contains($0)} &&
            hypot(endX-startX,endY-startY)>=0.05
        }
        static func standard(_ direction:Direction)->Self {
            switch direction {
            case .horizontal:return .init(startX:0,startY:0.5,endX:1,endY:0.5)
            case .vertical:return .init(startX:0.5,startY:0,endX:0.5,endY:1)
            case .diagonal:return .init(startX:0,startY:0,endX:1,endY:1)
            }
        }
    }
    struct Settings: Codable, Equatable {
        var kind:Kind = .grid
        var rows=2
        var columns=2
        var margin:Double=20
        var gapX:Double=8
        var gapY:Double=8
        var size:Double=0.85
        var alignment:Alignment = .center
        var direction:Direction = .diagonal
        var overlap:Double=0.35
        var shape:Shape = .natural
        var aspect:Double = 1
        var corner:Double = 0.15
        var margins:Margins?
        var stackPath:StackPath?
        // A nil pair preserves the absolute gutters of saved v1 recipes.
        var distributionX:Double?
        var distributionY:Double?
        var usesDistribution:Bool {distributionX != nil || distributionY != nil}
        var fitInset:Double?
        // Optional to retain the geometry of all pre-M04 stored recipes.
        var clusterColumns:Int?
        var clusterRowAlignment:Alignment?
        var clusterColumnAlignment:HorizontalAlignment?

        var valid:Bool {
            let gapRange: ClosedRange<Double> = kind == .cluster && clusterColumns != nil ? -340...340 : 0...30
            return (clusterColumns.map{(1...6).contains($0)} ?? true) &&
            [distributionX,distributionY].allSatisfy({$0.map{(0...1).contains($0)} ?? true}) && (fitInset.map{(0...48).contains($0)} ?? true) && (1...6).contains(rows) && (1...6).contains(columns) && [margin,gapX,gapY,size,overlap,aspect,corner].allSatisfy(\.isFinite) && (0...48).contains(margin) && gapRange.contains(gapX) && gapRange.contains(gapY) && (0.45...1).contains(size) && (0...0.8).contains(overlap) && (0.25...4).contains(aspect) && (0...0.5).contains(corner) && (margins?.valid ?? true) && (stackPath?.valid ?? true)
        }
        var targetAspect:Double {shape == .circle || shape == .square || shape == .star ? 1:aspect}
    }

    // Resolve size once from a reference inset. Every subsequent axis
    // distributes the fixed boxes independently, including ragged rows.
    private static func distributed(_ sizes:[CGSize], paper:CGRect, safe:CGRect, settings s:Settings)->[CGRect]? {
        let n=sizes.count
        let cluster=s.kind == .cluster
        let columns:Int
        if cluster {
            // Choose the most generous common scale for the source aspect mix.
            let aspect=sizes.reduce(0.0){$0+Double($1.width/$1.height)}/Double(n)
            columns=min(n,max(1,Int(ceil(sqrt(Double(n)*Double(paper.width/paper.height)/max(0.25,min(4,aspect)))))))
        } else {
            columns=s.columns
            guard s.rows*columns>=n else{return nil}
        }
        let rows=cluster ? (n+columns-1)/columns:s.rows
        let inset=CGFloat(s.fitInset ?? 20)
        let width=(paper.width-2*inset)/CGFloat(columns)*CGFloat(s.size)
        let height=(paper.height-2*inset)/CGFloat(rows)*CGFloat(s.size)
        guard width>0,height>0 else{return nil}
        let factors=sizes.map{min(width/$0.width,height/$0.height)}
        guard let common=factors.min() else{return nil}
        let boxes=sizes.indices.map { i -> CGSize in
            let k=cluster ? common:factors[i]
            return CGSize(width:sizes[i].width*k,height:sizes[i].height*k)
        }
        guard let tallest=boxes.map({$0.height}).max(),tallest<=safe.height+0.001 else{return nil}
        let ySpan=rows==1 ? 0:max(0,safe.height-tallest)*CGFloat(s.distributionY ?? 0.92)
        let top:CGFloat
        switch s.alignment {
        case .center: top=safe.midY-ySpan/2
        case .top: top=safe.minY+tallest/2
        case .bottom: top=safe.maxY-tallest/2-ySpan
        }
        var result:[CGRect]=[]
        for row in 0..<rows {
            let start=row*columns, end=min(start+columns,n)
            guard start<end else{break}
            let y=top+ySpan*CGFloat(row)/CGFloat(max(1,rows-1))
            let count=end-start
            let widest=boxes[start..<end].map{$0.width}.max() ?? 0
            guard widest<=safe.width+0.001 else{return nil}
            let span=count==1 ? 0:max(0,safe.width-widest)*CGFloat(s.distributionX ?? 0.92)
            for i in start..<end {
                let x=safe.midX-span/2+span*CGFloat(i-start)/CGFloat(max(1,count-1))
                let box=boxes[i]
                let rect=CGRect(x:x-box.width/2,y:y-box.height/2,width:box.width,height:box.height)
                guard contains(safe,rect) else{return nil}
                result.append(rect)
            }
        }
        return result
    }

    // Pick a deterministic default for the actual size mix. The user can
    // override it without changing item order or the page aspect.
    static func defaultClusterColumns(sizes:[CGSize],paper:CGRect)->Int {
        guard !sizes.isEmpty else{return 1}
        var best=1
        var largest:CGFloat=0
        for columns in 1...min(6,sizes.count) {
            var settings=Settings()
            settings.kind = .cluster;settings.clusterColumns=columns
            guard let frames=clusterFrames(sizes:sizes,paper:paper,settings:settings),
                  let first=frames.first,sizes[0].width>0 else{continue}
            let scale=first.width/sizes[0].width
            if scale>largest+0.001 {largest=scale;best=columns}
        }
        return best
    }

    /// Fit only when size or row composition changes. Gaps and margins
    /// redistribute the same boxes and stop at their feasible boundaries.
    /// Scale limits are multipliers relative to each source's existing scale.
    static func clusterFrames(sizes:[CGSize],paper:CGRect,settings s:Settings,
                              scaleLimits:[ClosedRange<CGFloat>]?=nil)->[CGRect]? {
        guard s.kind == .cluster,s.valid,let requested=s.clusterColumns,
              (1...36).contains(sizes.count),paper.width.isFinite,paper.height.isFinite,
              paper.width>0,paper.height>0,
              sizes.allSatisfy({$0.width.isFinite && $0.height.isFinite && $0.width>0 && $0.height>0}),
              scaleLimits.map({$0.count==sizes.count}) ?? true else{return nil}
        let columns=min(requested,sizes.count)
        let rows=stride(from:0,to:sizes.count,by:columns).map{$0..<min($0+columns,sizes.count)}
        let fitInset=CGFloat(s.fitInset ?? 20)
        func boxes(_ multiplier:CGFloat)->[CGSize] {
            sizes.indices.map { i in
                let factor=scaleLimits.map{min($0[i].upperBound,max($0[i].lowerBound,multiplier))} ?? multiplier
                return CGSize(width:sizes[i].width*factor,height:sizes[i].height*factor)
            }
        }
        func measures(_ boxes:[CGSize])->(widths:[CGFloat],heights:[CGFloat]) {
            var widths=Array(repeating:CGFloat.zero,count:columns)
            for (i,box) in boxes.enumerated() {widths[i%columns]=max(widths[i%columns],box.width)}
            let heights=rows.map{row in row.map{boxes[$0].height}.max() ?? 0}
            return (widths,heights)
        }
        func fits(_ multiplier:CGFloat,in bounds:CGRect)->Bool {
            let m=measures(boxes(multiplier))
            return m.widths.reduce(0,+)<=bounds.width+0.0001 && m.heights.reduce(0,+)<=bounds.height+0.0001
        }
        let preferred=paper.insetBy(dx:fitInset,dy:fitInset)
        let baseline=preferred.width>0 && preferred.height>0 && fits(0,in:preferred) ? preferred:paper
        guard fits(0,in:baseline) else{return nil}
        var low:CGFloat=0
        var high=max(paper.width/sizes[0].width,paper.height/sizes[0].height)
        if let limits=scaleLimits {high=limits.map(\.upperBound).max() ?? high}
        for _ in 0..<25 {
            let mid=(low+high)/2
            if fits(mid,in:baseline) {low=mid} else {high=mid}
        }
        let arranged=boxes(low*CGFloat(s.size))
        let m=measures(arranged)
        let width=m.widths.reduce(0,+)
        let height=m.heights.reduce(0,+)
        guard width<=paper.width+0.001,height<=paper.height+0.001 else{return nil}
        let margins=s.margins ?? Margins(s.margin)
        // Reduce only an infeasible inset pair, not the box dimensions.
        func fittedInsets(_ first:CGFloat,_ second:CGFloat,space:CGFloat)->(CGFloat,CGFloat) {
            let requested=first+second
            let factor=requested>0 ? min(1,max(0,space)/requested):0
            return (first*factor,second*factor)
        }
        let horizontal=fittedInsets(margins.left,margins.right,space:paper.width-width)
        let vertical=fittedInsets(margins.top,margins.bottom,space:paper.height-height)
        let safe=CGRect(x:paper.minX+horizontal.0,y:paper.minY+vertical.0,
                        width:paper.width-horizontal.0-horizontal.1,height:paper.height-vertical.0-vertical.1)
        let minXGap = -(m.widths.min() ?? 0)/2
        let minYGap = -(m.heights.min() ?? 0)/2
        let maxXGap=columns>1 ? (safe.width-width)/CGFloat(columns-1):0
        let maxYGap=rows.count>1 ? (safe.height-height)/CGFloat(rows.count-1):0
        let gapX=min(maxXGap,max(minXGap,CGFloat(s.gapX)))
        let gapY=min(maxYGap,max(minYGap,CGFloat(s.gapY)))
        let blockHeight=height+gapY*CGFloat(rows.count-1)
        let rowWidths=rows.map{m.widths.prefix($0.count).reduce(0,+)+gapX*CGFloat($0.count-1)}
        let blockWidth=rowWidths.max() ?? 0
        var y=safe.midY-blockHeight/2
        if s.alignment == .top {y=safe.minY}
        if s.alignment == .bottom {y=safe.maxY-blockHeight}
        let left=safe.midX-blockWidth/2
        var result:[CGRect]=[]
        for (r,row) in rows.enumerated() {
            let remainingWidth=blockWidth-rowWidths[r]
            var x=left+remainingWidth/2
            for i in row {
                let column=i-row.lowerBound
                let item=arranged[i],free=m.heights[r]-item.height
                let width=m.widths[column]
                let freeX=width-item.width
                let xOffset:CGFloat
                switch s.clusterColumnAlignment ?? .center {
                case .leading:xOffset=0
                case .center:xOffset=freeX/2
                case .trailing:xOffset=freeX
                }
                let offset:CGFloat
                switch s.clusterRowAlignment ?? .center {
                case .top:offset=0
                case .center:offset=free/2
                case .bottom:offset=free
                }
                result.append(CGRect(origin:CGPoint(x:x+xOffset,y:y+offset),size:item))
                x+=width+gapX
            }
            y+=m.heights[r]+gapY
        }
        guard result.allSatisfy({contains(paper,$0)}) else{return nil}
        return result
    }

    static func frames(sizes:[CGSize],paper:CGRect,settings:Settings)->[CGRect]? {
        if settings.kind == .cluster && settings.clusterColumns != nil {
            return clusterFrames(sizes:sizes,paper:paper,settings:settings)
        }
        let n=sizes.count
        guard settings.valid,(1...36).contains(n),paper.width>0,paper.height>0,
              [settings.margin,settings.gapX,settings.gapY,settings.size,settings.overlap].allSatisfy(\.isFinite),
              settings.margin>=0,settings.gapX>=0,settings.gapY>=0,
              (0.45...1).contains(settings.size),(0...0.8).contains(settings.overlap),
              sizes.allSatisfy({$0.width.isFinite && $0.height.isFinite && $0.width>0 && $0.height>0}) else{return nil}
        let safe=(settings.margins ?? Margins(settings.margin)).inset(paper)
        guard safe.width>0,safe.height>0 else{return nil}
        if settings.kind != .stack && (settings.usesDistribution || (settings.kind == .cluster && n != 4)) {
            return distributed(sizes,paper:paper,safe:safe,settings:settings)
        }
        let w=safe.width*settings.size,h=safe.height*settings.size
        let y=settings.alignment == .top ? safe.minY : settings.alignment == .bottom ? safe.maxY-h : safe.midY-h/2
        let target=CGRect(x:safe.midX-w/2,y:y,width:w,height:h)
        let gx=CGFloat(settings.gapX),gy=CGFloat(settings.gapY)
        func fit(_ s:CGSize,_ slot:CGRect,anchorX:CGFloat=0.5,anchorY:CGFloat=0.5)->CGRect {
            let factor=min(slot.width/s.width,slot.height/s.height)
            let a=s.width*factor,b=s.height*factor
            return CGRect(x:slot.minX+(slot.width-a)*anchorX,y:slot.minY+(slot.height-b)*anchorY,width:a,height:b)
        }
        var result:[CGRect]=[]
        switch settings.kind {
        case .cluster:
            guard n==4,target.width>gx,target.height>gy else{return nil}
            let cw=(target.width-gx)/2,ch=(target.height-gy)/2
            for i in 0..<4 {
                let col=i%2,row=i/2
                let slot=CGRect(x:target.minX+CGFloat(col)*(cw+gx),y:target.minY+CGFloat(row)*(ch+gy),width:cw,height:ch)
                result.append(fit(sizes[i],slot,anchorX:col==0 ? 1:0,anchorY:row==0 ? 1:0))
            }
        case .grid:
            guard (1...6).contains(settings.rows),(1...6).contains(settings.columns),
                  settings.rows*settings.columns>=n else{return nil}
            let cols=settings.columns,rows=settings.rows
            let cw=(target.width-CGFloat(cols-1)*gx)/CGFloat(cols)
            let ch=(target.height-CGFloat(rows-1)*gy)/CGFloat(rows)
            guard cw>0,ch>0 else{return nil}
            for i in 0..<n {
                let slot=CGRect(x:target.minX+CGFloat(i%cols)*(cw+gx),y:target.minY+CGFloat(i/cols)*(ch+gy),width:cw,height:ch)
                result.append(fit(sizes[i],slot))
            }
        case .stack:
            let path=settings.stackPath ?? .standard(settings.direction)
            let dx:CGFloat=abs(path.endX-path.startX)>0.0001 ? 1:0
            let dy:CGFloat=abs(path.endY-path.startY)>0.0001 ? 1:0
            let stride=1-settings.overlap
            let cw=target.width/(1+CGFloat(n-1)*stride*dx)
            let ch=target.height/(1+CGFloat(n-1)*stride*dy)
            guard cw>0,ch>0 else{return nil}
            for i in 0..<n {
                let t=n==1 ? 0.5:Double(i)/Double(n-1)
                let x=path.startX+(path.endX-path.startX)*t,y=path.startY+(path.endY-path.startY)*t
                let slot=CGRect(x:target.minX+x*(target.width-cw),y:target.minY+y*(target.height-ch),width:cw,height:ch)
                result.append(fit(sizes[i],slot))
            }
        }
        guard result.count==n,result.allSatisfy({contains(target,$0)}) else{return nil}
        return result
    }

    static func contains(_ outer:CGRect,_ inner:CGRect,tolerance:CGFloat=0.01)->Bool {
        inner.width>0 && inner.height>0 && inner.minX>=outer.minX-tolerance && inner.maxX<=outer.maxX+tolerance && inner.minY>=outer.minY-tolerance && inner.maxY<=outer.maxY+tolerance
    }

    /// Structural signature intentionally ignores layer IDs and media order.
    static func signature(_ frames:[CGRect])->String {
        frames.map { frame in
            [frame.minX,frame.minY,frame.width,frame.height].map { String(Int(($0*10).rounded())) }.joined(separator:",")
        }.sorted().joined(separator:";")
    }
}

struct JournalSavedLayout: Codable, Equatable, Identifiable {
    let id:UUID
    var name:String
    let version:Int
    let settings:JournalRecipeGeometry.Settings
    var valid:Bool {version==1 && !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.count<=60 && settings.valid}
    init(name:String,settings:JournalRecipeGeometry.Settings) {
        id=UUID();self.name=name;version=1;self.settings=settings
    }
}

/// The recipe is a frozen value, not a live link to a saved definition.
/// Membership is only used for explicit rebuilding; ordinary editing never
/// re-runs the recipe or changes the individual layer geometries.
struct JournalFrozenLayout: Codable, Equatable {
    let id:UUID
    let version:Int
    let settings:JournalRecipeGeometry.Settings
    let members:[UUID]
    var valid:Bool {version==1 && settings.valid && (1...36).contains(members.count) && Set(members).count==members.count}
    init(settings:JournalRecipeGeometry.Settings,members:[UUID]) {
        id=UUID();version=1;self.settings=settings;self.members=members
    }
}
