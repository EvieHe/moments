import SwiftUI
import UIKit

/// All geometry is in the existing 340pt basis. No content or identity is
/// replaced. If a fixed board cannot contain the originals at legal scale,
/// fail before writing; callers can explicitly choose Free.
enum JournalFixedLayout {
    static func fit(_ page:PersonalPage,ratio:JournalPaperRatio) throws -> PersonalPage {
        var result=page;result.paperRatio=ratio
        // Explicit Fit adapts the whole sheet; unlike free object edits it
        // retains the previous full-containment rule for photo/sticker art.
        if result.fitsPaper {
            let occupied=PaperBoardGeometry.occupied(result.items.filter{!$0.permitsTextPaperClipping})
            if occupied.isNull || ratio.extent.insetBy(dx:-0.01,dy:-0.01).contains(occupied) {return result}
        }
        guard !page.items.contains(where:{$0.locked == true}) else {throw PersonalStorageError.invalid}
        let occupied=PaperBoardGeometry.occupied(page.items)
        guard !occupied.isNull,occupied.width>0,occupied.height>0 else {return result}
        let target=ratio.extent.insetBy(dx:14,dy:14)
        let factor=min(1,target.width/occupied.width,target.height/occupied.height)
        for i in result.items.indices {
            let original=page.items[i]
            let scale=original.displayScale*Double(factor)
            guard scale>=0.25,scale<=2.5 else {throw PersonalStorageError.invalid}
            result.items[i].scale=scale
            let originalX = CGFloat(original.at.x) * 340.0
            let originalY = CGFloat(original.at.y) * 340.0
            let fittedX = target.midX + (originalX - occupied.midX) * factor
            let fittedY = target.midY + (originalY - occupied.midY) * factor
            result.items[i].at = LayerPoint(x:Double(fittedX / 340.0), y:Double(fittedY / 340.0))
        }
        let fittedBounds=PaperBoardGeometry.occupied(result.items.filter{!$0.permitsTextPaperClipping})
        guard result.fitsPaper,fittedBounds.isNull || ratio.extent.insetBy(dx:-0.01,dy:-0.01).contains(fittedBounds) else {throw PersonalStorageError.invalid}
        return result
    }

    /// Fit all unlocked media on one real page, preserving their relative
    /// scale, angle, ID, appearance and order. A locked object or authored
    /// decoration is an obstacle, not something a template can discard.
    enum Composition: String, CaseIterable {
        case grid = "Grid", hero = "Hero", scrapbook = "Scrapbook", editorial = "Editorial"
        case cluster = "Cluster", stack = "Stack"
    }

    struct Options: Equatable {
        var variant = 0
        var composition: Composition = .grid
        var selected: Set<UUID>? = nil
        var selectedOrder: [UUID]? = nil
        var spread = 0.5
        var margin = 16.0
        var allowsOverlap = false
        var recipe:JournalRecipeGeometry.Settings? = nil
        // Shape is independent of the geometry algorithm used by a preset.
        var photoStyle:JournalRecipeGeometry.Settings? = nil
        var individualPhotoShapes:[UUID:JournalRecipeGeometry.Shape] = [:]
        var releaseIndividualPhotoShapes:Set<UUID> = []
        var draftID=UUID()
        var translation:CGSize = .zero
        var groupRotation:Double = 0
        var groupScale:Double = 1
    }

    static func swapDraftOrder(_ options:Options,source:PersonalPage,first:UUID,second:UUID)->Options? {
        guard options.composition == .cluster,options.recipe?.clusterColumns != nil,first != second else{return nil}
        let available=source.items.filter{$0.hasMedia && $0.locked != true && (options.selected?.contains($0.id) ?? true)}.map(\.id)
        var seen=Set<UUID>()
        var order=(options.selectedOrder ?? []).filter{available.contains($0) && seen.insert($0).inserted}
        order.append(contentsOf:available.filter{!seen.contains($0)})
        guard let a=order.firstIndex(of:first),let b=order.firstIndex(of:second) else{return nil}
        order.swapAt(a,b)
        var next=options;next.selectedOrder=order
        return next
    }

    static func rotationDelta(box:CGRect,translation:CGSize)->Double {
        let x=box.width/2,y = -box.height/2
        guard hypot(x,y)>0.001 else{return 0}
        let nextX=x+translation.width,nextY=y+translation.height
        guard hypot(nextX,nextY)>0.001 else{return 0}
        let raw=Double((atan2(nextY,nextX)-atan2(y,x))*180/CGFloat.pi)
        return raw>180 ? raw-360:raw < -180 ? raw+360:raw
    }

    static func generate(_ page:PersonalPage,ratio:JournalPaperRatio) throws -> PersonalPage {
        try arrange(page,ratio:ratio,options:.init())
    }

    private static func styledPhoto(_ original:PersonalLayer,with recipe:JournalRecipeGeometry.Settings) -> PersonalLayer {
        guard original.isPhoto,recipe.shape != .natural else{return original}
        var layer=original
        let aspect=recipe.targetAspect
        layer.photoContour=nil
        layer.photoShape=recipe.shape == .circle ? .circle:recipe.shape == .star ? .star:recipe.shape == .square ? .square:.original
        layer.cornerFraction=recipe.shape == .rounded ? recipe.corner:0
        if !layer.displayPhotoShape.isRectangular && layer.photoFrame?.requiresRectangle == true {layer.photoFrame = .white}
        let w=min(190,190*aspect),h=w/aspect
        layer.photoFrameWidth=w;layer.photoFrameHeight=h;layer.photoRatioLocked=true
        if let window=EditorV3Geometry.presetWindow(original.effectivePhotoCrop,sourceAspect:original.photoAspect ?? 1,targetAspect:aspect) {
            layer.crop=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
        }
        return layer
    }

    private static func layoutPhoto(_ original:PersonalLayer,style:JournalRecipeGeometry.Settings?,options:Options) -> PersonalLayer {
        guard original.isPhoto else{return original}
        var layer=original
        if let shape=options.individualPhotoShapes[layer.id] {
            var custom=style ?? JournalRecipeGeometry.Settings()
            custom.shape=shape
            if shape == .natural {
                layer.photoShape = .original
                layer.photoContour=nil
                layer.cornerFraction=0
            } else {
                layer=styledPhoto(layer,with:custom)
            }
            layer.layoutPhotoShapePinned=true
            return layer
        }
        if options.releaseIndividualPhotoShapes.contains(layer.id) {layer.layoutPhotoShapePinned=nil}
        guard layer.layoutPhotoShapePinned != true,let style else{return layer}
        return styledPhoto(layer,with:style)
    }

    static func arrange(_ page:PersonalPage,ratio:JournalPaperRatio,options:Options) throws -> PersonalPage {
        let result = try arrangeUntranslated(page,ratio:ratio,options:options)
        let shift = options.translation
        guard shift.width.isFinite, shift.height.isFinite, options.groupRotation.isFinite else { throw PersonalStorageError.invalid }
        guard shift != .zero || options.groupRotation != 0 || options.groupScale != 1 else {return result}
        guard result.fixedBounds != nil else{return result}
        let old=Set(page.items.map(\.id))
        let slots=Set(page.frozenLayout?.members ?? [])
        let moving=Set(result.items.filter { item in
            item.locked != true && ((item.hasMedia && (options.selected?.contains(item.id) ?? true)) ||
                (item.isEmptyPhotoFrame && (!old.contains(item.id) ||
                    (slots.contains(item.id) && (options.selected?.contains(item.id) ?? true)))))
        }.map(\.id))
        return try transformDraft(result,ids:moving,translation:shift,rotation:options.groupRotation,scale:options.groupScale)
    }

    static func transformDraft(_ page:PersonalPage,ids moving:Set<UUID>,translation shift:CGSize,rotation:Double,scale:Double=1)throws->PersonalPage {
        guard shift.width.isFinite,shift.height.isFinite,rotation.isFinite,scale.isFinite,scale>0 else{throw PersonalStorageError.invalid}
        guard shift != .zero || rotation != 0 || scale != 1 else{return page}
        var result=page
        var box=PaperBoardGeometry.occupied(result.items.filter{moving.contains($0.id)})
        guard !box.isNull else {return result}
        if rotation != 0 || scale != 1 {
            let radians=rotation * .pi / 180
            let css=CGFloat(cos(radians)),snn=CGFloat(sin(radians))
            let center=CGPoint(x:box.midX,y:box.midY)
            for i in result.items.indices where moving.contains(result.items[i].id) {
                let original=result.items[i]
                let newScale=original.displayScale*scale
                guard scale>=PaperPairGeometry.minimumScaleFactor(original,paper:page.fixedBounds)-0.000001,scale<=PaperPairGeometry.maximumScaleFactor(original,paper:page.fixedBounds)+0.000001 else{throw PersonalStorageError.paperOverflow}
                let x=(CGFloat(result.items[i].at.x)*340-center.x)*CGFloat(scale)
                let y=(CGFloat(result.items[i].at.y)*340-center.y)*CGFloat(scale)
                if original.supportsFreeStickerSizing {
                    result.items[i]=JournalFreeStickerImport.resized(original,to:original.stickerLongestEdge*scale,paper:page.fixedBounds)
                } else {guard (0.25...2.5).contains(newScale) else{throw PersonalStorageError.paperOverflow};result.items[i].scale=newScale}
                result.items[i].at.x=Double((center.x+x*css-y*snn)/340)
                result.items[i].at.y=Double((center.y+x*snn+y*css)/340)
                result.items[i].angle=(result.items[i].angle+rotation).truncatingRemainder(dividingBy:360)
            }
            box=PaperBoardGeometry.occupied(result.items.filter{moving.contains($0.id)})
        }
        let dx:CGFloat,dy:CGFloat
        if let paper=page.fixedBounds {
            guard box.width<=paper.width+0.01,box.height<=paper.height+0.01 else{throw PersonalStorageError.paperOverflow}
            dx=min(paper.maxX-box.maxX,max(paper.minX-box.minX,shift.width))
            dy=min(paper.maxY-box.maxY,max(paper.minY-box.minY,shift.height))
        } else {dx=shift.width;dy=shift.height}
        for i in result.items.indices where moving.contains(result.items[i].id) {
            result.items[i].at.x += Double(dx/340)
            result.items[i].at.y += Double(dy/340)
        }
        guard result.fitsPaper,result.items.allSatisfy({PaperBoardGeometry.limit.contains($0.at.x) && PaperBoardGeometry.limit.contains($0.at.y)}) else {throw PersonalStorageError.paperOverflow}
        return result
    }

