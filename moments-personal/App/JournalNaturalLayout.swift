import Foundation

/// Paper-space frames for an ordered batch. The layer's own geometry remains
/// the source of aspect ratio and crop, even when the arrangement changes.
enum JournalFreeStickerImport {
    static let limit = 30

    // Stable paper-space size. A common source coordinate scale preserves
    // the relative dimensions of subjects, independent of selection count.
    static func baseEdge(subjectPixels: Double, sourcePixels: Double) -> Double? {
        guard subjectPixels.isFinite, sourcePixels.isFinite, subjectPixels > 0, sourcePixels > 0 else { return nil }
        return min(108.8, max(0.5, 108.8 * subjectPixels / sourcePixels))
    }

    static let maximumStoredEdge=1814.0
    static let minimumStoredEdge=0.5
    static func sizeRange(paper:CGRect?)->ClosedRange<Double> {
        let rect=paper ?? JournalPaperRatio.portrait.extent
        return (Double(rect.width)*0.01)...(3*Double(max(rect.width,rect.height)))
    }
    // Rebase only when scale would exceed the legacy range. Preserve
    // current scale when importing, so an import does not inflate strokes.
    static func resized(_ item:PersonalLayer,to requested:Double,paper:CGRect?,importing:Bool=false)->PersonalLayer {
        guard item.isSticker,requested.isFinite,requested>0 else{return item}
        var next=item
        let range=sizeRange(paper:paper)
        // Relative sizing on initial import may intentionally be below 1%.
        // A move or rotation must never resize such a tiny legacy instance.
        let current=max(0.001,item.stickerLongestEdge)
        if !importing && abs(requested-current)<0.000001 {return item}
        let lower=importing ? 0.125:min(range.lowerBound,current)
        let upper=max(range.upperBound,current)
        let edge=min(upper,max(lower,requested))
        let desired=importing ? item.displayScale:item.displayScale*edge/current
        let scale=min(2.5,max(0.25,desired))
        next.templateStickerBaseEdge=min(maximumStoredEdge,max(minimumStoredEdge,edge/scale))
        // For a large edge choose a scale that still represents it exactly.
        next.scale=min(2.5,max(0.25,edge/(next.templateStickerBaseEdge ?? 108.8)))
        return next
    }

    static func normalized(_ incoming:[PersonalLayer],paper:CGRect?)->[PersonalLayer] {
        let width=Double((paper ?? JournalPaperRatio.portrait.extent).width)
        // A nil scale identifies a fresh snapshot, not an already authored
        // canvas object. Source-less snapshots are independent subjects.
        var largest:[String:Double]=[:]
        for item in incoming where item.scale==nil {
            if let source=item.sourcePhoto,let edge=item.templateStickerBaseEdge,edge>0 {
                largest[source]=max(largest[source] ?? 0,edge)
            }
        }
        return incoming.map { item in
            guard item.scale==nil else{return item}
            let fraction:Double
            if let source=item.sourcePhoto,let edge=item.templateStickerBaseEdge,let maxEdge=largest[source],maxEdge>0 {
                fraction=edge/maxEdge
            } else {fraction=1}
            return resized(item,to:width*0.4*fraction,paper:paper,importing:true)
        }
    }

