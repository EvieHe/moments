import SwiftUI

/// All geometry is in the existing 340pt basis. No content or identity is
/// replaced. If a fixed board cannot contain the originals at legal scale,
/// fail before writing; callers can explicitly choose Free.
enum JournalFixedLayout {
    static func fit(_ page:PersonalPage,ratio:JournalPaperRatio) throws -> PersonalPage {
        var result=page;result.paperRatio=ratio
        if result.fitsPaper {return result}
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
        guard result.fitsPaper else {throw PersonalStorageError.invalid}
        return result
    }

    static func generate(_ page:PersonalPage,ratio:JournalPaperRatio) throws -> PersonalPage {
        guard !page.items.isEmpty else {var result=page;result.paperRatio=ratio;return result}
        // Try several deterministic row groupings. Wider, larger pieces get
        // breathing room; no rectangular image placeholder or cropping.
        var candidates:[(page:PersonalPage,score:Double)]=[]
        for columns in 1...min(5,page.items.count) {
            var candidate=page
            candidate.items=[]
            candidate.paperRatio=nil
            guard let arranged=try? candidate.arrangedBatch(page.items,columns:columns) else {continue}
            candidate.items=arranged
            if var fitted=try? fit(candidate,ratio:ratio) {
                var occupied=PaperBoardGeometry.occupied(fitted.items)
                if !occupied.isNull,!fitted.items.contains(where:{$0.locked==true}) {
                    let dx=ratio.extent.midX-occupied.midX,dy=ratio.extent.midY-occupied.midY
                    for i in fitted.items.indices {fitted.items[i].at.x+=dx/340;fitted.items[i].at.y+=dy/340}
                    guard fitted.fitsPaper else {continue}
                    occupied=PaperBoardGeometry.occupied(fitted.items)
                }
                let area=Double(occupied.width*occupied.height/(ratio.extent.width*ratio.extent.height))
                let mean=fitted.items.map(\.displayScale).reduce(0,+)/Double(fitted.items.count)
                let balance=abs(Double(occupied.midX-ratio.extent.midX))/340 + abs(Double(occupied.midY-ratio.extent.midY))/Double(ratio.height)
                candidates.append((fitted,mean+area*0.2-balance*0.25))
            }
        }
        guard let best=candidates.max(by:{$0.score<$1.score}) else {throw PersonalStorageError.invalid}
        return best.page
    }
}
