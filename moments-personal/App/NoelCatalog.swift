import SwiftUI
import UIKit

/// Optional for existing and user-made recipes. A style is never a type discriminator.
enum StudioMediaRole:String,Codable { case photo, sticker }
enum StudioLoop:String,Codable { case glow, tilt, rock, swing, dance, trace, snow }

struct NoelDesign:Decodable {
    struct Stop:Decodable {let at:Double;let hex:String}
    struct Cell:Decodable {let x:Int;let y:Int;let hex:String}
    struct Paper:Decodable {
        let bg:String
        let bottom,stock:String?
        let opacity:Double?
        let stops:[Stop]
        let cells:[Cell]
    }
    struct Node:Decodable {
        let id,type:String
        var x,y,w,h,angle:Double
        let size,spacing,opacity,shade:Double?
        var color,asset,font,value,align,grade:String?
        let background,stretch,shadow,passive:Bool?
        let loop:StudioLoop?
        let points:[[Double]]?
        var role:StudioMediaRole? {StudioMediaRole(rawValue:type)}
        var identity:UUID {PersonalPage.stableID("studio-foreground-"+id)}
    }
    let id,title,english:String
    let paper:Paper
    var nodes:[Node]
    var slots:[Node] {nodes.filter{$0.role != nil}}
    var calendar:Bool {id=="noel-21"}

    /// A full-bleed grid uses the chosen notebook aspect. Sketches, cutouts,
    /// letterforms and collage windows share an isotropic design transform.
    func rect(_ node:Node,in bounds:CGRect)->CGRect {
        if node.background == true || node.passive == true {return bounds}
        if ["noel-08","noel-11","noel-25"].contains(id) && (node.w>=199 && node.h>=250 || node.w==600 || node.h==800) {
            return CGRect(x:(node.x-node.w/2)*bounds.width/600,y:(node.y-node.h/2)*bounds.height/800,
                          width:node.w*bounds.width/600,height:node.h*bounds.height/800).intersection(bounds)
        }
        let scale=min(bounds.width/600,bounds.height/800)
        var center=CGPoint(x:bounds.midX+(node.x-300)*scale,y:bounds.midY+(node.y-400)*scale)
        if ["noel-08","noel-11","noel-25"].contains(id) {
            center=CGPoint(x:bounds.width*node.x/600,y:bounds.height*node.y/800)
        }
        var width=node.w*scale,height=node.h*scale
        if id=="noel-31" && node.w==600 {width=bounds.width;height=center.y+node.h*scale/2;center.y=height/2}
        if id=="noel-28" && node.w==600 {width=bounds.width;height=bounds.height-center.y+height/2;center.y=bounds.height-height/2}
        if id=="noel-27" && node.w==600 {width=bounds.width;height=bounds.height*node.h/800}
        return CGRect(x:center.x-width/2,y:center.y-height/2,width:width,height:height)
    }

    func monthNodes(_ recipe:MomentTemplate)->[Node] {
        guard calendar else{return nodes}
        let offset=recipe.offset,rows=max(5,recipe.rows)
        let pitch=264.0/Double(rows-1)
        return nodes.compactMap { item -> Node? in
            var copy=item
            if item.id.hasSuffix("-02"){copy.value=String(recipe.year)}
            if item.id.hasSuffix("-03"){
                var calendar=Calendar(identifier:.gregorian)
                calendar.locale=Locale(identifier:"en_US_POSIX")
                guard (1...12).contains(recipe.month) else{return nil}
                copy.value=calendar.monthSymbols[recipe.month-1].uppercased()
            }
            if item.type=="decoration" || (item.value?.count ?? 99)<=2 {
                let day=Int(item.value ?? "") ?? 25
                guard day<=recipe.days else{return nil}
                let index=offset+day-1
                copy.x=90+70*Double(index%7);copy.y=322+Double(index/7)*pitch
            }
            return copy
        }
    }

