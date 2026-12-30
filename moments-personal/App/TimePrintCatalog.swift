import SwiftUI
import UIKit

extension JournalCalendarRecipe.Print {
    var title:String {
        switch self {
        case .nine:return studioText("月末九帧","Nine moments")
        case .tree:return studioText("一年树影","A year in light")
        case .sea:return studioText("浅海月历","Shoreline")
        case .night:return studioText("灯下月历","Lamplight")
        }
    }

    // Only the gallery uses a sample. Artwork uses a media-free photographic
    // ground, framed separately for each paper. Local background edits win.
    func image(_ variant:String)->UIImage? {
        UIImage(named:"TimePrint/"+rawValue+"-"+variant+".jpg")
    }
    func ground(_ size:CGSize)->UIImage? {
        let ratio=size.height/max(1,size.width)
        return image(ratio>1.55 ? "tall":ratio<1.16 ? "square":"portrait")
    }
}

extension MomentTemplate {
    var timePrint:JournalCalendarRecipe.Print? {calendarDefinition?.printStyle}

    static func timePrints(date:Date)->[Self] {
        JournalCalendarRecipe.Print.allCases.map { style in
            var d=JournalCalendarRecipe(kind:style.kind,date:date)
            d.day=1
            d.weekStartsSunday=style == .night
            d.printStyle=style
            d.gapX=0;d.gapY=0
            var recipe=Self(calendar:d)
            recipe.color=nil
            recipe.paperMaterialDefined=true
            recipe.motion.effect = .cascade
            recipe.motion.stagger=0.043
            return recipe
        }
    }

    // Preserve the legacy definitions and IDs for saved pages and packages.
    // Only new choices acquire the new media contract.
    static func gallery(date:Date=Date())->[Self] {
        let originals=catalog(date:date)
        let rest=originals.filter{!$0.periodDriven && $0.noelID==nil}.map { original -> Self in
            var value=original
            if let pet=value.petLife {
                for i in value.slots.indices {value.slots[i].role=pet == .issue ? .photo:.sticker}
            } else if value.winterLife != nil || value.cafeLife != nil {
                for i in value.slots.indices {value.slots[i].role = .photo}
            }
            return value
        }
        let featured = rest.filter { $0.cafeLife == .afternoonStill || $0.winterLife == .goodnight }
        let remaining = rest.filter { $0.cafeLife != .afternoonStill && $0.winterLife != .goodnight }
        let living = LivingPage.allCases.map { $0.recipe(date:date) }
        let life = living + featured + remaining
        let seasonal=originals.filter{$0.noelID != nil}
        let prints=timePrints(date:date)
        // Keep the weekly route available. There is no replacement for it
        // among the new monthly and yearly designs.
        let weekly=originals.filter{$0.calendarDefinition?.kind == .week}
        return Array(seasonal.prefix(4)) + prints + life + weekly + Array(seasonal.dropFirst(4))
    }

    static let printFrameIDs=(0..<9).map { PersonalPage.stableID("studio-foreground-print-frame-\($0)") }
    static let printDates=(0..<31).map { PersonalPage.stableID("studio-foreground-date-\($0)") }
}

extension PersonalPage {
    // Hide only the number for an occupied sea cell. Keep its editable
    // layer, visibility overrides and history intact for removal/undo.
    var visiblePrintItems:[PersonalLayer] {
        guard studio?.timePrint == .sea else{return items}
        let occupied=studioOccupiedIndices
        if occupied.isEmpty {return items}
        let hidden=Set(occupied.compactMap{MomentTemplate.printDates.indices.contains($0) ? MomentTemplate.printDates[$0]:nil})
        return items.filter{!hidden.contains($0.id) || $0.studioOrnament != true}
    }
}

/// Use the same editable artwork renderer as the page for the live card.
/// The sample JPG never participates in selection, persistence or export.
struct TimePrintOverlay:View {
    let recipe:MomentTemplate
    let paper:CGRect
    let filled:Set<Int>
    private var layers:[PersonalLayer] {
        let hidden=Set(filled.compactMap{MomentTemplate.printDates.indices.contains($0) ? MomentTemplate.printDates[$0]:nil})
        return recipe.generatedForeground(in:paper).compactMap { layer -> PersonalLayer? in
            if recipe.timePrint == .sea && hidden.contains(layer.id) {return nil}
            guard let transform=recipe.initialTransform else{return layer}
            return try? transform.applying(to:layer)
        }
    }
    var body:some View {
        GeometryReader { proxy in
            let unit=proxy.size.width/paper.width
            ForEach(layers) { layer in
                let size=layer.logicalSize()
                PaperObjectArt(layer:layer,image:nil,unit:unit)
                    .frame(width:size.width*unit,height:size.height*unit)
                    .rotationEffect(.degrees(layer.angle))
                    .position(x:layer.at.x*340*unit,y:layer.at.y*340*unit)
            }
        }.allowsHitTesting(false)
    }
}