    private static func arrangeUntranslated(_ page:PersonalPage,ratio:JournalPaperRatio,options:Options) throws -> PersonalPage {
        var base=page
        base.paperRatio=ratio
        var unlocked=page.items.filter { $0.hasMedia && $0.locked != true && (options.selected?.contains($0.id) ?? true) }
        if options.composition == .cluster, options.recipe?.clusterColumns != nil,
           let order=options.selectedOrder {
            let byID=Dictionary(uniqueKeysWithValues:unlocked.map{($0.id,$0)})
            var seen=Set<UUID>()
            let ordered=order.compactMap { id in byID[id].flatMap { seen.insert(id).inserted ? $0:nil } }
            unlocked=ordered+unlocked.filter{!seen.contains($0.id)}
        }
        let movable=options.recipe == nil ? unlocked.map { layoutPhoto($0,style:options.photoStyle,options:options) } : unlocked
        let ids=Set(movable.map(\.id))
        let obstacles=page.items.filter {!ids.contains($0.id)}.map {PaperBoardGeometry.occupied([$0])}
        if movable.isEmpty && !(options.recipe != nil && options.composition == .grid) {
            guard options.recipe==nil,base.fitsPaper else {throw PersonalStorageError.paperOverflow}
            return base
        }
        guard options.spread.isFinite,options.margin.isFinite else {throw PersonalStorageError.invalid}
        if var recipe=options.recipe {
            switch options.composition {
            case .grid: recipe.kind = .grid
            case .cluster: recipe.kind = .cluster
            case .stack: recipe.kind = .stack
            default: throw PersonalStorageError.invalid
            }
            // Existing empty slots are part of a frozen grid, but arbitrary
            // standalone authored empty frames are not layout input.
            let oldMembers=Set(page.frozenLayout?.members ?? [])
            let oldEmpty=page.items.filter{$0.isEmptyPhotoFrame && $0.locked != true && oldMembers.contains($0.id) && (options.selected?.contains($0.id) ?? true)}
            var inputs=movable
            if recipe.kind == .grid {
                let capacity=recipe.rows*recipe.columns
                guard capacity>=inputs.count else{throw PersonalStorageError.paperOverflow}
                inputs.append(contentsOf:oldEmpty.prefix(capacity-inputs.count))
                while inputs.count<capacity {
                    var frame=PersonalLayer(sticker:"",at:.center,kind:.photo)
                    frame.id=JournalDraftIdentity.id(seed:options.draftID,key:"grid-slot-\(inputs.count)")
                    guard !base.items.contains(where:{$0.id==frame.id}) else{throw PersonalStorageError.invalid}
                    frame.emptyPhotoFrame=true;frame.photoAspect=recipe.shape == .natural ? 1:recipe.targetAspect
                    inputs.append(frame)
                }
            }
            let retained=Set(inputs.map(\.id))
            // Drop only unused, unlocked, previously generated empty frames;
            // filled media, arbitrary authored frames, and locked objects survive.
            let unused=Set(oldEmpty.map(\.id)).subtracting(retained)
            base.items.removeAll{unused.contains($0.id)}
            let existing=Set(base.items.map(\.id))
            base.items.append(contentsOf:inputs.filter{!existing.contains($0.id)})
            // Derive shaped photos from the immutable draft baseline. Stickers
            // retain their cutout alpha instead of acquiring a rectangular crop.
            let rowCluster = recipe.kind == .cluster && recipe.clusterColumns != nil
            let prepared = rowCluster ? inputs : inputs.map { layoutPhoto($0,style:recipe,options:options) }
            let sizes=prepared.map{$0.rotatedSize($0.logicalSize())}
            let frames: [CGRect]?
            if rowCluster {
                let limits=prepared.map { layer -> ClosedRange<CGFloat> in
                    CGFloat(0.25/layer.displayScale)...CGFloat(2.5/layer.displayScale)
                }
                frames=JournalRecipeGeometry.clusterFrames(sizes:sizes,paper:ratio.extent,settings:recipe,scaleLimits:limits)
            } else {
                frames=JournalRecipeGeometry.frames(sizes:sizes,paper:ratio.extent,settings:recipe)
            }
            guard let frames,frames.count==prepared.count else {throw PersonalStorageError.paperOverflow}
            var changes:[UUID:PersonalLayer]=[:]
            for i in prepared.indices {
                var layer=prepared[i]
                let frame=frames[i],size=sizes[i]
                let scale=layer.displayScale*Double(min(frame.width/size.width,frame.height/size.height))
                guard scale.isFinite,scale>0 else{throw PersonalStorageError.paperOverflow}
                if rowCluster {
                    layer.scale=min(2.5,max(0.25,scale))
                } else if scale<0.25 && layer.isPhoto && (recipe.shape != .natural || layer.isEmptyPhotoFrame || layer.layoutPhotoShapePinned == true) {
                    // At high grid densities, the logical frame can be smaller
                    // than the default photo object. Keep a legal layer scale
                    // by adjusting the explicit frame, not the original pixels.
                    let angle=layer.angle
                    guard abs(angle.truncatingRemainder(dividingBy:360))<0.001 else{throw PersonalStorageError.paperOverflow}
                    let pad=layer.photoPadding
                    let w=frame.width/0.25-2*pad.side,h=frame.height/0.25-pad.side-pad.bottom
                    guard (12...680).contains(w),(12...680).contains(h) else{throw PersonalStorageError.paperOverflow}
                    layer.photoFrameWidth=Double(w);layer.photoFrameHeight=Double(h);layer.scale=0.25
                    layer.photoRatioLocked=true
                    if let window=EditorV3Geometry.presetWindow(layer.effectivePhotoCrop,sourceAspect:layer.photoAspect ?? 1,targetAspect:Double(w/h)) {
                        layer.crop=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
                    }
                } else {
                    guard scale>=0.25 else{throw PersonalStorageError.paperOverflow}
                    layer.scale=min(2.5,scale)
                }
                let actual=layer.rotatedSize(layer.logicalSize())
                // Cluster anchors inner edges to a shared cross even when a
                // very small source reaches the maximum permitted scale.
                var x=frame.midX,y=frame.midY
                if !rowCluster && recipe.kind == .cluster && prepared.count==4 && !recipe.usesDistribution {
                    x=i%2==0 ? frame.maxX-actual.width/2 : frame.minX+actual.width/2
                    y=i/2==0 ? frame.maxY-actual.height/2 : frame.minY+actual.height/2
                }
                layer.at=LayerPoint(x:Double(x/340),y:Double(y/340))
                changes[layer.id]=layer
            }
            base.items=base.items.map{changes[$0.id] ?? $0}
            guard base.fitsPaper else {throw PersonalStorageError.paperOverflow}
            return base
        }
        let margin=CGFloat(min(48,max(8,options.margin)))
        let target=ratio.extent.insetBy(dx:margin,dy:margin)
        if options.composition != .grid,movable.count>1 {
            // Do not present a grid fallback as a successful Hero/Editorial.
            return try composedCandidate(base,movable:movable,target:target,obstacles:obstacles,options:options)
        }
        let sizes=movable.map {$0.rotatedSize($0.logicalSize())}
        guard target.width>0,target.height>0,
              sizes.allSatisfy({$0.width.isFinite && $0.height.isFinite && $0.width>0 && $0.height>0}),
              obstacles.allSatisfy({ratio.extent.insetBy(dx:-0.01,dy:-0.01).contains($0)})
        else {throw PersonalStorageError.paperOverflow}
        let lower=movable.map{CGFloat(0.25/$0.displayScale)}.max() ?? 1
        let upper=movable.map{CGFloat(2.5/$0.displayScale)}.min() ?? 1
        guard lower<=upper,lower>0,upper.isFinite else {throw PersonalStorageError.paperOverflow}
        let spread=CGFloat(min(1,max(0,options.spread)))
        var results:[(page:PersonalPage,score:CGFloat,columns:Int)]=[]
        let columnsLimit=min(8,movable.count)
        for columns in 1...columnsLimit {
            let rowCounts=JournalBatchLayout.rows(count:movable.count,columns:columns)
            // A common factor retains the relative prominence of every image.
            // Bound the search and never silently fall back to an endless page.
            for attempt in 0...40 {
                let factor=upper-(upper-lower)*CGFloat(attempt)/40
                let scaled=sizes.map{CGSize(width:$0.width*factor,height:$0.height*factor)}
                let smallest=scaled.map{min($0.width,$0.height)}.min() ?? 1
                let gap:CGFloat=options.allowsOverlap ? -min(8,smallest*0.12)*(1-spread) : 4+14*spread
                var cursor=0
                var rows:[[CGSize]]=[]
                for count in rowCounts {rows.append(Array(scaled[cursor..<cursor+count]));cursor+=count}
                let widths=rows.map{$0.reduce(CGFloat(0)){$0+$1.width}+CGFloat(max(0,$0.count-1))*gap}
                let heights=rows.map{$0.map(\.height).max() ?? 0}
                let total=heights.reduce(0,+)+CGFloat(max(0,rows.count-1))*gap
                guard (widths.max() ?? 0)<=target.width+0.01,total<=target.height+0.01 else {continue}
                // Center the whole composition, then search nearby legal offsets
                // only when protected authored objects occupy that region.
                var rectangles:[CGRect]=[]
                var y=target.midY-total/2
                for row in rows.indices {
                    var x=target.midX-widths[row]/2
                    for size in rows[row] {
                        rectangles.append(CGRect(x:x,y:y+(heights[row]-size.height)/2,width:size.width,height:size.height))
                        x+=size.width+gap
                    }
                    y+=heights[row]+gap
                }
                let offsets:[CGFloat]=obstacles.isEmpty ? [0]:[0,-16,16,-32,32,-64,64,-96,96]
                var placed:[CGRect]?
                search: for dy in offsets {for dx in offsets {
                    let shifted=rectangles.map{$0.offsetBy(dx:dx,dy:dy)}
                    guard shifted.allSatisfy({rect in target.insetBy(dx:-0.01,dy:-0.01).contains(rect) && !obstacles.contains(where:{$0.intersects(rect)})}) else {continue}
                    if !options.allowsOverlap {
                        var collision=false
                        for a in shifted.indices {for b in shifted.indices where b>a {
                            if shifted[a].intersection(shifted[b]).width>0.01 && shifted[a].intersection(shifted[b]).height>0.01 {collision=true}
                        }}
                        if collision {continue}
                    }
                    placed=shifted;break search
                }}
                guard let placed else {continue}
                var changed:[UUID:PersonalLayer]=[:]
                for n in movable.indices {
                    var layer=movable[n]
                    layer.scale=min(2.5,max(0.25,layer.displayScale*Double(factor)))
                    layer.at=LayerPoint(x:Double(placed[n].midX/340),y:Double(placed[n].midY/340))
                    changed[layer.id]=layer
                }
                var candidate=base
                candidate.items=page.items.map{changed[$0.id] ?? $0}
                guard candidate.fitsPaper else {continue}
                let occupied=placed.reduce(CGRect.null){$0.union($1)}
                let balance=(abs(occupied.midX-target.midX)+abs(occupied.midY-target.midY))/340
                let coverage=occupied.width*occupied.height/max(1,target.width*target.height)
                results.append((candidate,factor+coverage*0.18-balance*0.35,columns))
                break
            }
        }
        let ordered=results.sorted { a,b in a.score==b.score ? a.columns<b.columns:a.score>b.score }
        guard !ordered.isEmpty else {throw PersonalStorageError.paperOverflow}
        return ordered[max(0,options.variant)%ordered.count].page
    }
    /// Real alternative compositions. Keep IDs, order and authored objects;
    /// fit actual rotated bounds into independently sized slots.
    private static func composedCandidate(_ base:PersonalPage,movable:[PersonalLayer],target:CGRect,
                                          obstacles:[CGRect],options:Options)throws->PersonalPage {
        guard target.width>0,target.height>0, !movable.isEmpty else {throw PersonalStorageError.paperOverflow}
        let n=movable.count
        if n==1 && options.composition != .scrapbook {throw PersonalStorageError.paperOverflow}
        let spread=min(1,max(0,options.spread))
        let gap:CGFloat=options.composition == .scrapbook && options.allowsOverlap ? -min(8,8*(1-spread)):4+14*spread
        let order=movable.indices.sorted { a,b in
            let sa=movable[a].logicalSize(),sb=movable[b].logicalSize()
            let aa=sa.width*sa.height,bb=sb.width*sb.height
            return aa==bb ? a<b:aa>bb
        }
        // Layout is deterministic for a stable selection and variant.
        var slots:[CGRect]=[]
        func rows(_ count:Int,in rect:CGRect,columns:Int)->[CGRect] {
            guard count>0,rect.width>0,rect.height>0 else{return []}
            let cols=max(1,min(count,columns)),rowCount=(count+cols-1)/cols
            let h=(rect.height-CGFloat(rowCount-1)*gap)/CGFloat(rowCount)
            guard h>0 else{return []}
            return (0..<count).compactMap { i in
                let row=i/cols,col=i%cols,k=min(cols,count-row*cols)
                let w=(rect.width-CGFloat(k-1)*gap)/CGFloat(k)
                guard w>0 else{return nil}
                return CGRect(x:rect.minX+CGFloat(col)*(w+gap),y:rect.minY+CGFloat(row)*(h+gap),width:w,height:h)
            }
        }
        switch options.composition {
        case .grid, .cluster, .stack: throw PersonalStorageError.invalid
        case .hero:
            let h=max(1,target.height*0.54-gap/2)
            slots=[CGRect(x:target.minX,y:target.minY,width:target.width,height:h)]
            slots+=rows(n-1,in:CGRect(x:target.minX,y:target.minY+h+gap,width:target.width,height:target.height-h-gap),columns:max(1,Int(ceil(sqrt(Double(n-1))))))
        case .editorial:
            let w=max(1,target.width*0.57-gap/2)
            slots=[CGRect(x:target.minX,y:target.minY,width:w,height:target.height)]
            slots+=rows(n-1,in:CGRect(x:target.minX+w+gap,y:target.minY,width:target.width-w-gap,height:target.height),columns:n>5 ? 2:1)
        case .scrapbook:
            let cols=max(1,Int(ceil(sqrt(Double(n)))))
            slots=rows(n,in:target,columns:cols)
            slots=slots.enumerated().map { i,rect in
                let shift:CGFloat=(i.isMultiple(of:2) ? -1:1)*min(gap/4,rect.height*0.04)
                let size=rect.insetBy(dx:0,dy:abs(shift))
                return size.offsetBy(dx:0,dy:shift)
            }
        }
        guard slots.count==n else {throw PersonalStorageError.paperOverflow}
        // A different variant rotates slot assignments without replacing IDs.
        let offset=((options.variant % n)+n)%n
        let rotatedOrder=Array(order.dropFirst(offset))+Array(order.prefix(offset))
        var changed:[UUID:PersonalLayer]=[:]
        var placed:[CGRect]=[]
        for (index,slot) in zip(rotatedOrder,slots) {
            let original=movable[index]
            let size=original.rotatedSize(original.logicalSize())
            guard size.width>0,size.height>0 else{throw PersonalStorageError.invalid}
            let fit=min(slot.width/size.width,slot.height/size.height)
            let targetScale=min(2.5,original.displayScale*Double(fit))
            guard targetScale>=0.25,targetScale.isFinite else{throw PersonalStorageError.paperOverflow}
            var layer=original
            layer.scale=targetScale
            layer.at=LayerPoint(x:Double(slot.midX/340),y:Double(slot.midY/340))
            let bounds=PaperBoardGeometry.occupied([layer])
            guard target.insetBy(dx:-0.01,dy:-0.01).contains(bounds),
                  !obstacles.contains(where:{$0.intersects(bounds)}),
                  options.allowsOverlap || !placed.contains(where:{$0.intersection(bounds).width>0.01 && $0.intersection(bounds).height>0.01})
            else{throw PersonalStorageError.paperOverflow}
            changed[layer.id]=layer;placed.append(bounds)
        }
        var candidate=base
        candidate.items=base.items.map{changed[$0.id] ?? $0}
        guard candidate.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return candidate
    }