    func foreground(_ recipe:MomentTemplate,in paper:CGRect)->[PersonalLayer] {
        let u=min(paper.width/600,paper.height/800)
        return monthNodes(recipe).compactMap { n -> PersonalLayer? in
            guard n.role==nil else{return nil}
            let rect=self.rect(n,in:paper)
            let center=LayerPoint(x:rect.midX/340,y:rect.midY/340)
            var item=PersonalLayer(sticker:"",at:center,angle:n.angle,kind:n.type=="text" ? .text:.decoration)
            item.id=n.identity;item.studioOrnament=true;item.studioInstanceMember=true
            item.objectOpacity=n.opacity.map{max(0.15,$0)}
            if let value=n.value,let size=n.size {
                item.primaryNote=false;item.templateCompactText=true;item.autoTextWidth=false
                item.content=value;item.fontPostScriptName=n.font
                item.typeface = .serif
                let desired=size*u
                let point=min(36,max(11,desired))
                item.fontSize=point;item.scale=max(0.25,min(2.5,desired/point))
                item.textWidth=min(320,max(36,rect.width/item.displayScale))
                item.customInk=NoelCatalog.rgb(n.color ?? "#241d19")
                item.alignment=n.align=="right" ? .trailing:n.align=="left" ? .leading:.center
                if let spacing=n.spacing {item.letterSpacing=min(5,max(-5,spacing*u/item.displayScale))}
            } else if let asset=n.asset {
                // Keep hairlines at their designed width on square pages.
                // Rebase both dimensions so the stored geometry is representable.
                let baseScale=min(1.0,2.0*min(rect.width,rect.height))
                guard baseScale>=0.25 else{return nil}
                var decor=JournalDecoration(kind:.rectangle,width:rect.width/baseScale,height:rect.height/baseScale)
                item.scale=baseScale
                decor.studioBitmap=asset;decor.studioStretched=n.stretch;decor.studioAmbient=n.passive
                item.decoration=decor
                item.decorationMotion=n.loop.map{JournalDecorationMotion(studio:$0,phase:n.phase)}
            } else {return nil}
            // Text metrics can extend beyond the requested ink rectangle.
            // Keep the whole object reachable, including after ratio changes.
            let occupied=PaperBoardGeometry.occupied([item])
            if !paper.contains(occupied) {
                let fit=min(1,min(paper.width/max(1,occupied.width),paper.height/max(1,occupied.height)))
                if fit<1 {item.scale=max(0.25,item.displayScale*fit)}
                let b=PaperBoardGeometry.occupied([item])
                let dx=max(0,paper.minX-b.minX)-max(0,b.maxX-paper.maxX)
                let dy=max(0,paper.minY-b.minY)-max(0,b.maxY-paper.maxY)
                item.at=LayerPoint(x:center.x+dx/340,y:center.y+dy/340)
            }
            return item
        }
    }
}

extension NoelDesign.Node {
    var phase:Double {Double(id.utf8.reduce(0){($0*31+Int($1))%101})/101}
    var nativeGrade:ArtStudioColorGrade? {
        guard let grade else{return nil}
        // Use editable controls from the current color pipeline. No baked source.
        let c:(Int,Int,Int,Int,Int,Int)
        switch grade {
        case "shop": c=(-14,5,-31,1,0,0)
        case "parcel": c=(-18,0,-23,8,0,3)
        case "snowprint": c=(-45,32,-53,6,4,5)
        case "scarf": c=(-48,17,-22,4,13,0)
        case "winterlight": c=(21,-18,-46,0,2,8)
        case "lamp": c=(6,5,-30,18,2,3)
        case "street": c=(-40,24,-58,-34,0,0)
        case "frost": c=(4,2,-24,-11,3,4)
        case "hearth": c=(-64,6,-51,-3,0,0)
        case "stairs": c=(0,3,-40,-10,2,8)
        case "silver": c=(0,13,-96,4,1,8)
        case "flash": c=(5,22,9,14,0,10)
        case "night": c=(-10,14,4,9,0,0)
        case "pine": c=(2,2,-6,10,-3,3)
        case "white": c=(5,3,-22,5,0,1)
        case "paper": c=(-6,12,-25,12,1,5)
        case "mocha": c=(-12,8,-15,16,2,3)
        case "print": c=(-6,8,-30,17,1,10)
        default:c=(5,-5,-8,10,2,3)
        }
        return ArtStudioColorGrade(brightness:c.0,contrast:c.1,saturation:c.2,temperature:c.3,tint:c.4,fade:c.5)
    }
}

