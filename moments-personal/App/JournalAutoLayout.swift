import SwiftUI
import UIKit

enum JournalLayoutTemplate: String, CaseIterable, Identifiable {
    case everyday = "Everyday"
    case photos = "Photo story"
    case collage = "Free collage"
    case collection = "Collection"
    case editorial = "Editorial"
    case scatter = "Scatter"
    case layered = "Collage"
    case flow = "Flow"
    case focus = "Focus"
    var compositionStyle: CompositionV3Planner.Style? {
        switch self {
        case .collection: return .collection
        case .editorial: return .editorial
        case .scatter: return .scatter
        case .layered: return .collage
        case .flow: return .flow
        case .focus: return .focus
        default: return nil
        }
    }
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .everyday: "doc.plaintext"
        case .photos: "photo.on.rectangle"
        case .collage: "square.grid.2x2"
        case .collection: "square.grid.3x3"
        case .editorial: "rectangle.split.2x2"
        case .scatter: "sparkles"
        case .layered: "square.on.square"
        case .flow: "point.topleft.down.curvedto.point.bottomright.up"
        case .focus: "viewfinder"
        }
    }
}

/// No asset mutations or new persistent fields. The result is a normal
/// PersonalPage, with the original object IDs and stacking order.
enum JournalAutoLayout {
    static func preview(_ page:PersonalPage,template:JournalLayoutTemplate,variant:Int=0) throws -> PersonalPage {
        if let style=template.compositionStyle {return try compositionPreview(page,style:style)}
        func columns(_ base:Int)->Int {
            guard base>1 else {return 1}
            let choices=[base,max(1,base-1),min(4,base+1)]
            return choices[max(0,variant)%choices.count]
        }
        let movable = page.items.filter { $0.locked != true }
        guard !movable.isEmpty else { return page }
        let fixed = page.items.filter { $0.locked == true }
        let occupied = PaperBoardGeometry.occupied(fixed)
        var bottom: CGFloat = occupied.isNull ? 0 : max(0, occupied.maxY)
        var placements: [UUID: PersonalLayer] = [:]
        func arrange(_ input: [PersonalLayer], columns: Int) throws {
            guard !input.isEmpty else { return }
            // A rotated long note may not fit even at the minimum scale.
            // Fail visibly instead of cropping, losing text or moving locked art.
            var row: [PersonalLayer] = []
            let cell = Double(JournalBatchLayout.cellWidth(columns: columns))
            func flush() throws {
                guard !row.isEmpty else { return }
                let sizes = row.map { $0.rotatedSize($0.logicalSize()) }
                let frames = JournalBatchLayout.frames(sizes: sizes, columns: columns, after: bottom)
                for (index, frame) in frames.enumerated() {
                    var layer = row[index]
                    let x = Double(frame.midX / 340), y = Double(frame.midY / 340)
                    guard frame.minX >= 15.99, frame.maxX <= 324.01, frame.maxY <= 340_000,
                          PaperBoardGeometry.limit.contains(x), PaperBoardGeometry.limit.contains(y) else {
                        throw PersonalStorageError.invalid
                    }
                    layer.at = LayerPoint(x: x, y: y)
                    placements[layer.id] = layer
                    bottom = max(bottom, frame.maxY)
                }
                row.removeAll(keepingCapacity: true)
            }
            for original in input {
                var layer = original
                let size = layer.rotatedSize(layer.logicalSize())
                guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                    throw PersonalStorageError.invalid
                }
                if Double(size.width) > cell + 0.00001 {
                    layer.scale = max(0.25, layer.displayScale * cell / Double(size.width))
                }
                if Double(layer.rotatedSize(layer.logicalSize()).width) > cell + 0.01 {
                    // Wide artwork gets its own row instead of being clipped.
                    try flush()
                    guard columns > 1 else { throw PersonalStorageError.invalid }
                    try arrange([original], columns: 1)
                } else {
                    row.append(layer)
                }
            }
            try flush()
        }
        let notes = movable.filter(\.isText)
        let photos = movable.filter(\.isPhoto)
        let stickers = movable.filter(\.isSticker)
        let decoration = movable.filter(\.isDecoration)
        switch template {
        case .everyday:
            try arrange(notes, columns: 1)
            try arrange(photos,columns:columns(2))
            try arrange(stickers,columns:columns(3))
            try arrange(decoration,columns:columns(2))
        case .photos:
            try arrange(Array(photos.prefix(1)), columns: 1)
            try arrange(Array(photos.dropFirst()),columns:columns(2))
            try arrange(notes, columns: 1)
            try arrange(stickers,columns:columns(3))
            try arrange(decoration,columns:columns(2))
        case .collection,.editorial,.scatter,.layered,.flow,.focus:
            throw PersonalStorageError.invalid
        case .collage:
            // Keep the author's content sequence, not a hard slot template.
            var group: [PersonalLayer] = []
            var groupColumns=1
            for item in movable {
                let next=item.isText ? 1:columns(2)
                if next != groupColumns {
                    try arrange(group,columns:groupColumns)
                    group.removeAll()
                    groupColumns=next
                }
                group.append(item)
            }
            try arrange(group,columns:groupColumns)
        }
        guard placements.count == movable.count else { throw PersonalStorageError.invalid }
        var result = page
        result.items = page.items.map { placements[$0.id] ?? $0 }
        if let ratio=page.paperRatio {return try JournalFixedLayout.fit(result,ratio:ratio)}
        return result
    }

    /// Reuse the existing store's strict position/scale-only transaction.
    /// Never delete or recreate a media instance or modify its appearance.
    private static func compositionPreview(_ page: PersonalPage, style: CompositionV3Planner.Style) throws -> PersonalPage {
        let media = page.items.filter { $0.hasMedia && $0.locked != true }
        let fixed = page.items.filter { !$0.hasMedia || $0.locked == true }
        let bounds = fixed.map { PaperBoardGeometry.occupied([$0]) }
        let sizes = media.map { item -> CGSize in
            let current = item.rotatedSize(item.logicalSize())
            return CGSize(width: current.width/item.displayScale, height: current.height/item.displayScale)
        }
        let plan = try CompositionV3Planner.plan(sizes,style:style,avoiding:bounds)
        var changed: [UUID: PersonalLayer] = [:]
        for placement in plan {
            var item = media[placement.index]
            item.scale = Double(placement.scale)
            item.at = LayerPoint(x: placement.frame.midX/340,y: placement.frame.midY/340)
            changed[item.id] = item
        }
        var result = page
        result.items = page.items.map { changed[$0.id] ?? $0 }
        guard result.fitsPaper else {throw PersonalStorageError.paperOverflow}
        return result
    }
}

struct JournalLayoutRequest: Identifiable {
    let id = UUID()
    let day: String
    let source: PersonalPage
    var initialTab: JournalCompositionTab = .layouts
}