    enum BatchArrangement: String, CaseIterable {
        case left = "Align left", centerX = "Align center", right = "Align right"
        case top = "Align top", centerY = "Align middle", bottom = "Align bottom"
        case horizontal = "Distribute horizontally", vertical = "Distribute vertically"
        case sameWidth = "Same width", sameHeight = "Same height"
        var minimumCount:Int { self == .horizontal || self == .vertical ? 3:2 }
    }

    /// A geometry-only transaction. Never move locked or unselected layers.
    static func arrangeSelection(_ page:PersonalPage,ids:Set<UUID>,action:BatchArrangement)throws->PersonalPage {
        let layers=page.items.filter{ids.contains($0.id) && $0.locked != true}
        guard layers.count>=action.minimumCount else{throw PersonalStorageError.invalid}
        let bounds=layers.map{PaperBoardGeometry.occupied([$0])}
        guard bounds.allSatisfy({!$0.isNull && $0.width>0 && $0.height>0}) else {throw PersonalStorageError.invalid}
        let union=bounds.reduce(CGRect.null){$0.union($1)}
        var next=layers
        func shift(_ i:Int,_ dx:CGFloat,_ dy:CGFloat) {
            next[i].at.x+=Double(dx/340)
            next[i].at.y+=Double(dy/340)
        }
        switch action {
        case .left,.centerX,.right,.top,.centerY,.bottom:
            for i in bounds.indices {
                let b=bounds[i]
                switch action {
                case .left:shift(i,union.minX-b.minX,0)
                case .centerX:shift(i,union.midX-b.midX,0)
                case .right:shift(i,union.maxX-b.maxX,0)
                case .top:shift(i,0,union.minY-b.minY)
                case .centerY:shift(i,0,union.midY-b.midY)
                case .bottom:shift(i,0,union.maxY-b.maxY)
                default:break
                }
            }
        case .horizontal,.vertical:
            let xAxis=action == .horizontal
            let order=bounds.indices.sorted {
                let a=xAxis ? bounds[$0].minX:bounds[$0].minY
                let b=xAxis ? bounds[$1].minX:bounds[$1].minY
                return a==b ? $0<$1:a<b
            }
            let total=bounds.reduce(CGFloat(0)){$0+(xAxis ? $1.width:$1.height)}
            let span=xAxis ? union.width:union.height
            let gap=(span-total)/CGFloat(layers.count-1)
            guard gap>=0 else{throw PersonalStorageError.paperOverflow}
            var cursor=xAxis ? union.minX:union.minY
            for i in order {
                let b=bounds[i]
                if xAxis {shift(i,cursor-b.minX,0)} else {shift(i,0,cursor-b.minY)}
                cursor+=(xAxis ? b.width:b.height)+gap
            }
        case .sameWidth,.sameHeight:
            // Text is reflowed by its own width controls, never stretched here.
            guard layers.allSatisfy({!$0.isText}) else{throw PersonalStorageError.invalid}
            let width=action == .sameWidth
            let reference=width ? bounds[0].width:bounds[0].height
            for i in next.indices {
                let dimension=width ? bounds[i].width:bounds[i].height
                let scale=next[i].displayScale*Double(reference/dimension)
                guard scale.isFinite,(0.25...2.5).contains(scale) else{throw PersonalStorageError.paperOverflow}
                next[i].scale=scale
            }
        }
        let changed=Dictionary(uniqueKeysWithValues:next.map{($0.id,$0)})
        var proposed=page
        proposed.items=page.items.map{changed[$0.id] ?? $0}
        guard proposed.fitsPaper,
              next.allSatisfy({PaperBoardGeometry.limit.contains($0.at.x) && PaperBoardGeometry.limit.contains($0.at.y)})
        else{throw PersonalStorageError.paperOverflow}
        return proposed
    }

}