enum NoelCatalog {
    static func rgb(_ hex:String)->JournalRGB {
        let v=UInt32(hex.dropFirst().prefix(6),radix:16) ?? 0
        return JournalRGB(r:Double((v>>16)&255)/255,g:Double((v>>8)&255)/255,b:Double(v&255)/255)
    }
    static let designs:[NoelDesign] = {
        guard let url=Bundle.main.url(forResource:"noel-catalog",withExtension:"json",subdirectory:"Noel"),
              let data=try? Data(contentsOf:url),
              let pages=try? JSONDecoder().decode([NoelDesign].self,from:data),pages.count==31,
              Set(pages.map(\.id)).count==31 else{return []}
        return pages
    }()
    static let index=Dictionary(uniqueKeysWithValues:designs.map{($0.id,$0)})
    static let assets=Set(designs.flatMap{$0.nodes.compactMap(\.asset)})
    static let foregroundIDs=Set(designs.flatMap{$0.nodes.filter{$0.role==nil}.map(\.identity)})
    static let ready:Bool = {
        guard designs.count==31,let directory=Bundle.main.resourceURL?.appendingPathComponent("Noel"),
              let contents=try? FileManager.default.contentsOfDirectory(atPath:directory.path) else{return false}
        let files=Set(contents)
        return assets.allSatisfy{files.contains($0+".png")} && designs.allSatisfy{ d in
            files.contains(d.id+"-poster.jpg") && (d.paper.stock.map{files.contains("stock-"+$0+".jpg")} ?? true)
        }
    }()
    static func image(_ asset:String)->UIImage? {
        guard assets.contains(asset) else{return nil}
        return UIImage(named:"Noel/"+asset+".png")
    }
    static func draw(_ data:NoelDesign.Paper,in context:inout GraphicsContext,rect:CGRect) {
        var stops=[Gradient.Stop(color:rgb(data.bg).color,location:0)]
        for stop in data.stops {stops.append(.init(color:rgb(stop.hex).color,location:stop.at))}
        stops.append(.init(color:rgb(data.bottom ?? data.bg).color,location:1))
        context.fill(Path(rect),with:.linearGradient(Gradient(stops:stops),startPoint:.zero,endPoint:CGPoint(x:0,y:rect.height)))
        for cell in data.cells {
            let box=CGRect(x:Double(cell.x)*rect.width/3,y:Double(cell.y)*rect.height/3,width:rect.width/3,height:rect.height/3)
            context.fill(Path(box),with:.color(rgb(cell.hex).color))
        }
        if let stock=data.stock,let texture=UIImage(named:"Noel/stock-"+stock+".jpg") {
            var c=context;c.opacity=data.opacity ?? 1
            if stock != "tartan" {c.blendMode = .overlay}
            c.draw(Image(uiImage:texture),in:rect)
        }
    }
}

