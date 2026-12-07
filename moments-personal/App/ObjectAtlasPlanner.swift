import Foundation

/// A pure adaptive strategy sharing VectorKitPlanner's existing output contract.
/// No preset slots, text/decorations or persistence. Optional sampled alpha
/// permits padded silhouette nesting; unknown masks keep rectangle safety.
enum ObjectAtlasPlanner {
    static let id = "object-atlas"
    static let capacity = 15
    static let variantCount = 3
    private struct Item {
        let index: Int
        let sticker: VectorKitPlanner.Sticker
        let aspect: CGFloat
        let weight: CGFloat
        let group: Int
        let shape: ObjectAtlasShape?
    }

    static func plan(_ selection: [VectorKitPlanner.Sticker], shapes: [ObjectAtlasShape?] = [], logicalWidth: CGFloat = 340, variant: Int = 0) throws -> [VectorKitPlanner.Page] {
        guard (0..<variantCount).contains(variant),
              (shapes.isEmpty || shapes.count == selection.count),
              shapes.allSatisfy({ $0?.valid ?? true }),
              logicalWidth.isFinite, logicalWidth >= 100, logicalWidth <= 1000,
              selection.allSatisfy({ !$0.mediaID.isEmpty && $0.visibleSize.width.isFinite && $0.visibleSize.height.isFinite &&
                  $0.visibleSize.width > 0 && $0.visibleSize.height > 0 &&
                  (0.01...100).contains($0.visibleSize.width/$0.visibleSize.height) }) else {
            throw VectorKitError.invalidSticker
        }
        let canvas = CGSize(width: logicalWidth, height: logicalWidth*4/3)
        var pages: [VectorKitPlanner.Page] = []
        // Balance the last two sections instead of leaving one orphaned sticker.
        let pageCount = (selection.count + capacity - 1)/capacity
        guard pageCount > 0 else { return [] }
        let base = selection.count/pageCount, extra = selection.count%pageCount
        var start = 0
        for page in 0..<pageCount {
            let count = base + (page < extra ? 1 : 0)
            let end = start+count
            let chunk = Array(selection[start..<end])
            let masks = shapes.isEmpty ? Array<ObjectAtlasShape?>(repeating:nil,count:count) : Array(shapes[start..<end])
            let layout = try arrange(chunk, shapes:masks, offset:start, canvas:canvas, variant:variant)
            pages.append(.init(number:page+1,canvasSize:canvas,stickers:layout,elements:[]))
            start=end
        }
        return pages
    }