// MARK: - Direct layout (MF-20261213-LAYOUT L01/L02)
// A single geometry source for the library glyphs and actual paper frames.
// Ratios describe the collage, not the journal page.
enum JournalDirectLayout {
    enum Pattern: String, CaseIterable {
        case balanced, columns, heroLeading, heroTop, horizontal, vertical
        var title:String {
            switch self {
            case .balanced:return studioText("均衡","Balanced")
            case .columns:return studioText("分列","Columns")
            case .heroLeading:return studioText("左主图","Lead left")
            case .heroTop:return studioText("上主图","Lead top")
            case .horizontal:return studioText("横向","Horizontal")
            case .vertical:return studioText("纵向","Vertical")
            }
        }
    }
    struct Choice: Identifiable, Equatable {
        let pattern:Pattern
        let ratio:Double
        let recipeID:String?
        init(pattern:Pattern,ratio:Double,recipeID:String?=nil) {
            self.pattern=pattern;self.ratio=ratio;self.recipeID=recipeID
        }
        var recipe:DirectLayoutCatalog.Recipe? {recipeID.flatMap{DirectLayoutCatalog.byID[$0]}}
        var title:String {recipeID ?? pattern.title}
        var singleTitle:String {
            switch recipeID {
            case "L01-01":return studioText("原始比例","Original")
            case "L01-02":return studioText("方形","Square")
            case "L01-03":return studioText("竖幅","Portrait")
            case "L01-04":return studioText("横幅","Landscape")
            case "L01-05":return studioText("宽幅","Wide")
            case "L01-06":return studioText("上方留图","Upper")
            case "L01-07":return studioText("居中留白","Centered")
            case "L01-08":return studioText("下方留图","Lower")
            default:return title
            }
        }
        var id:String {
            let scaled=(ratio*10000).rounded()
            guard scaled.isFinite,scaled>=1,scaled<=1_000_000 else{return pattern.rawValue+":invalid"}
            return "\(recipeID ?? pattern.rawValue):\(Int(scaled))"
        }
        func frames(count:Int,in bounds:CGRect,gap:CGFloat)->[CGRect] {
            if let recipe {return recipe.count==count ? recipe.frames(in:bounds,gap:gap):[]}
            return JournalDirectLayout.frames(count:count,pattern:pattern,in:bounds,gap:gap)
        }
    }
    static func fit(_ ratio:Double,in bounds:CGRect)->CGRect {
        guard ratio.isFinite,(0.01...100).contains(ratio),bounds.origin.x.isFinite,bounds.origin.y.isFinite,
              bounds.width.isFinite,bounds.height.isFinite,bounds.width>0,bounds.height>0 else{return .zero}
        let w=min(bounds.width,bounds.height*CGFloat(ratio)), h=w/CGFloat(ratio)
        return CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h)
    }
    private static func rows(_ count:Int,number:Int,in r:CGRect,gap:CGFloat)->[CGRect] {
        let n=max(1,min(count,number))
        let h=(r.height-gap*CGFloat(n-1))/CGFloat(n)
        guard h>0 else{return []}
        let per=count/n, extra=count%n
        var result:[CGRect]=[]
        for row in 0..<n {
            let k=per+(row<extra ? 1:0)
            let w=(r.width-gap*CGFloat(k-1))/CGFloat(k)
            guard w>0 else{return []}
            for col in 0..<k {
                result.append(CGRect(x:r.minX+CGFloat(col)*(w+gap),y:r.minY+CGFloat(row)*(h+gap),width:w,height:h))
            }
        }
        return result
    }
    static func frames(count:Int,pattern:Pattern,in r:CGRect,gap:CGFloat)->[CGRect] {
        guard count>0,count<=100,r.origin.x.isFinite,r.origin.y.isFinite,r.width.isFinite,r.height.isFinite,
              r.width>0,r.height>0,gap.isFinite,gap>=0,(0.0001...10000).contains(r.width/r.height) else{return []}
        if count==1{return [r]}
        let rowCount=max(1,min(count,Int(sqrt(Double(count)*Double(r.height/r.width)).rounded())))
        switch pattern {
        case .balanced:return rows(count,number:rowCount,in:r,gap:gap)
        case .columns:
            let transposed=CGRect(x:r.minY,y:r.minX,width:r.height,height:r.width)
            let n=max(1,min(count,Int(sqrt(Double(count)*Double(r.width/r.height)).rounded())))
            return rows(count,number:n,in:transposed,gap:gap).map{CGRect(x:$0.minY,y:$0.minX,width:$0.height,height:$0.width)}
        case .heroLeading:
            let w=(r.width-gap)*0.58
            let a=CGRect(x:r.minX,y:r.minY,width:w,height:r.height)
            let b=CGRect(x:a.maxX+gap,y:r.minY,width:r.maxX-a.maxX-gap,height:r.height)
            return [a]+rows(count-1,number:max(1,Int(sqrt(Double(count-1)*Double(b.height/max(1,b.width))).rounded())),in:b,gap:gap)
        case .heroTop:
            let h=(r.height-gap)*0.58
            let a=CGRect(x:r.minX,y:r.minY,width:r.width,height:h)
            let b=CGRect(x:r.minX,y:a.maxY+gap,width:r.width,height:r.maxY-a.maxY-gap)
            return [a]+rows(count-1,number:max(1,Int(sqrt(Double(count-1)*Double(b.height/max(1,b.width))).rounded())),in:b,gap:gap)
        case .horizontal:return rows(count,number:1,in:r,gap:gap)
        case .vertical:return rows(count,number:count,in:r,gap:gap)
        }
    }
    static func gap(for bounds:CGRect,count:Int)->CGFloat {
        min(8.16,min(bounds.width,bounds.height)/CGFloat(max(8,count*2)))
    }
    static func candidates(count:Int,ratio:Double,in paper:CGRect)->[Choice] {
        guard count>=1,count<=100,ratio.isFinite,(0.01...100).contains(ratio) else{return []}
        let rect=fit(ratio,in:paper.insetBy(dx:11.9,dy:11.9))
        if count<=12 {
            return (DirectLayoutCatalog.byCount[count] ?? []).filter{abs($0.ratio-ratio)<0.0001}.map{Choice(pattern:.balanced,ratio:$0.ratio,recipeID:$0.id)}
        }
        var seen=Set<String>()
        return Pattern.allCases.compactMap { pattern in
            let choice=Choice(pattern:pattern,ratio:ratio)
            let slots=choice.frames(count:count,in:rect,gap:gap(for:rect,count:count))
            guard slots.count==count,slots.allSatisfy({$0.width>=12 && $0.height>=12}) else{return nil}
            let key=slots.map {r in [r.minX,r.minY,r.width,r.height].map{String(format:"%.2f",Double($0))}.joined(separator:",")}.sorted().joined(separator:";")
            return seen.insert(key).inserted ? choice:nil
        }
    }
    private static let catalogChoicesByCount=DirectLayoutCatalog.byCount.mapValues { recipes in
        recipes.map{Choice(pattern:.balanced,ratio:$0.ratio,recipeID:$0.id)}
    }
    static func allCatalogChoices(count:Int)->[Choice] {
        catalogChoicesByCount[count] ?? []
    }
    static func recommended(_ items:[PersonalLayer],in paper:CGRect)->Choice? {
        if items.count==1,var item=items.first {
            // The original-ratio choice must not drift to the last selected
            // collage frame. Use the pre-layout source frame when available.
            if let source=item.naturalSourceFrame {source.apply(to:&item)}
            let size=item.logicalSize()
            let ratio=(min(10,max(0.1,Double(size.width/max(0.01,size.height))))*10000).rounded()/10000
            return Choice(pattern:.balanced,ratio:ratio,recipeID:"L01-01")
        }
        let ratio=Double(paper.width/paper.height)
        return preferred(items,in:paper,ratio:ratio).first
    }
    /// The natural-ratio entry stays first; fixed-ratio and whitespace
    /// alternatives are explicit user choices, never an automatic crop.
    static func singleChoices(_ item:PersonalLayer,in paper:CGRect)->[Choice] {
        guard let original=recommended([item],in:paper) else{return []}
        return [original]+allCatalogChoices(count:1).filter { choice in
            guard choice.recipeID != "L01-01" else{return false}
            return choice.recipe?.isWhitespace == true || abs(choice.ratio-original.ratio)>=0.0001
        }
    }
    static func preferred(_ items:[PersonalLayer],in paper:CGRect,ratio:Double)->[Choice] {
        let exact=candidates(count:items.count,ratio:ratio,in:paper)
        let options=items.count<=12 ? allCatalogChoices(count:items.count):exact
        return rank(items,in:paper,options:options)
    }
    static func ranked(_ items:[PersonalLayer],in paper:CGRect,ratio:Double)->[Choice] {
        rank(items,in:paper,options:candidates(count:items.count,ratio:ratio,in:paper))
    }
    private static func rank(_ items:[PersonalLayer],in paper:CGRect,options:[Choice])->[Choice] {
        let options=options.filter{$0.recipe?.isWhitespace != true}
        // Prefer low crop cost, with a small bias toward balanced grids.
        func cost(_ choice:Choice)->Double {
            let safe=paper.insetBy(dx:13.6,dy:13.6)
            let b=fit(choice.ratio,in:safe)
            let slots=choice.frames(count:items.count,in:b,gap:gap(for:b,count:items.count))
            guard slots.count==items.count,slots.allSatisfy({$0.width>=12 && $0.height>=12}) else{return .infinity}
            let coverage=Double(b.width*b.height/max(1,safe.width*safe.height))
            let cropCost=zip(items,slots).reduce(0.0){sum,pair in
                let (item,slot)=pair
                let size=item.logicalSize()
                let aspect=item.isPhoto ? item.logicalAspect:Double(size.width/max(0.01,size.height))
                return sum+abs(log(max(0.01,aspect)/Double(slot.width/slot.height)))
            }
            return cropCost/Double(max(1,items.count)) + (1-coverage)*0.8 + (choice.pattern == .balanced ? 0 : 0.02)
        }
        typealias RankedChoice = (index: Int, choice: Choice, cost: Double)
        var rankedOptions: [RankedChoice] = []
        rankedOptions.reserveCapacity(options.count)
        for (index, choice) in options.enumerated() {
            let score: Double = cost(choice)
            if score.isFinite {rankedOptions.append((index: index, choice: choice, cost: score))}
        }
        rankedOptions.sort { (a: RankedChoice, b: RankedChoice) -> Bool in
            let delta: Double = abs(a.cost - b.cost)
            if delta < 0.000001 { return a.index < b.index }
            return a.cost < b.cost
        }
        return rankedOptions.map { $0.choice }
    }
    static func arranged(_ incoming:[PersonalLayer],choice:Choice,in rect:CGRect,group:UUID,initial:Bool)throws->[PersonalLayer] {
        let frames=choice.frames(count:incoming.count,in:rect,gap:gap(for:rect,count:incoming.count))
        guard frames.count==incoming.count else{throw PersonalStorageError.paperOverflow}
        return try zip(incoming,frames).enumerated().map { index,pair in
            var item=try placed(pair.0,in:pair.1,group:group,choiceID:choice.id,index:index,initial:initial)
            if initial {item.directLayoutGap=Double(gap(for:rect,count:incoming.count));item.directLayoutMargin=13.6}
            item.directLayoutOuterBounds=rect
            return item
        }
    }
    static func placed(_ original:PersonalLayer,in frame:CGRect,group:UUID,choiceID:String,index:Int,initial:Bool)throws->PersonalLayer {
        var layer=original
        guard layer.locked != true,frame.width>=12,frame.height>=12 else{throw PersonalStorageError.paperOverflow}
        layer.angle=0
        if layer.directLayoutGroup==nil {
            layer.naturalSourceFrame=JournalNaturalSourceFrame(layer)
            layer.previousCollage=nil
        }
        if layer.isPhoto && layer.displayPhotoShape.isRectangular && layer.photoContour==nil {
            let pad=layer.photoPadding
            let availableWidth=Double(frame.width)-2*Double(pad.side)
            let availableHeight=Double(frame.height)-Double(pad.side+pad.bottom)
            let fit:CGSize
            if layer.directLayoutContainsPhoto {
                let crop=layer.naturalSourceFrame?.crop ?? PhotoCrop()
                let aspect=min(100,max(0.01,(layer.photoAspect ?? 1)*crop.width/max(0.001,crop.height)))
                let width=min(availableWidth,availableHeight*aspect)
                fit=CGSize(width:width,height:width/aspect)
                layer.crop=layer.naturalSourceFrame?.crop
            } else {
                fit=CGSize(width:availableWidth,height:availableHeight)
                if let cover=layer.directLayoutCoverCrop {layer.crop=cover}
            }
            let w=Double(fit.width),h=Double(fit.height)
            let minimum=layer.directLayoutContainsPhoto ? 0.1:12.0
            guard (minimum...680).contains(w),(minimum...680).contains(h) else{throw PersonalStorageError.paperOverflow}
            // Keep the authored source crop; effectivePhotoCrop fits the new
            // frame non-destructively, so switching back can recover it.
            layer.photoFrameWidth=w;layer.photoFrameHeight=h
            layer.photoRatioLocked=true;layer.scale=1
            if initial && layer.cornerFraction==nil {layer.cornerFraction=0.09}
        } else {
            let size=layer.logicalSize()
            guard size.width>0,size.height>0 else{throw PersonalStorageError.invalid}
            let scale=layer.displayScale*Double(min(frame.width/size.width,frame.height/size.height))
            if layer.isSticker && scale<0.25 {
                // Small dense grids retain the full transparent silhouette.
                let edge=layer.templateStickerBaseEdge ?? 108.8
                let resized=edge*scale/0.25
                guard (JournalFreeStickerImport.minimumStoredEdge...JournalFreeStickerImport.maximumStoredEdge).contains(resized) else{throw PersonalStorageError.paperOverflow}
                layer.templateStickerBaseEdge=resized;layer.scale=0.25
            } else {
                guard scale>=0.25 else{throw PersonalStorageError.paperOverflow}
                if layer.isSticker && scale>2.5 {
                    // A dense slot may have reduced the base edge earlier.
                    // Re-expanding into a roomy slot must recover that size,
                    // not cap an already shrunken edge permanently.
                    let edge=layer.templateStickerBaseEdge ?? 108.8
                    let restored=min(JournalFreeStickerImport.maximumStoredEdge,edge*scale/2.5)
                    if restored != edge {layer.templateStickerBaseEdge=restored}
                }
                layer.scale=min(2.5,scale)
            }
        }
        layer.at=LayerPoint(x:Double(frame.midX/340),y:Double(frame.midY/340))
        layer.directLayoutGroup=group;layer.directLayoutChoice=choiceID;layer.directLayoutOrder=index
        let occupied=PaperBoardGeometry.occupied([layer])
        guard occupied.minX>=frame.minX-0.02,occupied.minY>=frame.minY-0.02,
              occupied.maxX<=frame.maxX+0.02,occupied.maxY<=frame.maxY+0.02 else{throw PersonalStorageError.paperOverflow}
        let size=layer.logicalSize()
        layer.directLayoutSlotFit=CGSize(width:max(1,frame.width/max(0.001,size.width)),height:max(1,frame.height/max(0.001,size.height)))
        return layer
    }

    /// A slot gesture edits the effective source window, never the frame.
    static func slotCrop(_ page:PersonalPage,id:UUID,anchor:CGPoint,zoom:Double,translation:CGSize)throws->PersonalPage {
        guard let i=page.items.firstIndex(where:{$0.id==id}),zoom.isFinite,zoom>0,
              translation.width.isFinite,translation.height.isFinite else{throw PersonalStorageError.invalid}
        let item=page.items[i]
        guard item.isPhoto,item.locked != true,item.directLayoutGroup != nil,item.explicitPhotoFrame,!item.directLayoutContainsPhoto else{throw PersonalStorageError.invalid}
        if abs(zoom-1)<0.000001 && abs(translation.width)<0.000001 && abs(translation.height)<0.000001 {return page}
        let size=CGSize(width:item.photoContentWidth*item.displayScale,height:item.photoContentHeight*item.displayScale)
        guard size.width>0,size.height>0 else{throw PersonalStorageError.invalid}
        let center=CGPoint(x:item.at.x*340,y:item.at.y*340)
        let local=EditorV3Geometry.rotatedVector(CGPoint(x:anchor.x-center.x,y:anchor.y-center.y),angle:-item.angle)
        let delta=EditorV3Geometry.rotatedVector(CGPoint(x:translation.width,y:translation.height),angle:-item.angle)
        let window=item.effectivePhotoCrop
        let original=PhotoCrop(x:window.minX,y:window.minY,width:window.width,height:window.height)
        let focus=CGPoint(x:0.5+local.x/size.width,y:0.5+local.y/size.height)
        let crop=EditorV3Geometry.focusedCrop(original,dx:Double(delta.x/size.width),dy:Double(delta.y/size.height),zoom:zoom,anchor:focus)
        guard crop.valid else{throw PersonalStorageError.invalid}
        if crop==original{return page}
        var next=page
        next.items[i].crop=crop
        return next
    }

    static func swapped(_ page:PersonalPage,first:UUID,second:UUID)throws->PersonalPage {
        guard first != second,
              let a=page.items.firstIndex(where:{$0.id==first}),
              let b=page.items.firstIndex(where:{$0.id==second}) else{throw PersonalStorageError.invalid}
        let lhs=page.items[a],rhs=page.items[b]
        guard let group=lhs.directLayoutGroup,group==rhs.directLayoutGroup,
              let choice=lhs.directLayoutChoice,choice==rhs.directLayoutChoice,
              lhs.locked != true,rhs.locked != true else{throw PersonalStorageError.invalid}
        // Use the target's authored local frame, not its rotation-inflated
        // axis-aligned bounding box. The angle belongs to the target slot.
        func slot(_ layer:PersonalLayer)->CGRect {
            let size=layer.logicalSize(),fit=layer.directLayoutSlotFit ?? CGSize(width:1,height:1)
            let w=size.width*fit.width,h=size.height*fit.height
            return CGRect(x:CGFloat(layer.at.x*340)-w/2,y:CGFloat(layer.at.y*340)-h/2,width:w,height:h)
        }
        var next=page
        next.items[a]=try placed(lhs,in:slot(rhs),group:group,choiceID:choice,index:rhs.directLayoutOrder ?? b,initial:false)
        next.items[b]=try placed(rhs,in:slot(lhs),group:group,choiceID:choice,index:lhs.directLayoutOrder ?? a,initial:false)
        next.items[a].angle=rhs.angle
        next.items[b].angle=lhs.angle
        next.items[a].directLayoutOuterBounds=rhs.directLayoutOuterBounds
        next.items[b].directLayoutOuterBounds=lhs.directLayoutOuterBounds
        guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return next
    }
    static func initial(_ incoming:[PersonalLayer],on page:PersonalPage,choice explicit:Choice?=nil)throws->[PersonalLayer] {
        guard !incoming.isEmpty else{return []}
        let paper=page.fixedBounds ?? JournalPaperRatio.portrait.extent
        let options:[Choice]
        if let explicit {
            let available=incoming.count==1 ? singleChoices(incoming[0],in:paper):allCatalogChoices(count:incoming.count)
            guard available.contains(explicit) else{throw PersonalStorageError.invalid}
            options=[explicit]
        } else {
            let preferred=incoming.count==1 ? [recommended(incoming,in:paper)].compactMap{$0}:preferred(incoming,in:paper,ratio:Double(paper.width/paper.height))
            options=preferred.isEmpty ? allCatalogChoices(count:incoming.count).filter{$0.recipe?.isWhitespace != true}:preferred
        }
        guard !options.isEmpty else{throw PersonalStorageError.paperOverflow}
        let safe=paper.insetBy(dx:13.6,dy:13.6)
        let obstacles=page.items.map{PaperBoardGeometry.occupied([$0])}.filter{!$0.isNull}
        let group=UUID()
        // New empty papers fill the safe region. Existing pages search real
        // vacant regions without moving or reordering any prior item.
        for factor in [1.0,0.85,0.7,0.55,0.4,0.3] {
            let w=safe.width*CGFloat(factor),h=safe.height*CGFloat(factor)
            for y in [0.5,0,1,0.25,0.75] {
                for x in [0.5,0,1,0.25,0.75] {
                    let area=CGRect(x:safe.minX+(safe.width-w)*CGFloat(x),y:safe.minY+(safe.height-h)*CGFloat(y),width:w,height:h)
                    for choice in options {
                        let rect=fit(choice.ratio,in:area)
                        guard !obstacles.contains(where:{$0.intersects(rect)}) else{continue}
                        if let result=try? arranged(incoming,choice:choice,in:rect,group:group,initial:true) {return result}
                    }
                }
            }
        }
        throw PersonalStorageError.paperOverflow
    }
    /// Explicitly append to one existing group, without fitting the whole
    /// page or touching other authored layers. The caller commits atomically.
    static func expanded(_ page:PersonalPage,group:UUID,incoming:[PersonalLayer])throws->PersonalPage {
        let members=page.items.filter{$0.directLayoutGroup==group}.enumerated().sorted {
            ($0.element.directLayoutOrder ?? $0.offset)<($1.element.directLayoutOrder ?? $1.offset)
        }.map(\.element)
        guard let first=members.first,!incoming.isEmpty,members.count+incoming.count<=12,
              members.allSatisfy({$0.hasMedia && $0.locked != true}) else{throw PersonalStorageError.invalid}
        let all=members+incoming
        let paper=page.fixedBounds ?? page.boardExtent()
        let margin=first.directLayoutMargin ?? 13.6
        let safe=paper.insetBy(dx:CGFloat(margin),dy:CGFloat(margin))
        let old=outerBounds(members,choice:choice(first.directLayoutChoice))
        let available=old.intersection(safe)
        guard !available.isNull,available.width>=12,available.height>=12 else{throw PersonalStorageError.paperOverflow}
        let options=preferred(all,in:available.insetBy(dx:-13.6,dy:-13.6),ratio:Double(available.width/available.height))
        for option in options {
            let rect=fit(option.ratio,in:available)
            let defaultGap=gap(for:rect,count:all.count)
            let actualGap=min(CGFloat(first.directLayoutGap ?? Double(defaultGap)),defaultGap)
            let frames=option.frames(count:all.count,in:rect,gap:actualGap)
            guard frames.count==all.count else{continue}
            var placedItems:[PersonalLayer]=[]
            for (i,pair) in zip(all,frames).enumerated() {
                guard var item=try? placed(pair.0,in:pair.1,group:group,choiceID:option.id,index:i,initial:i>=members.count) else{break}
                item.directLayoutMargin=margin;item.directLayoutGap=Double(actualGap);item.directLayoutOuterBounds=rect
                placedItems.append(item)
            }
            guard placedItems.count==all.count else{continue}
            let changes=Dictionary(uniqueKeysWithValues:placedItems.map{($0.id,$0)})
            var next=page
            next.items=page.items.map{changes[$0.id] ?? $0}+Array(placedItems.dropFirst(members.count))
            if next.fitsPaper {return next}
        }
        throw PersonalStorageError.paperOverflow
    }
    static func reflow(_ page:PersonalPage,ids:Set<UUID>,choice:Choice)throws->PersonalPage {
        let picked=page.items.filter{ids.contains($0.id)}
        guard picked.count==ids.count,!picked.isEmpty,picked.allSatisfy({$0.hasMedia && $0.locked != true}) else{throw PersonalStorageError.invalid}
        // Explicit multi-select can include only part of an existing group.
        // Reflowing that subset must not silently retain the old group ID,
        // which would make future whole-group edits include unselected peers.
        let existingGroup=picked.first?.directLayoutGroup
        let sameGroup=existingGroup.map { group in
            picked.allSatisfy{$0.directLayoutGroup==group} &&
                Set(page.items.filter{$0.directLayoutGroup==group}.map(\.id))==ids
        } ?? false
        guard picked.count<=12 || sameGroup else{throw PersonalStorageError.invalid}
        let members=sameGroup ? picked.enumerated().sorted { a,b in
            let ai=a.element.directLayoutOrder ?? a.offset,bi=b.element.directLayoutOrder ?? b.offset
            return ai==bi ? a.offset<b.offset:ai<bi
        }.map(\.element):picked
        let paper=page.fixedBounds ?? page.boardExtent()
        let margin=members.first?.directLayoutMargin ?? 13.6
        let safe=paper.insetBy(dx:CGFloat(margin),dy:CGFloat(margin))
        let old=outerBounds(members,choice:Self.choice(members.first?.directLayoutChoice))
        let group=(sameGroup ? members.first?.directLayoutGroup:nil) ?? UUID()
        let oldRatio=members.first?.directLayoutChoice.flatMap{Double($0.split(separator:":").last ?? "")}.map{$0/10000} ?? Double(old.width/max(1,old.height))
        let oldFull=fit(oldRatio,in:safe)
        let factor=min(1,max(0.08,max(old.width/max(1,oldFull.width),old.height/max(1,oldFull.height))))
        let full=fit(choice.ratio,in:safe)
        // Keep normalized group size across ratios instead of repeatedly
        // fitting into the previous aspect's smaller box.
        let sized=CGRect(x:0,y:0,width:full.width*factor,height:full.height*factor)
        let cx=min(safe.maxX-sized.width/2,max(safe.minX+sized.width/2,old.midX))
        let cy=min(safe.maxY-sized.height/2,max(safe.minY+sized.height/2,old.midY))
        let rect=CGRect(x:cx-sized.width/2,y:cy-sized.height/2,width:sized.width,height:sized.height)
        // An ungrouped explicit selection may be a tiny overlapping stack.
        let target=sameGroup ? rect:fit(choice.ratio,in:safe)
        let actualGap=members.first?.directLayoutGap ?? Double(gap(for:target,count:members.count))
        let slots=choice.frames(count:members.count,in:target,gap:CGFloat(actualGap))
        guard slots.count==members.count else{throw PersonalStorageError.paperOverflow}
        let changed=try zip(members,slots).enumerated().map { index,pair in
            var item=try placed(pair.0,in:pair.1,group:group,choiceID:choice.id,index:index,initial:false)
            item.directLayoutGap=actualGap;item.directLayoutMargin=margin
            item.directLayoutOuterBounds=target
            return item
        }
        let byID=Dictionary(uniqueKeysWithValues:changed.map{($0.id,$0)})
        var result=page
        result.items=page.items.map{byID[$0.id] ?? $0}
        guard result.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return result
    }
}

