import Foundation

/// Pure geometry for deterministic fixed-paper layout recipes.
/// Inputs and results use the same 340pt logical coordinate system.
enum JournalRecipeGeometry {
    enum Kind: String, Codable, CaseIterable { case cluster, grid, stack }
    enum Alignment: String, Codable, CaseIterable { case center, top, bottom }
    enum Direction: String, Codable, CaseIterable { case horizontal, vertical, diagonal }
    enum Shape:String,Codable,CaseIterable {case natural="Natural",rectangle="Rectangle",circle="Circle",square="Square",rounded="Rounded",star="Star"}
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
        var valid:Bool {
            (1...6).contains(rows) && (1...6).contains(columns) && [margin,gapX,gapY,size,overlap,aspect,corner].allSatisfy(\.isFinite) && (0...48).contains(margin) && (0...30).contains(gapX) && (0...30).contains(gapY) && (0.45...1).contains(size) && (0...0.8).contains(overlap) && (0.25...4).contains(aspect) && (0...0.5).contains(corner)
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
        let safe=paper.insetBy(dx:settings.margin,dy:settings.margin)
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
            let dx:CGFloat=settings.direction == .vertical ? 0:1
            let dy:CGFloat=settings.direction == .horizontal ? 0:1
            let stride=1-settings.overlap
            let cw=target.width/(1+CGFloat(n-1)*stride*dx)
            let ch=target.height/(1+CGFloat(n-1)*stride*dy)
            guard cw>0,ch>0 else{return nil}
            for i in 0..<n {
                let slot=CGRect(x:target.minX+CGFloat(i)*cw*stride*dx,y:target.minY+CGFloat(i)*ch*stride*dy,width:cw,height:ch)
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