    private static func arrange(_ chunk: [VectorKitPlanner.Sticker], shapes: [ObjectAtlasShape?], offset: Int, canvas: CGSize, variant: Int) throws -> [VectorKitPlanner.Placement] {
        let n = chunk.count, w = canvas.width, h = canvas.height
        let margin = w*0.055, gap = w*0.014, cell = w/80
        let field = CGRect(x:margin,y:margin,width:w-2*margin,height:h-2*margin)
        let groups = min(4,max(1,(n+2)/4))
        // Source resolution is only a weak relative-size cue, not a semantic
        // label. Compact objects are better anchors; avoid promoting long thin
        // accessories just because their area is small.
        let dimensions=shapes.compactMap { $0?.sourceLongEdge }.sorted()
        let median=dimensions.isEmpty ? CGFloat(1) : dimensions[dimensions.count/2]
        func priority(_ index:Int) -> Double {
            let aspect=chunk[index].visibleSize.width/chunk[index].visibleSize.height
            let edge=shapes[index]?.sourceLongEdge ?? median
            let sizeCue=log(Double(min(3,max(1.0/3,edge/median))))
            let slender=abs(log(Double(aspect)))
            let darkness=Double(shapes[index]?.darkness ?? 0.5)
            return 0.85*sizeCue-0.42*slender+0.24*darkness
        }
        let order=chunk.indices.sorted { a,b in
            let sa=priority(a),sb=priority(b)
            return sa==sb ? a<b : sa>sb
        }
        let items = order.enumerated().map { rank,index -> Item in
            let ratio = chunk[index].visibleSize.width/chunk[index].visibleSize.height
            let weight: CGFloat = rank < groups ? 1.85 : (rank < max(groups+1,(n*2+2)/3) ? 0.95 : 0.38)
            let shape=shapes[index]
            let compensation=min(CGFloat(1.25),max(CGFloat(0.85),sqrt(0.7/max(0.15,shape?.coverage ?? 0.7))))
            return Item(index:offset+index,sticker:chunk[index],aspect:ratio,weight:weight*compensation,group:rank%groups,shape:shape)
        }
        let weightSum = items.reduce(CGFloat(0)) { $0+$1.weight }
        var candidates: [(layout: [VectorKitPlanner.Placement], score: Double, pattern: Int)] = []
        // Different asymmetric cluster constellations; these guide the search
        // but never assign fixed positions/frames to individual stickers.
        let constellations: [[CGPoint]] = [
            [.init(x:0.25,y:0.22),.init(x:0.77,y:0.39),.init(x:0.27,y:0.76),.init(x:0.74,y:0.82)],
            [.init(x:0.29,y:0.19),.init(x:0.68,y:0.56),.init(x:0.25,y:0.84),.init(x:0.81,y:0.13)],
            [.init(x:0.72,y:0.18),.init(x:0.28,y:0.44),.init(x:0.68,y:0.79),.init(x:0.19,y:0.82)]
        ]
        for pattern in 0..<12 {
            let raw = constellations[pattern/4]
            let anchors = raw.map { p in
                CGPoint(x:field.minX+field.width*((pattern%2 == 0) ? p.x : 1-p.x),
                        y:field.minY+field.height*((pattern%4<2) ? p.y : 1-p.y))
            }
            for shrink in [CGFloat(1),0.87,0.74,0.61] {
                var placed: [VectorKitPlanner.Placement] = []
                var anchorCenters: [Int:CGPoint] = [:]
                var footprints: [Int:ObjectAtlasFootprint] = [:]
                for (rank,item) in items.enumerated() {
                    let area = field.width*field.height*0.88*item.weight/weightSum
                    let slender=max(item.aspect,1/item.aspect)
                    let capFactor:CGFloat = n==1 ? 0.77 : (slender>2.2 ? 0.29 : (rank<groups ? 0.59 : 0.46))
                    let cap=w*capFactor
                    let naturalW = sqrt(area*item.aspect), naturalH = sqrt(area/item.aspect)
                    let k = min(1,cap/max(naturalW,naturalH))*shrink
                    let size = CGSize(width:naturalW*k,height:naturalH*k)
                    let angle: Double = n<3 ? 0 : Double([0,-5,4,-3,2][(rank+pattern)%5])
                    let radians = angle*Double.pi/180
                    let c = CGFloat(abs(cos(radians))), s = CGFloat(abs(sin(radians)))
                    let rw = c*size.width+s*size.height+2*gap
                    let rh = s*size.width+c*size.height+2*gap
                    guard rw<=field.width, rh<=field.height else { break }
                    let footprint=item.shape.flatMap { ObjectAtlasFootprint.make($0,size:size,rotation:angle,cell:cell,padding:gap) }
                    let target = n==1 ? CGPoint(x:field.midX,y:field.midY) : (anchorCenters[item.group] ?? anchors[item.group])
                    let minX=field.minX+rw/2, maxX=field.maxX-rw/2
                    let minY=field.minY+rh/2, maxY=field.maxY-rh/2
                    var xs = [minX,maxX,min(maxX,max(minX,target.x))]
                    var ys = [minY,maxY,min(maxY,max(minY,target.y))]
                    let step = w*0.034
                    var x=minX+step
                    while x<maxX { xs.append(x);x+=step }
                    var y=minY+step
                    while y<maxY { ys.append(y);y+=step }
                    // Exact edge-adjacent candidates fill pockets without
                    // snapping every center to a shared grid.
                    for p in placed {
                        xs += [p.collisionFrame.minX-rw/2-0.05,p.collisionFrame.maxX+rw/2+0.05]
                        ys += [p.collisionFrame.minY-rh/2-0.05,p.collisionFrame.maxY+rh/2+0.05]
                    }
                    var candidate: VectorKitPlanner.Placement?
                    var cost = CGFloat.infinity
                    let gx=Set(xs.map { Int(($0/cell).rounded()) }).sorted()
                    let gy=Set(ys.map { Int(($0/cell).rounded()) }).sorted()
                    for ix in gx {
                        let px=CGFloat(ix)*cell
                        guard px>=minX && px<=maxX else { continue }
                        for iy in gy {
                            let py=CGFloat(iy)*cell
                            guard py>=minY && py<=maxY else { continue }
                            let rect=CGRect(x:px-rw/2,y:py-rh/2,width:rw,height:rh)
                            if placed.contains(where:{ p in
                                guard p.collisionFrame.intersects(rect) else { return false }
                                guard let a=footprint,let b=footprints[p.selectionIndex] else { return true }
                                return a.intersects(b,x:ix,y:iy,otherX:Int((p.center.x/cell).rounded()),otherY:Int((p.center.y/cell).rounded()))
                            }) { continue }
                            let distance=hypot(px-target.x,py-target.y)/w
                            var nearest = CGFloat.infinity
                            var aligned: CGFloat = 0
                            for p in placed {
                                let a=p.collisionFrame
                                let dx=max(0,max(a.minX-rect.maxX,rect.minX-a.maxX))
                                let dy=max(0,max(a.minY-rect.maxY,rect.minY-a.maxY))
                                nearest=min(nearest,hypot(dx,dy))
                                if abs(p.center.x-px)<w*0.015 || abs(p.center.y-py)<w*0.015 { aligned += 1 }
                            }
                            let proximity = nearest.isFinite ? abs(nearest-w*0.012)/w : 0
                            let value = distance*(rank<groups ? 2.4 : 1.05) + proximity*0.75 + aligned*0.035
                            if value<cost {
                                cost=value
                                candidate = .init(mediaID:item.sticker.mediaID,selectionIndex:item.index,center:CGPoint(x:px,y:py),size:size,rotation:angle,collisionFrame:rect)
                            }
                        }
                    }
                    guard let p=candidate else { break }
                    placed.append(p)
                    if let footprint { footprints[p.selectionIndex]=footprint }
                    if anchorCenters[item.group] == nil { anchorCenters[item.group]=p.center }
                }
                guard placed.count==n else { continue }
                func area(_ p:VectorKitPlanner.Placement) -> CGFloat {
                    p.size.width*p.size.height*(shapes[p.selectionIndex-offset]?.coverage ?? 1)
                }
                func mass(_ p:VectorKitPlanner.Placement) -> CGFloat {
                    area(p)*(0.65+0.7*(shapes[p.selectionIndex-offset]?.darkness ?? 0.5))
                }
                let total=placed.reduce(CGFloat(0)) { $0+area($1) }
                let massTotal=placed.reduce(CGFloat(0)) { $0+mass($1) }
                let cx=placed.reduce(CGFloat(0)) { $0+$1.center.x*mass($1) }/massTotal
                let cy=placed.reduce(CGFloat(0)) { $0+$1.center.y*mass($1) }/massTotal
                let balance=hypot((cx-field.midX)/w,(cy-field.midY)/h)
                let score=Double(total/(field.width*field.height)-0.35*balance)
                candidates.append((placed.sorted { $0.selectionIndex<$1.selectionIndex },score,pattern))
                break // prefer largest feasible scale for each constellation
            }
        }
        if !candidates.isEmpty {
            candidates.sort { $0.score == $1.score ? $0.pattern < $1.pattern : $0.score > $1.score }
            // Keep the default highest-scoring candidate. Alternatives must be
            // visibly different, not minor changes to the same composition.
            let first=candidates[0]
            var options=[first.layout]
            for candidate in candidates.dropFirst() where options.count<variantCount {
                guard candidate.score >= first.score-0.12 else { continue }
                let distinct=options.allSatisfy { previous in
                    let travel=zip(previous,candidate.layout).reduce(CGFloat(0)) { sum,pair in
                        sum+hypot(pair.0.center.x-pair.1.center.x,pair.0.center.y-pair.1.center.y)/w
                    }
                    return travel/CGFloat(n)>0.12
                }
                if distinct { options.append(candidate.layout) }
            }
            let chosen=options[(n==1 ? 0 : variant)%options.count]
            return refine(chosen,shapes:shapes,offset:offset,field:field,width:w,cell:cell,gap:gap).sorted { $0.selectionIndex<$1.selectionIndex }
        }
        // Guaranteed bounded fallback: recursively split the field with
        // unequal area weights, still fitting each original aspect. Never drop.
        func split(_ list:[Item],_ rect:CGRect) -> [VectorKitPlanner.Placement] {
            if list.count==1,let item=list.first {
                let inner=rect.insetBy(dx:gap/2,dy:gap/2)
                let sw=min(inner.width,inner.height*item.aspect)
                let sh=sw/item.aspect
                return [.init(mediaID:item.sticker.mediaID,selectionIndex:item.index,center:CGPoint(x:rect.midX,y:rect.midY),size:CGSize(width:sw,height:sh),rotation:0,collisionFrame:rect)]
            }
            let m=list.count/2
            let a=Array(list.prefix(m)),b=Array(list.dropFirst(m))
            let fraction=min(CGFloat(0.7),max(CGFloat(0.3),a.reduce(CGFloat(0)){$0+$1.weight}/list.reduce(CGFloat(0)){$0+$1.weight}))
            if rect.width>rect.height {
                let cut=rect.width*fraction
                return split(a,CGRect(x:rect.minX,y:rect.minY,width:cut,height:rect.height)) +
                       split(b,CGRect(x:rect.minX+cut,y:rect.minY,width:rect.width-cut,height:rect.height))
            } else {
                let cut=rect.height*fraction
                return split(a,CGRect(x:rect.minX,y:rect.minY,width:rect.width,height:cut)) +
                       split(b,CGRect(x:rect.minX,y:rect.minY+cut,width:rect.width,height:rect.height-cut))
            }
        }
        return split(items,field).sorted { $0.selectionIndex<$1.selectionIndex }
    }
    /// Bounded coordinate descent. Keep the original size hierarchy and only
    /// accept changes which improve the joint page score and pass collision.
    private static func refine(_ initial: [VectorKitPlanner.Placement], shapes: [ObjectAtlasShape?],
                               offset: Int, field: CGRect, width: CGFloat, cell: CGFloat, gap: CGFloat) -> [VectorKitPlanner.Placement] {
        guard initial.count > 1 else { return initial }
        typealias Placement = VectorKitPlanner.Placement
        func silhouette(_ p: Placement) -> ObjectAtlasFootprint? {
            shapes[p.selectionIndex-offset].flatMap { ObjectAtlasFootprint.make($0,size:p.size,rotation:p.rotation,cell:cell,padding:gap) }
        }
        func area(_ p: Placement) -> CGFloat {
            p.size.width*p.size.height*(shapes[p.selectionIndex-offset]?.coverage ?? 1)
        }
        func separation(_ a: CGRect,_ b: CGRect) -> CGFloat {
            let dx=max(0,max(a.minX-b.maxX,b.minX-a.maxX))
            let dy=max(0,max(a.minY-b.maxY,b.minY-a.maxY))
            return hypot(dx,dy)/width
        }
        func score(_ placements:[Placement]) -> CGFloat {
            let occupied=placements.reduce(CGFloat(0)) { $0+area($1) }
            var mass:CGFloat=0, cx:CGFloat=0, cy:CGFloat=0, isolated:CGFloat=0
            for (i,p) in placements.enumerated() {
                let weight=area(p)*(0.65+0.7*(shapes[p.selectionIndex-offset]?.darkness ?? 0.5))
                mass+=weight;cx+=p.center.x*weight;cy+=p.center.y*weight
                var nearest=CGFloat.infinity
                for (j,q) in placements.enumerated() where i != j {
                    nearest=min(nearest,separation(p.collisionFrame,q.collisionFrame))
                }
                // Allow a variety of close gaps; penalize only isolated objects.
                isolated+=max(0,nearest-0.055)
            }
            let balance=hypot((cx/mass-field.midX)/width,(cy/mass-field.midY)/field.height)
            var hole:CGFloat=0
            // Penalize only large empty pockets, not ordinary breathing room.
            for row in 0..<7 {
                for col in 0..<5 {
                    let point=CGPoint(x:field.minX+(CGFloat(col)+0.5)*field.width/5,
                                      y:field.minY+(CGFloat(row)+0.5)*field.height/7)
                    var distance=CGFloat.infinity
                    for p in placements {
                        let r=p.collisionFrame
                        let dx=max(0,max(r.minX-point.x,point.x-r.maxX))
                        let dy=max(0,max(r.minY-point.y,point.y-r.maxY))
                        distance=min(distance,hypot(dx,dy)/width)
                    }
                    let excess=max(0,distance-0.075)
                    hole+=excess*excess
                }
            }
            return occupied/(field.width*field.height)-0.25*balance-1.1*isolated/CGFloat(placements.count)-5.0*hole/35
        }
        var current=initial
        var masks=current.map(silhouette)
        var currentScore=score(current)
        // Fixed iteration budget: deterministic, no device-speed-dependent output.
        let directions=[(0,0),(1,0),(-1,0),(0,1),(0,-1),(1,1),(-1,1),(1,-1),(-1,-1)]
        for pass in 0..<3 {
            let step=pass==0 ? 5 : (pass==1 ? 2 : 1)
            for i in current.indices {
                let old=current[i]
                var best=old, bestMask=masks[i], bestScore=currentScore
                let original=initial[i]
                let slender=max(old.size.width/old.size.height,old.size.height/old.size.width)
                let cap:CGFloat=slender>2.2 ? 0.29 : 0.62
                for factor in [CGFloat(1),1.08,1.16] {
                    let size=CGSize(width:old.size.width*factor,height:old.size.height*factor)
                    let major=max(size.width,size.height)
                    guard major<=max(original.size.width,original.size.height)*1.30+0.001,
                          major<=max(cap*width,max(original.size.width,original.size.height))+0.001 else { continue }
                    let radians=old.rotation*Double.pi/180
                    let c=CGFloat(abs(cos(radians))), s=CGFloat(abs(sin(radians)))
                    let rw=c*size.width+s*size.height+2*gap, rh=s*size.width+c*size.height+2*gap
                    for (dx,dy) in directions {
                        if factor==1 && dx==0 && dy==0 { continue }
                        let center=CGPoint(x:old.center.x+CGFloat(dx*step)*cell,y:old.center.y+CGFloat(dy*step)*cell)
                        let rect=CGRect(x:center.x-rw/2,y:center.y-rh/2,width:rw,height:rh)
                        guard field.contains(rect) else { continue }
                        let p=Placement(mediaID:old.mediaID,selectionIndex:old.selectionIndex,center:center,size:size,rotation:old.rotation,collisionFrame:rect)
                        let mask=factor==1 ? masks[i] : silhouette(p)
                        var legal=true
                        for j in current.indices where i != j && rect.intersects(current[j].collisionFrame) {
                            guard let a=mask,let b=masks[j] else { legal=false;break }
                            let q=current[j]
                            if a.intersects(b,x:Int((center.x/cell).rounded()),y:Int((center.y/cell).rounded()),otherX:Int((q.center.x/cell).rounded()),otherY:Int((q.center.y/cell).rounded())) { legal=false;break }
                        }
                        guard legal else { continue }
                        var candidate=current;candidate[i]=p
                        let value=score(candidate)
                        if value>bestScore+0.000001 { best=p;bestMask=mask;bestScore=value }
                    }
                }
                current[i]=best;masks[i]=bestMask;currentScore=bestScore
            }
        }
        // Move two objects together when either cannot move alone. The
        // full pair and all other neighbours must remain legal; no reordering.
        func moved(_ p:Placement,to center:CGPoint) -> Placement {
            let r=p.collisionFrame.offsetBy(dx:center.x-p.center.x,dy:center.y-p.center.y)
            return Placement(mediaID:p.mediaID,selectionIndex:p.selectionIndex,center:center,size:p.size,rotation:p.rotation,collisionFrame:r)
        }
        func collides(_ p:Placement,_ q:Placement,_ a:ObjectAtlasFootprint?,_ b:ObjectAtlasFootprint?) -> Bool {
            guard p.collisionFrame.intersects(q.collisionFrame) else { return false }
            guard let a,let b else { return true }
            return a.intersects(b,x:Int((p.center.x/cell).rounded()),y:Int((p.center.y/cell).rounded()),otherX:Int((q.center.x/cell).rounded()),otherY:Int((q.center.y/cell).rounded()))
        }
        for _ in 0..<2 {
            var improved=false
            for i in current.indices {
                for j in 0..<i {
                    let a=moved(current[i],to:current[j].center)
                    let b=moved(current[j],to:current[i].center)
                    guard field.contains(a.collisionFrame),field.contains(b.collisionFrame),
                          !collides(a,b,masks[i],masks[j]) else { continue }
                    let blocked=current.indices.contains { k in
                        k != i && k != j && (collides(a,current[k],masks[i],masks[k]) || collides(b,current[k],masks[j],masks[k]))
                    }
                    guard !blocked else { continue }
                    var trial=current;trial[i]=a;trial[j]=b
                    let value=score(trial)
                    if value>currentScore+0.000001 {
                        current=trial;currentScore=value;improved=true
                    }
                }
            }
            if !improved { break }
        }
        return current
    }
}