struct JournalDirectLayoutLibrary:View {
    let page:PersonalPage
    let ids:Set<UUID>
    var ink:Color = .primary
    let choose:(JournalDirectLayout.Choice)->Void
    @Binding var ratioFilter:String
    @Binding var scrollID:String?
    var allowedChoiceIDs:Set<String>?=nil
    // Creation on an existing page previews the exact solved placement;
    // ordinary editor layout glyphs keep their original appearance.
    var placementBounds:[String:CGRect]=[:]
    @State private var recommendation:JournalDirectLayout.Choice?
    @State private var expanded=false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var recommendationKey:String {
        let items=members.map{item in
            let size=item.logicalSize()
            return item.id.uuidString+":"+String(item.isPhoto ? item.logicalAspect:Double(size.width/max(0.01,size.height)))
        }.joined(separator:";")
        return String(Double(paper.width))+":"+String(Double(paper.height))+":"+items
    }
    private var ratios:[(String,Double)] {[
        ("3:4",0.75),("1:1",1),("4:3",4.0/3),
        ("2:3",2.0/3),("4:5",0.8),("3:2",1.5),("16:9",16.0/9),("9:16",9.0/16)]}
    private var paper:CGRect {page.fixedBounds ?? page.boardExtent()}
    private var members:[PersonalLayer] {page.items.filter{ids.contains($0.id) && $0.locked != true && $0.hasMedia}}
    private var available:[JournalDirectLayout.Choice] {
        let items=members
        if items.count==1,let item=items.first {return JournalDirectLayout.singleChoices(item,in:paper)}
        if items.count<=12 {return JournalDirectLayout.allCatalogChoices(count:items.count)}
        return ratios.flatMap{JournalDirectLayout.ranked(items,in:paper,ratio:$0.1)}
    }
    private func ratioKey(_ choice:JournalDirectLayout.Choice)->String? {
        ratios.first{abs($0.1-choice.ratio)<0.0001}?.0
    }
    private func ordered(_ choices:[JournalDirectLayout.Choice],keys:[String])->[JournalDirectLayout.Choice] {
        // Single-media choices already have a deliberate order. With no
        // filter chips, the general ratio bucketing would drop known ratios.
        if members.count==1 {return choices}
        if ratioFilter != "all",keys.contains(ratioFilter) {
            return choices.filter{ratioKey($0)==ratioFilter}
        }
        var result=keys.flatMap{key in choices.filter{ratioKey($0)==key}}
        result += choices.filter{ratioKey($0)==nil}
        if let recommended=recommendation ?? members.first.flatMap({JournalDirectLayout.choice($0.directLayoutChoice)}),let index=result.firstIndex(of:recommended) {
            result.remove(at:index);result.insert(recommended,at:0)
        }
        return result
    }
    private func ratioButton(_ key:String)->some View {
        let ratio=ratios.first(where:{$0.0==key})?.1 ?? 1
        let selected=ratioFilter==key
        return Button {ratioFilter=key;scrollID=nil} label:{
            VStack(spacing:3) {
                if key=="all" {Image(systemName:"square.grid.2x2").font(.system(size:17))}
                else {
                    let rect=JournalDirectLayout.fit(ratio,in:CGRect(x:0,y:0,width:23,height:21))
                    RoundedRectangle(cornerRadius:2).strokeBorder(lineWidth:1.3)
                        .frame(width:rect.width,height:rect.height).frame(width:23,height:21)
                }
                Text(key=="all" ? studioText("全部","All"):key).font(.caption2)
            }.foregroundStyle(selected ? ink:Color.secondary)
                .frame(minWidth:44,minHeight:44)
                .background(selected ? ink.opacity(0.10):Color.clear,in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
            .accessibilityIdentifier("layout-ratio-"+key)
    }
    private func thumbnail(_ choice:JournalDirectLayout.Choice,selected:Bool,count:Int)->some View {
        Canvas {context,size in
            let solved=placementBounds[choice.id]
            let bounds=solved ?? JournalDirectLayout.fit(choice.ratio,in:paper.insetBy(dx:13.6,dy:13.6))
            guard bounds.width>0,bounds.height>0 else{return}
            let frames=choice.frames(count:count,in:bounds,gap:JournalDirectLayout.gap(for:bounds,count:count))
            let reference=solved == nil ? bounds:paper
            guard reference.width>0,reference.height>0 else{return}
            let b=JournalDirectLayout.fit(Double(reference.width/reference.height),in:CGRect(origin:.zero,size:size).insetBy(dx:5,dy:5))
            let scale=b.width/reference.width
            if count==1 || solved != nil {
                // The outer paper guide makes whitespace and vertical
                // placement legible, without becoming part of the artwork.
                context.stroke(Path(roundedRect:b,cornerRadius:2),with:.color(ink.opacity(0.20)),lineWidth:0.65)
            }
            for frame in frames {
                let slot=CGRect(x:b.minX+(frame.minX-reference.minX)*scale,y:b.minY+(frame.minY-reference.minY)*scale,width:frame.width*scale,height:frame.height*scale)
                let radius=min(slot.width,slot.height)*0.09
                context.stroke(Path(roundedRect:slot,cornerRadius:radius),with:.color(selected ? ink:Color.secondary),lineWidth:selected ? 1.4:0.85)
            }
        }.frame(height:48)
    }
    private func tile(_ option:JournalDirectLayout.Choice,selected:Bool,count:Int,index:Int)->some View {
        Button {choose(option)} label:{
            VStack(spacing:1) {
                thumbnail(option,selected:selected,count:count)
                if count==1 {
                    Text(option.singleTitle).font(.caption2).lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(selected ? ink:Color.secondary)
                }
            }.frame(maxWidth:.infinity,minHeight:44)
                .background(selected ? ink.opacity(0.09):Color.clear,in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).stroke(selected ? ink.opacity(0.65):Color.clear,lineWidth:1))
        }.buttonStyle(.plain)
            .accessibilityLabel(count==1 ? option.singleTitle:studioText("版式","Layout")+" "+String(index+1)+" "+(ratioKey(option) ?? "")+(option.recipe?.isWhitespace == true ? studioText(" 留白"," Whitespace"):""))
            .accessibilityAddTraits(selected ? .isSelected:[])
            .accessibilityIdentifier("direct-layout-"+option.id)
    }
    var body:some View {
        let choices=available.filter{allowedChoiceIDs?.contains($0.id) ?? true}
        let keys=members.count==1 ? []:ratios.filter{pair in choices.contains{abs($0.ratio-pair.1)<0.0001}}.map{$0.0}
        let options=ordered(choices,keys:keys)
        let selectedID=members.first?.directLayoutChoice
        return VStack(alignment:.leading,spacing:6) {
            if members.count != 1 {
            HStack(spacing:4) {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:4) {
                        ForEach(["all"]+keys,id:\.self) {key in ratioButton(key)}
                    }
                }
                if options.count>10 {
                    Button {
                        withAnimation(JournalMotion.panel(reduced:reduceMotion)) {expanded.toggle()}
                    } label:{
                        Image(systemName:expanded ? "chevron.down":"chevron.up")
                            .font(.system(size:13,weight:.medium))
                            .foregroundStyle(ink)
                            .frame(width:44,height:44)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(expanded ? studioText("收起版式","Collapse layouts"):studioText("展开版式","Expand layouts"))
                        .accessibilityIdentifier("layout-gallery-expand")
                }
            }
            }
            if members.isEmpty {
                Text(studioText("选择素材排版","Choose media")).font(.caption)
            } else if options.isEmpty {
                Text(studioText("此比例没有适合的布局","No layout fits this ratio")).font(.caption)
            } else {
                ScrollView {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(minimum:44),spacing:5),count:5),spacing:5) {
                        ForEach(Array(options.enumerated()),id:\.element.id) { index,option in
                            tile(option,selected:selectedID==option.id,count:members.count,index:index).id(option.id)
                        }
                    }.scrollTargetLayout()
                }.scrollPosition(id:$scrollID).frame(maxHeight:members.count==1 ? 140:(expanded && options.count>10 ? 214:108))
                    .accessibilityIdentifier("layout-gallery")
            }
        }.task(id:recommendationKey) {
            recommendation=JournalDirectLayout.recommended(members,in:paper)
            if ratioFilter != "all" && !keys.contains(ratioFilter) {ratioFilter="all";scrollID=nil}
        }
    }
}