    static func place(_ incoming: [PersonalLayer], on page: PersonalPage) throws -> [PersonalLayer] {
        guard (1...limit).contains(incoming.count), incoming.allSatisfy(\.isSticker) else {
            throw PersonalStorageError.invalid
        }
        let paper=page.fixedBounds ?? page.boardExtent()
        guard paper.width.isFinite,paper.height.isFinite,paper.width>0,paper.height>0 else{throw PersonalStorageError.invalid}
        var added=normalized(incoming,paper:page.fixedBounds)
        let sizes=added.map{$0.rotatedSize($0.logicalSize())}
        guard sizes.allSatisfy({$0.width.isFinite && $0.height.isFinite && $0.width>0 && $0.height>0}) else{throw PersonalStorageError.invalid}
        let count=Double(max(1,added.count-1))
        // Compact stack: every successive center moves down/right. Use a
        // bounded common step so adjacent normal stickers visibly overlap.
        let minSide=sizes.map{Double(min($0.width,$0.height))}.min() ?? 1
        let step=min(14,Double(paper.width)*0.20/count,Double(paper.height)*0.20/count,minSide*0.24)
        for i in added.indices {
            let offset=Double(i)*step/340
            added[i].at=LayerPoint(x:offset,y:offset)
        }
        let bounds=PaperBoardGeometry.occupied(added)
        let dx=Double(paper.midX-bounds.midX)/340,dy=Double(paper.midY-bounds.midY)/340
        for i in added.indices {
            added[i].at.x+=dx;added[i].at.y+=dy
            added[i]=PaperBoardGeometry.authoredPlacement(added[i],in:page.fixedBounds)
            if let fixed=page.fixedBounds,!PaperBoardGeometry.validAuthoredPlacement(added[i],in:fixed) {throw PersonalStorageError.invalid}
        }
        return added
    }
}

enum JournalNaturalLayout {
    typealias Composition = JournalNaturalPacking.Composition

    static func place(_ incoming: [PersonalLayer], on page: PersonalPage,
                      composition: Composition = .orderly) throws -> [PersonalLayer] {
        guard !incoming.isEmpty, incoming.count <= 12 else { throw PersonalStorageError.invalid }
        guard let paper = page.fixedBounds else { return try page.arrangedBatch(incoming, columns: 3) }
        let safe = paper.insetBy(dx: 15, dy: 15)
        let obstacles = page.items.map { PaperBoardGeometry.occupied([$0]) }.filter { !$0.isNull }
        let groupPlacement = incoming.count > 1
        let base = groupPlacement ? 1.0 : 0.82
        for factor in [1.0, 0.85, 0.7, 0.55, 0.42, 0.3] {
            let width = safe.width * base * factor
            let height = safe.height * base * factor
            for y in [0.5, 0.0, 1.0, 0.25, 0.75] {
                for x in [0.5, 0.0, 1.0, 0.25, 0.75] {
                    let area = CGRect(x: safe.minX + (safe.width - width) * x,
                                      y: safe.minY + (safe.height - height) * y, width: width, height: height)
                    guard let result = packed(incoming, in: area, composition: composition),
                          result.allSatisfy({ item in
                              let occupied = PaperBoardGeometry.occupied([item])
                              return !obstacles.contains { $0.insetBy(dx: -5, dy: -5).intersects(occupied) }
                          }) else { continue }
                    return result
                }
            }
        }
        throw PersonalStorageError.paperOverflow
    }

    private static func packed(_ items: [PersonalLayer], in area: CGRect,
                               composition: Composition) -> [PersonalLayer]? {
        let oriented = items.enumerated().map { index, item -> PersonalLayer in
            var layer=item
            if composition == .scattered && items.count > 1 {
                layer.angle = [-3.0, 2.0, -1.0, 3.0][index % 4]
            }
            return layer
        }
        let sizes = oriented.map { $0.rotatedSize($0.logicalSize()) }
        let frames = JournalNaturalPacking.frames(for:sizes,in:area,composition:composition)
        guard frames.count==items.count else{return nil}
        var result: [PersonalLayer] = []
        for (index,slot) in frames.enumerated() {
            var layer=oriented[index]
            let size=sizes[index]
            let inset=slot
            let scale = layer.displayScale * Double(min(inset.width / size.width, inset.height / size.height))
            if layer.isSticker && scale < 0.25 {
                let edge = (layer.templateStickerBaseEdge ?? 108.8) * scale / 0.25
                guard edge >= 0.5 else { return nil }
                layer.templateStickerBaseEdge = edge
            } else if scale < 0.25 { return nil }
            layer.scale = min(2.5, max(0.25, scale))
            layer.at = LayerPoint(x: Double(inset.midX / 340), y: Double(inset.midY / 340))
            guard JournalRecipeGeometry.contains(slot, PaperBoardGeometry.occupied([layer])) else { return nil }
            result.append(layer)
        }
        return result
    }