extension MomentTemplate {
    var noel:NoelDesign? {noelID.flatMap{NoelCatalog.index[$0]}}
    init(noel design:NoelDesign,date:Date=Date()) {
        self.init(.noel,date:date)
        noelID=design.id;editableForeground=true;paperMaterialDefined=true
        if design.calendar {month=12}
        slots=design.slots.map { n in
            let box=design.rect(n,in:JournalPaperRatio.portrait.extent)
            var slot=Slot(frame:CGRect(x:box.minX/340,y:box.minY/JournalPaperRatio.portrait.height,
                width:box.width/340,height:box.height/JournalPaperRatio.portrait.height),angle:n.angle)
            slot.role=n.role;slot.loop=n.loop;slot.shadow=n.shadow ?? false
            if n.role == .photo {
                slot.grade=n.nativeGrade;slot.photoShade=n.shade.flatMap{$0>0 ? $0:nil};slot.shape = .original;slot.corner=0;slot.border=0
                if let points=n.points {
                    slot.contour=JournalPhotoContour(kind:.custom,points:points.compactMap {
                        $0.count==2 ? JournalPhotoContour.Point(x:$0[0],y:$0[1]):nil
                    })
                }
            } else {slot.whiteEdge=false}
            return slot
        }
        motion.order = .layers
        switch design.id {
        case "noel-07","noel-16","noel-20","noel-30":motion.effect = .pop
        case "noel-09","noel-12","noel-21","noel-25":motion.effect = .together
        default:motion.effect = .drift
        }
        motion.stagger=motion.effect == .together ? nil:min(0.052,0.72/Double(design.nodes.count))
    }
    static func noelCatalog(date:Date=Date())->[Self] {
        guard NoelCatalog.ready else{return []}
        return NoelCatalog.designs.map{Self(noel:$0,date:date)}
    }
    func fitsRole(_ index:Int,sticker:Bool)->Bool {
        guard slots.indices.contains(index),let role=slots[index].role else{return true}
        return (role == .sticker)==sticker
    }
    var hasTypedSlots:Bool {slots.contains{$0.role != nil}}
    /// Index by original selection, never by material type. Reserve explicit
    /// placements first, so a vacant first slot cannot shift a prior swap.
    func routes(_ types:[Bool],available:[Int],existing:[PersonalLayer]=[],keep:Bool=false,
                canLift:Set<Int>=[])->[Int:Int] {
        var free=available,plan=[Int:Int]()
        if keep {
            for (i,item) in existing.enumerated() where i<types.count {
                if let slot=item.studioSlotIndex,let p=free.firstIndex(of:slot),fitsRole(slot,sticker:types[i]){
                    plan[i]=free.remove(at:p)
                }
            }
        }
        let retained=Set(plan.keys)
        for (i,sticker) in types.enumerated() where plan[i]==nil {
            if let p=free.firstIndex(where:{fitsRole($0,sticker:sticker)}){plan[i]=free.remove(at:p)}
        }
        for i in canLift.sorted() where plan[i]==nil && types.indices.contains(i) && !types[i] {
            if let p=free.firstIndex(where:{slots.indices.contains($0) && slots[$0].role == .sticker}) {
                plan[i]=free.remove(at:p)
            }
        }
        // Reserve capacity for explicit stickers before lifting any photo.
        // Interleave the successful lifts in picker order, exactly as commit
        // will see those inputs after the async extraction completes.
        if !canLift.isEmpty {
            let indices=plan.keys.filter { i in
                guard !retained.contains(i),let s=plan[i],slots.indices.contains(s) else{return false}
                return slots[s].role == .sticker
            }.sorted()
            let used=Set(indices.compactMap{plan[$0]})
            for (i,s) in zip(indices,available.filter{used.contains($0)}) {plan[i]=s}
        }
        if (petLife == .hours || petLife == .busyDay),retained.isEmpty,!plan.isEmpty {
            // Preserve the existing dial distribution with typed inputs too.
            let sparse=JournalTemplateSelection.slots(available,for:self,count:plan.count)
            for (i,slot) in zip(plan.keys.sorted(),sparse) {plan[i]=slot}
        }
        return plan
    }
    func targets(_ available:[Int],for layers:[PersonalLayer])throws->[Int] {
        guard hasTypedSlots else{return available}
        let plan=routes(layers.map(\.isSticker),available:available)
        guard plan.count==layers.count else{throw PersonalStorageError.paperOverflow}
        return layers.indices.compactMap{plan[$0]}
    }

    /// Only order template-owned layers. Keep unrelated/locked items in place.
    func orderStudioArtwork(in page:inout PersonalPage) {
        guard let design=noel else{return}
        var byRole=[UUID:Int](),bySlot=[Int]()
        for (z,node) in design.nodes.enumerated(){
            if node.role != nil {bySlot.append(z)} else {byRole[node.identity]=z}
        }
        var members=[(Int,Int,PersonalLayer)]()
        for (i,l) in page.items.enumerated() where l.locked != true {
            if let s=l.studioSlotIndex,l.hasMedia,bySlot.indices.contains(s) {members.append((i,bySlot[s],l))}
            else if let z=byRole[l.id],l.studioOrnament == true {members.append((i,z,l))}
        }
        let sorted=members.sorted{$0.1 == $1.1 ? $0.0<$1.0:$0.1<$1.1}
        for (before,after) in zip(members,sorted) {page.items[before.0]=after.2}
    }
}

extension PersonalPage {
    func compatibleVacancies(target:Int?,sticker:Bool?=nil)->[Int] {
        guard let studio else{return []}
        return studioVacantIndices.filter { index in
            if let target,index != target {return false}
            return sticker.map{studio.fitsRole(index,sticker:$0)} ?? true
        }
    }

    func compatibleTrayItems(_ items:[PersonalLayer],target:Int?)->[PersonalLayer] {
        guard let studio else{return []}
        let candidates=items.filter(\.studioMedia)
        let available=compatibleVacancies(target:target)
        guard studio.hasTypedSlots else{return Array(candidates.prefix(available.count))}
        let plan=studio.routes(candidates.map(\.isSticker),available:available)
        return candidates.enumerated().compactMap{plan[$0.offset] == nil ? nil:$0.element}
    }
}