// MARK: - Direct group editing (L03/L04)
enum DirectLayoutSelection:Equatable {
    case none, single(UUID), layout(UUID), multi(Set<UUID>)
    func tapping(_ id:UUID)->Self {
        if case .single(let selected)=self,selected==id {return .none}
        return .single(id)
    }
}

extension JournalDirectLayout {
    enum Parameter:Equatable {case gap,margin,corner,size,shape}
    static func members(_ page:PersonalPage,group:UUID)->[PersonalLayer] {
        page.items.filter{$0.directLayoutGroup==group && $0.hasMedia && $0.locked != true}
    }
    static func groupBounds(_ page:PersonalPage,ids:Set<UUID>)->CGRect {
        PaperBoardGeometry.occupied(page.items.filter{ids.contains($0.id)})
    }
    static func choice(_ id:String?)->Choice? {
        guard let id else{return nil}
        let parts=id.split(separator:":")
        guard parts.count==2,let ratio=Double(parts[1]),ratio.isFinite,(1000...100000).contains(ratio) else{return nil}
        let key=String(parts[0])
        if key=="L01-01" {return Choice(pattern:.balanced,ratio:ratio/10000,recipeID:key)}
        if let recipe=DirectLayoutCatalog.byID[key],abs(recipe.ratio-ratio/10000)<0.0001 {
            return Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:key)
        }
        guard let pattern=Pattern(rawValue:key) else{return nil}
        return Choice(pattern:pattern,ratio:ratio/10000)
    }
    // Recover a whitespace recipe's outer frame from its visible union for reflow.
    // Independently edited/contained items can make this an estimate; no media is moved here.
    static func outerBounds(_ layers:[PersonalLayer],choice:Choice?)->CGRect {
        let actual=PaperBoardGeometry.occupied(layers)
        if let first=layers.first,let bounds=first.directLayoutOuterBounds,
           bounds.width>0,bounds.height>0,[bounds.minX,bounds.minY,bounds.width,bounds.height].allSatisfy(\.isFinite),
           layers.allSatisfy({$0.directLayoutGroup==first.directLayoutGroup && $0.directLayoutOuterBounds==bounds}) {
            return bounds
        }
        guard let recipe=choice?.recipe,recipe.isWhitespace,actual.width>0,actual.height>0 else{return actual}
        let unit=recipe.slots.reduce(CGRect.null){$0.union($1)}
        guard unit.width>0,unit.height>0 else{return actual}
        let w=actual.width/unit.width,h=actual.height/unit.height
        return CGRect(x:actual.minX-unit.minX*w,y:actual.minY-unit.minY*h,width:w,height:h)
    }
    /// Move the authored recipe frame only for a complete group transform.
    /// Independent member edits leave it unchanged, so reflow restores the
    /// authored layout rather than fitting a visible/rotated media union.
    static func updateOuterBounds(source:PersonalPage,proposed:inout PersonalPage,ids:Set<UUID>) {
        let grouped=Dictionary(grouping:source.items.filter{$0.directLayoutGroup != nil},by:{$0.directLayoutGroup})
        let byID=Dictionary(uniqueKeysWithValues:proposed.items.map{($0.id,$0)})
        for members in grouped.values {
            guard let old=members.first,let bounds=old.directLayoutOuterBounds,
                  Set(members.map(\.id)).isSubset(of:ids),
                  let new=byID[old.id],old.angle==new.angle,
                  members.allSatisfy({$0.directLayoutOuterBounds==bounds && byID[$0.id]?.angle==$0.angle}) else{continue}
            let oldSize=old.logicalSize(),newSize=new.logicalSize()
            guard oldSize.width>0,newSize.width>0 else{continue}
            let factor=newSize.width/oldSize.width
            guard factor.isFinite,factor>0 else{continue}
            let x=new.at.x*340+(bounds.minX-old.at.x*340)*factor
            let y=new.at.y*340+(bounds.minY-old.at.y*340)*factor
            let transformed=CGRect(x:x,y:y,width:bounds.width*factor,height:bounds.height*factor)
            let memberIDs=Set(members.map(\.id))
            for i in proposed.items.indices where memberIDs.contains(proposed.items[i].id) {
                proposed.items[i].directLayoutOuterBounds=transformed
            }
        }
    }
    static func usablePaper(_ page:PersonalPage)->CGRect {page.fixedBounds ?? page.boardExtent()}
    static func sizeFraction(_ page:PersonalPage,ids:Set<UUID>)->Double {
        let bounds=groupBounds(page,ids:ids),paper=usablePaper(page)
        guard !bounds.isNull,bounds.width>0,bounds.height>0 else{return 1}
        // Size describes the physical paper budget; margin is a reflow parameter.
        return Double(max(bounds.width/max(1,paper.width),bounds.height/max(1,paper.height)))
    }
    // The scale and translation operate on the actual current geometry,
    // never rerun a recipe. Anchor is a fixed logical paper point.
    static func transformGroup(_ page:PersonalPage,ids:Set<UUID>,factor requested:Double=1,translation:CGSize = .zero,anchor:CGPoint?=nil)throws->PersonalPage {
        let moving=page.items.filter{ids.contains($0.id) && $0.hasMedia && $0.locked != true}
        guard moving.count==ids.count,!moving.isEmpty,requested.isFinite,requested>0,
              translation.width.isFinite,translation.height.isFinite else{throw PersonalStorageError.invalid}
        let box=PaperBoardGeometry.occupied(moving),paper=usablePaper(page)
        guard box.width>0,box.height>0 else{throw PersonalStorageError.invalid}
        if page.fixedBounds != nil {
            return try PaperPairGeometry.transformed(page,ids:ids,anchor:anchor ?? CGPoint(x:box.midX,y:box.midY),factor:requested,rotation:0,translation:translation,allowIndependentClipping:false)
        }
        let lower=max(0.25,moving.map{0.25/$0.displayScale}.max() ?? 1)
        let upper=min(2.5,moving.map{2.5/$0.displayScale}.min() ?? 1,Double(paper.width/box.width),Double(paper.height/box.height))
        guard lower<=upper+0.000001 else{throw PersonalStorageError.paperOverflow}
        let factor=min(upper,max(lower,requested))
        let pivot=anchor ?? CGPoint(x:box.midX,y:box.midY)
        let shift=CGSize(width:translation.width+(pivot.x-box.midX)*(1-CGFloat(factor)),
                         height:translation.height+(pivot.y-box.midY)*(1-CGFloat(factor)))
        // Clamp translation with the same bounds for fixed and legacy papers.
        let scaled=CGRect(x:box.midX-box.width*CGFloat(factor)/2,y:box.midY-box.height*CGFloat(factor)/2,
                          width:box.width*CGFloat(factor),height:box.height*CGFloat(factor))
        let bounded=CGSize(width:min(paper.maxX-scaled.maxX,max(paper.minX-scaled.minX,shift.width)),
                           height:min(paper.maxY-scaled.maxY,max(paper.minY-scaled.minY,shift.height)))
        var next=try JournalFixedLayout.transformDraft(page,ids:ids,translation:bounded,rotation:0,scale:factor)
        updateOuterBounds(source:page,proposed:&next,ids:ids)
        return next
    }
    static func positioned(_ page:PersonalPage,ids:Set<UUID>,x:Double?,y:Double?)throws->PersonalPage {
        let bounds=groupBounds(page,ids:ids),paper=usablePaper(page)
        guard !bounds.isNull else{throw PersonalStorageError.invalid}
        let dx=x.map{paper.minX+(paper.width-bounds.width)*CGFloat(min(1,max(0,$0)))-bounds.minX} ?? 0
        let dy=y.map{paper.minY+(paper.height-bounds.height)*CGFloat(min(1,max(0,$0)))-bounds.minY} ?? 0
        return try transformGroup(page,ids:ids,translation:CGSize(width:dx,height:dy))
    }
    static func settingContain(_ page:PersonalPage,ids:Set<UUID>,contain:Bool?,groupDefault:Bool)throws->PersonalPage {
        let members=page.items.filter{ids.contains($0.id)}
        guard let group=members.first?.directLayoutGroup,!members.isEmpty,members.count==ids.count,
              members.allSatisfy({$0.directLayoutGroup==group && $0.locked != true}),
              !groupDefault || Set(page.items.filter{$0.directLayoutGroup==group}.map(\.id))==ids else {
            throw PersonalStorageError.invalid
        }
        var next=page
        for i in next.items.indices where ids.contains(next.items[i].id) {
            let original=next.items[i]
            var item=original
            if groupDefault {item.directLayoutGroupContain=contain}
            else {
                guard item.isPhoto,item.displayPhotoShape.isRectangular,item.photoContour==nil else{throw PersonalStorageError.invalid}
                item.directLayoutContainOverride=contain
            }
            if item.isPhoto,item.displayPhotoShape.isRectangular,item.photoContour==nil,
               original.directLayoutContainsPhoto != item.directLayoutContainsPhoto,
               let choice=item.directLayoutChoice {
                if item.directLayoutContainsPhoto {item.directLayoutCoverCrop=original.normalizedCrop}
                else if let cover=item.directLayoutCoverCrop {item.crop=cover;item.directLayoutCoverCrop=nil}
                let size=item.logicalSize(),fit=item.directLayoutSlotFit ?? CGSize(width:1,height:1)
                let frame=CGRect(x:CGFloat(item.at.x*340)-size.width*fit.width/2,
                                 y:CGFloat(item.at.y*340)-size.height*fit.height/2,
                                 width:size.width*fit.width,height:size.height*fit.height)
                item=try placed(item,in:frame,group:group,choiceID:choice,index:item.directLayoutOrder ?? i,initial:false)
                item.angle=original.angle
                item.directLayoutOuterBounds=original.directLayoutOuterBounds
            }
            next.items[i]=item
        }
        guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return next
    }

    static func styled(_ page:PersonalPage,ids:Set<UUID>,parameter:Parameter,value:Double)throws->PersonalPage {
        guard value.isFinite else{throw PersonalStorageError.invalid}
        let moving=page.items.filter{ids.contains($0.id) && $0.hasMedia && $0.locked != true}
        guard moving.count==ids.count,!moving.isEmpty else{throw PersonalStorageError.invalid}
        if parameter == .size {
            return try transformGroup(page,ids:ids,factor:max(0.01,value)/max(0.01,sizeFraction(page,ids:ids)))
        }
        var next=page
        if parameter == .corner || parameter == .shape {
            guard parameter != .shape || (0...3).contains(value) else{throw PersonalStorageError.invalid}
            for i in next.items.indices where ids.contains(next.items[i].id) && next.items[i].isPhoto {
                var layer=next.items[i]
                let oldSize=layer.logicalSize()
                let oldFit=layer.directLayoutSlotFit
                if parameter == .corner {
                    guard layer.displayPhotoShape.isRectangular,layer.photoContour==nil else{continue}
                    layer.cornerFraction=min(0.5,max(0,value))
                } else {
                    layer.photoContour=nil
                    switch Int(value.rounded()) {
                    case 1:layer.photoShape = .square
                    case 2:layer.photoShape = .circle
                    default:layer.photoShape = .original
                    }
                    layer.cornerFraction=Int(value.rounded())==3 ? 0.12:0
                    let fit=oldFit ?? CGSize(width:1,height:1)
                    // The slot budget is independent of the current silhouette.
                    // Reuse it even after repeated circle/square/rectangle edits.
                    let budget=CGSize(width:oldSize.width*fit.width,height:oldSize.height*fit.height)
                    let wasSquare=next.items[i].displayPhotoShape.squareAspect
                    if layer.displayPhotoShape.squareAspect || wasSquare {
                        if layer.displayPhotoShape.squareAspect && layer.photoFrame?.requiresRectangle == true {
                            layer.photoFrame = .white
                        }
                        let pad=layer.photoPadding,scale=layer.displayScale
                        let width=Double(budget.width)/scale-2*Double(pad.side)
                        let height=Double(budget.height)/scale-Double(pad.side+pad.bottom)
                        let w:Double,h:Double
                        if layer.displayPhotoShape.squareAspect {
                            w=min(width,height);h=w
                        } else if layer.directLayoutContainsPhoto {
                            // Keep contain distinct from a full-slot cover when returning to a rectangle.
                            let crop=layer.naturalSourceFrame?.crop ?? PhotoCrop()
                            let aspect=min(100,max(0.01,(layer.photoAspect ?? 1)*crop.width/max(0.001,crop.height)))
                            w=min(width,height*aspect);h=w/aspect
                        } else {
                            w=width;h=height
                        }
                        let minimum=layer.directLayoutContainsPhoto && !layer.displayPhotoShape.squareAspect ? 0.1:12.0
                        guard (minimum...680).contains(w),(minimum...680).contains(h) else{throw PersonalStorageError.paperOverflow}
                        layer.photoFrameWidth=w;layer.photoFrameHeight=h
                    }
                    layer.layoutPhotoShapePinned=true
                    let newSize=layer.logicalSize()
                    layer.directLayoutSlotFit=CGSize(width:max(1,budget.width/max(0.001,newSize.width)),
                        height:max(1,budget.height/max(0.001,newSize.height)))
                }
                next.items[i]=layer
            }
            guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
            return next
        }
        let paper=usablePaper(page),old=outerBounds(moving,choice:choice(moving.first?.directLayoutChoice))
        guard let first=moving.first,let group=first.directLayoutGroup,let choice=choice(first.directLayoutChoice) else{throw PersonalStorageError.invalid}
        guard Set(page.items.filter{$0.directLayoutGroup==group}.map(\.id))==ids else{throw PersonalStorageError.invalid}
        let oldMargin=first.directLayoutMargin ?? 13.6
        let margin=parameter == .margin ? min(70,max(0,value)):oldMargin
        let gapValue=parameter == .gap ? min(30,max(0,value)):(first.directLayoutGap ?? Double(gap(for:old,count:moving.count)))
        let safe=paper.insetBy(dx:CGFloat(margin),dy:CGFloat(margin))
        guard safe.width>=12,safe.height>=12 else{throw PersonalStorageError.paperOverflow}
        let oldSafe=paper.insetBy(dx:CGFloat(oldMargin),dy:CGFloat(oldMargin))
        let full=fit(choice.ratio,in:safe),oldFull=fit(choice.ratio,in:oldSafe)
        let scale=min(1,max(old.width/max(1,oldFull.width),old.height/max(1,oldFull.height)))
        let rect:CGRect
        if parameter == .gap {
            // Gap changes the slots within the authored outer frame only.
            // Do not reapply a stale margin after a manual size/position edit.
            rect=old
        } else {
            let w=full.width*scale,h=full.height*scale
            let cx=min(safe.maxX-w/2,max(safe.minX+w/2,old.midX)),cy=min(safe.maxY-h/2,max(safe.minY+h/2,old.midY))
            rect=CGRect(x:cx-w/2,y:cy-h/2,width:w,height:h)
        }
        let ordered=moving.enumerated().sorted{a,b in
            (a.element.directLayoutOrder ?? a.offset)<(b.element.directLayoutOrder ?? b.offset)
        }.map(\.element)
        let frames=choice.frames(count:ordered.count,in:rect,gap:CGFloat(gapValue))
        guard frames.count==ordered.count else{throw PersonalStorageError.paperOverflow}
        var changes:[UUID:PersonalLayer]=[:]
        for (index,pair) in zip(ordered,frames).enumerated() {
            var item=try placed(pair.0,in:pair.1,group:group,choiceID:choice.id,index:index,initial:false)
            item.directLayoutGap=gapValue;item.directLayoutMargin=margin
            item.directLayoutOuterBounds=rect
            changes[item.id]=item
        }
        next.items=page.items.map{changes[$0.id] ?? $0}
        guard next.fitsPaper else{throw PersonalStorageError.paperOverflow}
        return next
    }
}


