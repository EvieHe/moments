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

    static func place(_ incoming: [PersonalLayer], on page: PersonalPage) throws -> [PersonalLayer] {
        guard (1...limit).contains(incoming.count), incoming.allSatisfy(\.isSticker) else {
            throw PersonalStorageError.invalid
        }
        guard let paper = page.fixedBounds else {
            var result = page
            var added: [PersonalLayer] = []
            for var layer in incoming {
                layer.at = result.nextPosition(size: layer.logicalSize(), topIfEmpty: true)
                result.items.append(layer)
                added.append(layer)
            }
            return added
        }
        var result = page
        var added: [PersonalLayer] = []
        // Fit an oversized source once, with a single common factor for
        // the batch. Never shrink because the page is occupied.
        let factor = incoming.reduce(1.0) { current, layer in
            let size = layer.rotatedSize(layer.logicalSize())
            return min(current, min(Double(paper.width / size.width), Double(paper.height / size.height)))
        }
        guard factor.isFinite, factor > 0 else { throw PersonalStorageError.invalid }
        let grid = [0.5, 0.25, 0.75, 0.1, 0.9, 0.0, 1.0]
        for (index, original) in incoming.enumerated() {
            var layer = original
            if factor < 1 {
                let scale = layer.displayScale * factor
                if scale < 0.25 {
                    layer.templateStickerBaseEdge = max(0.5, (layer.templateStickerBaseEdge ?? 108.8) * scale / 0.25)
                }
                layer.scale = max(0.25, scale)
            }
            let size = layer.rotatedSize(layer.logicalSize())
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                throw PersonalStorageError.invalid
            }
            let occupied = result.items.map { PaperBoardGeometry.occupied([$0]) }.filter { !$0.isNull }
            var best: LayerPoint?
            var bestScore = Double.infinity
            // Rotate the candidate order so even on a completely occupied
            // page a later sticker does not simply cover the previous one.
            let candidates = grid.flatMap { y in grid.map { x in (x, y) } }
            for step in candidates.indices {
                let (x, y) = candidates[(step + index * 11) % candidates.count]
                let near = LayerPoint(x: Double(paper.minX + paper.width * x) / 340,
                                      y: Double(paper.minY + paper.height * y) / 340)
                guard let point = result.clampedFixedPosition(for: layer, near: near) else { continue }
                var trial = layer
                trial.at = point
                let frame = PaperBoardGeometry.occupied([trial])
                let score = occupied.reduce(0.0) { sum, obstacle in
                    let overlap = frame.intersection(obstacle)
                    return sum + (overlap.isNull ? 0 : Double(overlap.width * overlap.height))
                }
                if score < bestScore {
                    bestScore = score
                    best = point
                    if score == 0 { break }
                }
            }
            guard let point = best ?? result.independentFixedPosition(for: layer, near: .center) else {
                throw PersonalStorageError.invalid
            }
            layer.at = point
            result.items.append(layer)
            added.append(layer)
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
