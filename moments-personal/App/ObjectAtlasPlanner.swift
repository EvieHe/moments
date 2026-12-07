import Foundation

/// A pure adaptive strategy sharing VectorKitPlanner's existing output contract.
/// No preset slots, text/decorations or persistence. Optional sampled alpha
/// permits padded silhouette nesting; unknown masks keep rectangle safety.
enum ObjectAtlasPlanner {
    static let id = "object-atlas"
    static let capacity = 15
    private struct Item {
        let index: Int
        let sticker: VectorKitPlanner.Sticker
        let aspect: CGFloat
        let weight: CGFloat
        let group: Int
        let shape: ObjectAtlasShape?
    }

    static func plan(_ selection: [VectorKitPlanner.Sticker], shapes: [ObjectAtlasShape?] = [], logicalWidth: CGFloat = 340) throws -> [VectorKitPlanner.Page] {
        guard (shapes.isEmpty || shapes.count == selection.count),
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
            let layout = try arrange(chunk, shapes:masks, offset:start, canvas:canvas)
            pages.append(.init(number:page+1,canvasSize:canvas,stickers:layout,elements:[]))
            start=end
        }
        return pages
    }

    private static func arrange(_ chunk: [VectorKitPlanner.Sticker], shapes: [ObjectAtlasShape?], offset: Int, canvas: CGSize) throws -> [VectorKitPlanner.Placement] {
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
        var best: [VectorKitPlanner.Placement]?
        var bestScore = -Double.infinity
        // Different asymmetric cluster constellations; these guide the search
        // but never assign fixed positions/frames to individual stickers.
        for pattern in 0..<4 {
            let raw: [CGPoint] = [CGPoint(x:0.25,y:0.22),CGPoint(x:0.77,y:0.39),CGPoint(x:0.27,y:0.76),CGPoint(x:0.74,y:0.82)]
            let anchors = raw.map { p in
                CGPoint(x:field.minX+field.width*((pattern%2 == 0) ? p.x : 1-p.x),
                        y:field.minY+field.height*((pattern<2) ? p.y : 1-p.y))
            }
            for shrink in [CGFloat(1),0.87,0.74,0.61] {
                var placed: [VectorKitPlanner.Placement] = []
                var anchorCenters: [Int:CGPoint] = [:]
                var footprints: [Int:ObjectAtlasFootprint] = [:]
                for (rank,item) in items.enumerated() {
                    let area = field.width*field.height*0.74*item.weight/weightSum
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
                if score>bestScore { bestScore=score;best=placed }
                break // prefer largest feasible scale for each constellation
            }
        }
        if let best { return best.sorted { $0.selectionIndex<$1.selectionIndex } }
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
}