    static func reflow(_ source: PersonalPage, ids: Set<UUID>, composition: Composition) throws -> PersonalPage {
        let templateIDs=source.editableTemplateMemberIDs
        let members = source.items.filter { ids.contains($0.id) }
        guard !members.isEmpty, members.count == ids.count, members.allSatisfy({
            $0.hasMedia && $0.locked != true && !templateIDs.contains($0.id)
        }) else { throw PersonalStorageError.invalid }
        var next = source
        next.items.removeAll { ids.contains($0.id) }
        let restored = members.map { item in
            var layer = item
            if layer.directLayoutGroup != nil {
                let prior=JournalCollageGeometry(layer)
                let sourceFrame=layer.naturalSourceFrame
                layer.restoreNaturalFrame()
                layer.clearDirectLayoutGroup()
                layer.naturalSourceFrame=sourceFrame
                layer.previousCollage=prior
            }
            return layer
        }
        let placed = try place(restored, on: next, composition: composition)
        let byID = Dictionary(uniqueKeysWithValues: placed.map { ($0.id, $0) })
        next.items = source.items.map { byID[$0.id] ?? $0 }
        return next
    }
}

/// Captures only the geometry needed to return to a recipe. Asset IDs, styles,
/// and any changes made while independent still come from the current layer.
struct JournalCollageGeometry: Codable, Equatable {
    let group:UUID?
    let choice:String?
    let index:Int?
    let gap:Double?
    let margin:Double?
    let slotFit:CGSize?
    let outer:CGRect?
    let at:LayerPoint
    let scale:Double
    let angle:Double
    let frame:JournalNaturalSourceFrame
    let groupContain:Bool?
    let containOverride:Bool?
    let coverCrop:PhotoCrop?

    init(_ layer:PersonalLayer) {
        group=layer.directLayoutGroup;choice=layer.directLayoutChoice;index=layer.directLayoutOrder
        gap=layer.directLayoutGap;margin=layer.directLayoutMargin;slotFit=layer.directLayoutSlotFit
        outer=layer.directLayoutOuterBounds;at=layer.at;scale=layer.displayScale;angle=layer.angle
        frame=JournalNaturalSourceFrame(layer)
        groupContain=layer.directLayoutGroupContain;containOverride=layer.directLayoutContainOverride
        coverCrop=layer.directLayoutCoverCrop
    }

    func applying(to item:PersonalLayer)->PersonalLayer {
        var layer=item
        layer.naturalSourceFrame=JournalNaturalSourceFrame(item)
        layer.previousCollage=nil
        layer.directLayoutGroup=group;layer.directLayoutChoice=choice;layer.directLayoutOrder=index
        layer.directLayoutGap=gap;layer.directLayoutMargin=margin;layer.directLayoutSlotFit=slotFit
        layer.directLayoutOuterBounds=outer;layer.at=at;layer.scale=scale;layer.angle=angle
        layer.directLayoutGroupContain=groupContain;layer.directLayoutContainOverride=containOverride
        layer.directLayoutCoverCrop=coverCrop
        frame.apply(to:&layer)
        return layer
    }
}

struct JournalNaturalSourceFrame: Codable, Equatable {
    let width:Double?
    let height:Double?
    let locked:Bool?
    let crop:PhotoCrop?
    let edge:Double?

    init(_ layer:PersonalLayer) {
        width=layer.photoFrameWidth;height=layer.photoFrameHeight;locked=layer.photoRatioLocked
        crop=layer.crop;edge=layer.templateStickerBaseEdge
    }

    func apply(to layer:inout PersonalLayer) {
        layer.photoFrameWidth=width;layer.photoFrameHeight=height;layer.photoRatioLocked=locked
        layer.crop=crop;layer.templateStickerBaseEdge=edge
    }
}


extension JournalNaturalPacking.Composition {
    var title: String {
        switch self {
        case .orderly: studioText("自然整齐", "Natural")
        case .airy: studioText("错落留白", "Airy")
        case .featured: studioText("主次构图", "Featured")
        case .scattered: studioText("手帐散布", "Scattered")
        }
    }
}