/// A touch uses the same top-left normalized image coordinates as the
/// sticker renderer. Keep this bounded to one cached preview pixel; no
/// synchronous media loading or full-resolution alpha mask on gesture begin.
enum JournalLayoutHitTest {
    /// Ordinary selection uses visible artwork. Inside an active layout, a blank
    /// part of an authored slot may start a swap, but never steals another
    /// visible object or a different group's selection.
    static func eligibleSwapSlots(visibleHit:UUID?,members:Set<UUID>)->Set<UUID> {
        guard let visibleHit else{return members}
        return members.contains(visibleHit) ? [visibleHit]:[]
    }

    static func opaquePixel(_ image:CGImage,at normalized:CGPoint)->Bool {
        guard normalized.x.isFinite,normalized.y.isFinite,
              normalized.x>=0,normalized.x<1,normalized.y>=0,normalized.y<1,
              image.width>0,image.height>0 else{return false}
        let x=min(image.width-1,Int(normalized.x*CGFloat(image.width)))
        let y=min(image.height-1,Int(normalized.y*CGFloat(image.height)))
        guard let sample=image.cropping(to:CGRect(x:CGFloat(x),y:CGFloat(y),width:1,height:1)) else{return false}
        var rgba=[UInt8](repeating:0,count:4)
        let alpha:UInt8?=rgba.withUnsafeMutableBytes { buffer in
            guard let context=CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
            context.interpolationQuality = .none
            context.draw(sample,in:CGRect(x:0,y:0,width:1,height:1))
            return buffer[3]
        }
        // If the color conversion is unavailable, keep the object reachable.
        return alpha.map{$0>=16} ?? true
    }
}
