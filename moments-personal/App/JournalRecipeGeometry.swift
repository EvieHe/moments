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
        var valid:Bool {
            (1...6).contains(rows) && (1...6).contains(columns) && [margin,gapX,gapY,size,overlap,aspect,corner].allSatisfy(\.isFinite) && (0...48).contains(margin) && (0...30).contains(gapX) && (0...30).contains(gapY) && (0.45...1).contains(size) && (0...0.8).contains(overlap) && (0.25...4).contains(aspect) && (0...0.5).contains(corner) && (margins?.valid ?? true) && (stackPath?.valid ?? true)
        }
        var targetAspect:Double {shape == .circle || shape == .square || shape == .star ? 1:aspect}
    }

    static func frames(sizes:[CGSize],paper:CGRect,settings:Settings)->[CGRect]? {
        let n=sizes.count
        guard settings.valid,(1...36).contains(n),paper.width>0,paper.height>0,
              [settings.margin,settings.gapX,settings.gapY,settings.size,settings.overlap].allSatisfy(\.isFinite),
              settings.margin>=0,settings.gapX>=0,settings.gapY>=0,
              (0.45...1).contains(settings.size),(0...0.8).contains(settings.overlap),
              sizes.allSatisfy({$0.width.isFinite && $0.height.isFinite && $0.width>0 && $0.height>0}) else{return nil}
        let safe=(settings.margins ?? Margins(settings.margin)).inset(paper)
        guard safe.width>0,safe.height>0 else{return nil}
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
