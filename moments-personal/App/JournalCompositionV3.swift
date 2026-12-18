import SwiftUI
import UIKit
import ImageIO

struct CompositionEvent: Sendable, Equatable {
    var timestamp:Date?
    var location:String?
    var localClock:String?=nil
}

/// Converts native media into deterministic packing inputs, then produces a
/// normal editable PersonalPage. All preview work is nondurable.
@MainActor
enum JournalCompositionV3 {
    typealias Preset = CompositionV3Planner.Preset
    typealias Style = CompositionV3Planner.Style
    struct Metrics: Sendable {
        var aspect:Double?
        var shape:ObjectAtlasShape?
        var event:CompositionEvent
    }
    private struct Scan:Sendable {
        let id:UUID
        let url:URL?
        let photo:URL?
        let scanShape:Bool
        let fallback:Date?
    }
    static func prepare(_ source:PersonalPage,store:PersonalStore) async throws -> [UUID:Metrics] {
        let records=Dictionary(grouping:store.notebook.dailyStickers ?? [],by:\.id)
        var events:[UUID:CompositionEvent]=[:]
        for item in source.items {
            guard let origin=item.dailyPlacementEvent else {continue}
            let record=records[origin.recordID]?.first
            let actual=record?.day==origin.day && record?.source==item.sourcePhoto ? record:nil
            let clock=actual?.metadata ?? origin.clock
            let stamp=clock.label(recorded:origin.recorded,day:origin.day,time:true,location:false)
            events[item.id]=CompositionEvent(timestamp:clock.capturedAt ?? origin.recorded,location:actual?.metadata.place,localClock:stamp)
        }
        let inputs=source.items.filter(\.hasMedia).map { item -> Scan in
            let original=item.artOriginal ?? item.sticker
            let record=store.notebook.stickers[original] ?? store.notebook.stickers[item.sticker]
            let photo=(item.sourcePhoto ?? record?.sourcePhoto).flatMap{store.thumbnailURL($0)}
            return Scan(id:item.id,url:store.thumbnailURL(item.sticker),photo:item.isPhoto ? store.thumbnailURL(item.sticker):photo,
                scanShape:item.isSticker && item.templateStickerTrim==nil && item.flippedX != true && item.flippedY != true && item.displayEdge != .card && item.backing==nil,
                fallback:item.isSticker ? record?.created:nil)
        }
        let task=Task.detached(priority:.userInitiated) { () throws -> [UUID:Metrics] in
            var result:[UUID:Metrics]=[:]
            var shapeCache:[URL:ObjectAtlasShape]=[:],aspectCache:[URL:Double]=[:],eventCache:[URL:CompositionEvent]=[:]
            for input in inputs {
                try Task.checkCancellation()
                guard let url=input.url else{throw PersonalStorageError.invalid}
                let aspect:Double?
                if let cached=aspectCache[url]{aspect=cached}
                else {aspect=Self.aspect(url);if let aspect{aspectCache[url]=aspect}}
                var shape:ObjectAtlasShape?
                if input.scanShape {
                    if let cached=shapeCache[url]{shape=cached}
                    else {shape=try autoreleasepool{ObjectAtlasShapeReader.read(try Data(contentsOf:url,options:.mappedIfSafe))};if let shape{shapeCache[url]=shape}}
                }
                var event=CompositionEvent(timestamp:nil,location:nil)
                if let photo=input.photo {
                    if let cached=eventCache[photo]{event=cached}
                    else if let actual=Self.captureEvent(photo){eventCache[photo]=actual;event=actual}
                }
                // Collection creation is not the time the photo was taken.
                // Never substitute it for unknown capture metadata.
                result[input.id]=Metrics(aspect:aspect,shape:shape,event:event)
            }
            return result
        }
        let scanned=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
        return withEvents(scanned,events:events)
    }
    nonisolated private static func properties(_ url:URL)->[CFString:Any]? {
        guard let source=CGImageSourceCreateWithURL(url as CFURL,nil) else{return nil}
        return CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any]
    }
    nonisolated private static func aspect(_ url:URL)->Double? {
        guard let p=properties(url),let w=(p[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let h=(p[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue,w>0,h>0 else{return nil}
        let orientation=(p[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        return min(100,max(0.01,(5...8).contains(orientation) ? h/w:w/h))
    }
    nonisolated private static func captureEvent(_ url:URL)->CompositionEvent? {
        guard let p=properties(url),let exif=p[kCGImagePropertyExifDictionary] as? [CFString:Any],let value=exif[kCGImagePropertyExifDateTimeOriginal] as? String else{return nil}
        let format=DateFormatter()
        format.locale=Locale(identifier:"en_US_POSIX")
        format.dateFormat="yyyy:MM:dd HH:mm:ss"
        format.timeZone=TimeZone(secondsFromGMT:0)
        format.isLenient=false
        guard let wall=format.date(from:value),format.string(from:wall)==value else{return nil}
        let clock=String(value.dropFirst(11).prefix(5))
        // Without a recorded offset the wall clock is real, but the
        // absolute instant is unknown: preserve display, do not infer zone.
        let offset=exif["OffsetTimeOriginal" as CFString] as? String
        let instant:Date?
        if let offset,offset.range(of:"^[+-][0-9]{2}:[0-9]{2}$",options:.regularExpression) != nil {
            let parts=offset.dropFirst().split(separator:":")
            if parts.count==2,let h=Int(parts[0]),let m=Int(parts[1]),h<=14,m<60,(h<14 || m==0) {
                let sign=offset.hasPrefix("-") ? -1:1
                instant=wall.addingTimeInterval(Double(-sign*(h*3600+m*60)))
            } else {instant=nil}
        } else {instant=nil}
        return CompositionEvent(timestamp:instant,location:nil,localClock:clock)
    }
    /// Adapter boundary: the experience-refactor can pass explicit per-instance
    /// timestamps/locations here; they win over real EXIF/collection metadata.
    static func withEvents(_ metrics:[UUID:Metrics],events:[UUID:CompositionEvent])->[UUID:Metrics] {
        var result=metrics
        for (id,event) in events {if var m=result[id]{m.event=event;result[id]=m}}
        return result
    }
    // A detached worker sees only immutable, Sendable geometry; native text
    // measurements, user layer models and UIImage access stay on MainActor.
    private struct PackingRequest: Sendable {
        let inputs:[CompositionV3Packing.Input]
        let style:Style
        let preset:Preset?
        let height:CGFloat
        let avoiding:[CGRect]
        let variant:Int
        let density:Double
        let layoutOverride:Style?
        let decorations:Bool
        nonisolated func run() throws -> CompositionV3Packing.Plan {
            try CompositionV3Packing.plan(inputs,style:style,preset:preset,height:height,avoiding:avoiding,
                variant:variant,density:density,layoutOverride:layoutOverride,decorations:decorations)
        }
    }
    private struct Draft {
        var result:PersonalPage
        var original:[PersonalLayer]=[]
        var media:[PersonalLayer]=[]
        var fixed:[PersonalLayer]=[]
        var packing:PackingRequest?=nil
    }
    static func proposal(source:PersonalPage,day:String,metrics:[UUID:Metrics],style:Style?,preset:Preset?,
                         paper:CompositionPaperStyle?,decorations:Bool=true,density:Double=0.5,variant:Int=0) throws -> PersonalPage {
        let draft=try prepareDraft(source:source,metrics:metrics,style:style,preset:preset,paper:paper,
            decorations:decorations,density:density,variant:variant)
        guard let packing=draft.packing else{return draft.result}
        return try finish(draft,plan:packing.run(),day:day,metrics:metrics,preset:preset,decorations:decorations)
    }

    static func previewProposal(source:PersonalPage,day:String,metrics:[UUID:Metrics],style:Style?,preset:Preset?,
                                paper:CompositionPaperStyle?,decorations:Bool=true,density:Double=0.5,variant:Int=0) async throws -> PersonalPage {
        let draft=try prepareDraft(source:source,metrics:metrics,style:style,preset:preset,paper:paper,
            decorations:decorations,density:density,variant:variant)
        guard let packing=draft.packing else{return draft.result}
        let worker=Task.detached(priority:.userInitiated){try packing.run()}
        let plan=try await withTaskCancellationHandler(operation:{try await worker.value},onCancel:{worker.cancel()})
        try Task.checkCancellation()
        return try finish(draft,plan:plan,day:day,metrics:metrics,preset:preset,decorations:decorations)
    }

    private static func prepareDraft(source:PersonalPage,metrics:[UUID:Metrics],style:Style?,preset:Preset?,
                                     paper:CompositionPaperStyle?,decorations:Bool,density:Double,variant:Int) throws -> Draft {
        var result=source
        if let paper {
            guard paper.valid else{throw PersonalStorageError.invalid}
            result.compositionPaper=paper;result.paperRatio=nil;result.paperColor=nil
        }
        if let name=result.compositionPaper?.background.asset,UIImage(named:name)==nil {throw PersonalStorageError.unavailable}
        guard style != nil || preset != nil else{return Draft(result:result)}
        let original=source.items.filter{preset == nil || $0.compositionGenerated != true || $0.locked == true}
        var media=original.filter{$0.hasMedia && $0.locked != true}
        let fixed=original.filter{!$0.hasMedia || $0.locked == true}
        if preset == .dayByDay || preset == .paperJourney {
            let index=Dictionary(uniqueKeysWithValues:media.enumerated().map{($0.element.id,$0.offset)})
            media.sort{a,b in
                let da=metrics[a.id]?.event.timestamp,db=metrics[b.id]?.event.timestamp
                if let da,let db,da != db{return da<db}
                if (da==nil) != (db==nil){return da != nil}
                return (index[a.id] ?? 0)<(index[b.id] ?? 0)
            }
        }
        guard !media.isEmpty else {
            // Preserve locked/user art; a blank composition does not invent placeholders.
            result.items=original;return Draft(result:result)
        }
        for i in media.indices {
            if preset != nil && media[i].isSticker && media[i].stickerAspect==nil {media[i].stickerAspect=metrics[media[i].id]?.aspect}
            if preset != nil && media[i].isPhoto && media[i].photoAspect==nil {media[i].photoAspect=metrics[media[i].id]?.aspect}
            if preset == .foodDiary && media[i].isSticker && usesDefaultStickerAppearance(media[i]) {
                let before=media[i]
                media[i].edge = .white;media[i].whiteEdge=true;media[i].edgeWidth=2.5
                if i%5==1 || i%5==3 {media[i].customEdge=CompositionPaperStyle.rgb(0xDEA841);media[i].outlinePattern = .solid}
                else if i%5==2 {media[i].customEdge=CompositionPaperStyle.rgb(0xFFFFFF);media[i].outlinePattern = .dash;media[i].outlineGap=2}
                let ownership=recipeStyleOwnership(from:before,to:media[i])
                media[i].localStyleProperties=ownership
            }
        }
        let inputs=media.map{item -> CompositionV3Packing.Input in
            let size=item.logicalSize();let base=CGSize(width:size.width/item.displayScale,height:size.height/item.displayScale)
            let padding:CGFloat=item.isSticker ? (item.displayEdge == .original && item.outlinePattern==nil ? 0:item.displayEdgeWidth+(item.outlineGap ?? 0))+(item.displayShadow ? 2:0):2
            return .init(size:base,angle:item.angle,shape:metrics[item.id]?.shape,padding:min(40,max(0,padding)))
        }
        let effective=preset?.style ?? style ?? .collection
        let height=result.compositionPaper?.ratio.height ?? CompositionV3Planner.height
        let temporal=preset == .dayByDay || preset == .paperJourney
        let packing=PackingRequest(inputs:inputs,style:effective,preset:preset,height:height,
            avoiding:fixed.map{PaperBoardGeometry.occupied([$0])},variant:variant,density:density,
            layoutOverride:temporal ? nil:style,decorations:decorations)
        return Draft(result:result,original:original,media:media,fixed:fixed,packing:packing)
    }

    private static func finish(_ draft:Draft,plan:CompositionV3Packing.Plan,day:String,metrics:[UUID:Metrics],preset:Preset?,decorations:Bool) throws -> PersonalPage {
        var result=draft.result
        let original=draft.original,media=draft.media,fixed=draft.fixed
        var moved:[UUID:PersonalLayer]=[:]
        for p in plan.placements {
            var item=media[p.index];item.at=LayerPoint(x:p.center.x/340,y:p.center.y/340);item.scale=Double(p.scale);item.angle=p.angle
            moved[item.id]=item
        }
        result.items=original.map{moved[$0.id] ?? $0}
        if var appearance=result.compositionPaper {
            appearance.sectionTops=plan.sections.map{Double($0.top)}
            guard appearance.valid else{throw PersonalStorageError.invalid}
            result.compositionPaper=appearance
        }
        if let preset,decorations {
            let generated=makeDecorations(preset:preset,day:day,plan:plan,media:media,moved:moved,metrics:metrics,fixed:fixed)
            result.items=generated.behind+result.items+generated.front
        }
        guard result.fitsPaper,Set(result.items.map(\.id)).count==result.items.count else{throw PersonalStorageError.invalid}
        return result
    }
    private static let recipeStickerStyle:Set<PageElementStyleProperty> = [.stickerEdge,.stickerEdgeWidth,.stickerEdgeColor,.stickerPattern,.stickerGap]

    static func usesDefaultStickerAppearance(_ item:PersonalLayer)->Bool {
        item.edge==nil && item.edgeWidth==nil && item.customEdge==nil && item.outlinePattern==nil && item.outlineGap==nil && item.backing==nil && item.resolvedLocalStyle.isDisjoint(with:recipeStickerStyle)
    }

    /// Recipe appearance is a baseline, not a single-element edit. Capture
    /// legacy ownership before applying it so a later page default still works.
    static func recipeStyleOwnership(from before:PersonalLayer,to after:PersonalLayer)->Set<PageElementStyleProperty>? {
        let changed=recipeStickerStyle.contains { $0.value(before) != $0.value(after) }
        return changed ? before.resolvedLocalStyle : before.localStyleProperties
    }
    private static func makeDecorations(preset:Preset,day:String,plan:CompositionV3Packing.Plan,media:[PersonalLayer],moved:[UUID:PersonalLayer],metrics:[UUID:Metrics],fixed:[PersonalLayer])->(behind:[PersonalLayer],front:[PersonalLayer]) {
        var behind:[PersonalLayer]=[],front:[PersonalLayer]=[]
        let rgb=CompositionPaperStyle.rgb
        for (sectionIndex,section) in plan.sections.enumerated() {
            let sectionRect=CGRect(x:0,y:section.top,width:340,height:section.height)
            let placements=plan.placements.filter{$0.section==sectionIndex}
            var occupied=placements.map(\.bounds)+fixed.map{PaperBoardGeometry.occupied([$0])}
            func point(_ x:Double,_ y:Double)->LayerPoint {
                let sectionY = section.top + section.height * CGFloat(y)
                return LayerPoint(x:x,y:Double(sectionY / 340.0))
            }
            func text(_ value:String,_ x:Double,_ y:Double,_ width:Double,_ size:Double,_ ink:UInt32,
                      font:String?=nil,typeface:NoteTypeface = .system,bold:Bool=false,italic:Bool=false,curve:Double?=nil,angle:Double=0) -> PersonalLayer {
                var l=PersonalLayer(sticker:"",at:point(x,y),kind:.text)
                l.content=value;l.primaryNote=false;l.templateCompactText=true;l.compositionTextCurve=curve;l.compositionGenerated=true
                l.fontPostScriptName=font;l.typeface=typeface;l.fontSize=size;l.bold=bold;l.italic=italic;l.customInk=rgb(ink)
                l.alignment = .center;l.autoTextWidth=false;l.textWidth=max(36,min(320,width*340));l.scale=1;l.angle=angle
                return l
            }
            func path(_ shape:CompositionDecorShape,_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ ink:UInt32,
                      filled:Bool=false,stroke:Double=1,angle:Double=0,nodes:[LayerPoint]?=nil)->PersonalLayer {
                var l=PersonalLayer(sticker:"",at:point(x,y),kind:.decoration)
                var v=JournalDecoration(kind:.rectangle,width:max(12,w*340),height:max(12,h*section.height))
                v.compositionShape=shape;v.compositionNodes=nodes;v.color=rgb(ink);v.stroke=stroke;v.pattern=filled ? .none:.solid;v.filled=filled
                l.decoration=v;l.compositionGenerated=true;l.scale=1;l.angle=angle
                return l
            }
            func kit(_ id:String,_ x:Double,_ y:Double,_ width:Double,_ ink:UInt32,angle:Double=0)->PersonalLayer? {
                guard let a=VectorKitBundle.asset(id),VectorKitBundle.isVectorArtwork(a) else{return nil}
                var v=VectorKitBundle.decoration(a);v.width=width*340;v.height=v.width/max(0.01,a.aspectRatio)
                if v.canTintKit{v.kitTint=rgb(ink)}
                guard VectorKitBundle.valid(v) else{return nil}
                var l=PersonalLayer(sticker:"",at:point(x,y),kind:.decoration);l.decoration=v;l.compositionGenerated=true;l.scale=1;l.angle=angle
                return l
            }
            func add(_ candidate:PersonalLayer?,optional:Bool=true) {
                guard let candidate else{return}
                // Placement is deterministic and avoids user content. Dynamic
                // sparkles can disappear when no safe gap exists.
                let original=candidate.at
                let offsets:[(Double,Double)]=[(0,0),(-0.025,0),(0.025,0),(0,-0.025),(0,0.025),(-0.05,0),(0.05,0),(0,-0.05),(0,0.05),(-0.08,0),(0.08,0)]
                for (dx,dy) in offsets {
                    var item=candidate;item.at=LayerPoint(x:original.x+dx,y:original.y+dy)
                    let frame=PaperBoardGeometry.occupied([item])
                    guard sectionRect.insetBy(dx:10,dy:8).contains(frame),!occupied.contains(where:{$0.intersects(frame)}) else{continue}
                    front.append(item);occupied.append(frame.insetBy(dx:-1,dy:-1));return
                }
                // Required headings are retained even if a protected manual
                // object occupies the requested header; use a free strip.
                if !optional {
                    for y in stride(from:0.06,through:0.94,by:0.055) {
                        var item=candidate;item.at=point(original.x,y)
                        let frame=PaperBoardGeometry.occupied([item])
                        if sectionRect.insetBy(dx:8,dy:6).contains(frame),!occupied.contains(where:{$0.intersects(frame)}){front.append(item);occupied.append(frame);return}
                    }
                }
            }
            switch preset {
            case .littleThings:
                add(text("little things",0.5,0.085,0.52,27,0x795333,font:"Noteworthy-Bold",typeface:.handwritten,bold:true),optional:false)
                add(kit("e-04",0.095,0.103,0.045,0x8D694C,angle:-9));add(kit("e-04",0.905,0.098,0.04,0xB87D6B,angle:12))
                add(path(.bow,0.5,0.925,0.13,0.047,0x9D7957,stroke:1.1,angle:-3),optional:false)
                for (x,y,a) in [(0.34,0.18,-18.0),(0.67,0.41,15),(0.33,0.85,-20)]{add(path(.heart,x,y,0.035,0.025,0xB47763,stroke:0.9,angle:a))}
                for (x,y,c) in [(0.12,0.35,0xB8975F),(0.88,0.61,0x7E9294),(0.64,0.85,0xB8955F),(0.38,0.64,0x80916F)]{add(kit("c-26",x,y,0.012,UInt32(c)))}
            case .foodDiary:
                add(text("Food diary",0.30,0.084,0.46,30,0x694733,font:"Noteworthy-Bold",typeface:.handwritten,italic:true),optional:false)
                if PersonalDay.date(day) != nil {add(text(PersonalDay.label(day),0.84,0.08,0.20,11,0x725B45,typeface:.mono))}
                add(path(.looseRule,0.20,0.133,0.24,0.027,0xD5A547,stroke:1.2));add(kit("b-35",0.5,0.935,0.80,0xAA8C6B))
                add(kit("b-29",0.10,0.45,0.06,0xD0A24D));add(kit("b-29",0.60,0.86,0.05,0xD0A24D));add(path(.heart,0.88,0.53,0.04,0.03,0xB87B61,stroke:1.1,angle:-15))
            case .slowDays:
                add(text("Buy yourself flowers",0.705,0.153,0.42,13,0x373632,font:"AvenirNext-Regular",curve:0.80,angle:13),optional:false)
                add(text("to grow up with you",0.705,0.255,0.38,11,0x373632,font:"AvenirNext-Regular",curve:0.60,angle:13),optional:false)
                add(text("We will go ashore at last",0.72,0.865,0.44,13,0x373632,font:"AvenirNext-Regular",curve:-0.78,angle:-22),optional:false)
            case .objectStory:
                add(text("my daily life.",0.30,0.135,0.40,13,0x3B3B37,font:"AvenirNext-Medium"),optional:false)
            case .moodboard:
                let standard=placements.count==5
                let x=standard ? 0.65:0.5,y=standard ? 0.421:0.128
                let month=PersonalDay.date(day)?.formatted(.dateTime.month(.wide).locale(Locale(identifier:"en_US")))
                var heading=text(month ?? "Moments",x,y,0.29,17,0x42342B,font:"Georgia-Bold",typeface:.serif,bold:true)
                heading.textBackground=rgb(0xC6AD89);add(heading,optional:false)
                add(text("little moments",standard ? 0.64:0.50,standard ? 0.835:0.89,0.42,20,0xF0E4D2,font:"Georgia-Italic",typeface:.serif,italic:true),optional:false)
                add(path(.heart,standard ? 0.52:0.76,standard ? 0.192:0.14,0.065,0.055,0xCBB493,filled:true,angle:-9))
                if standard {for x in [0.57,0.63]{add(path(.button,x,0.743,0.045,0.034,0xE5D4B4,stroke:1.15))}}
            case .dayByDay,.paperJourney:
                let voyage=preset == .paperJourney
                let ys=CompositionV3Packing.eventYs(placements.count,voyage:voyage)
                let colors:[UInt32]=[0xD89B83,0x88BAC8,0xB8ACD0,0xDCCB75,0xC69CAA]
                if !voyage {
                    if PersonalDay.date(day) != nil {add(text(PersonalDay.label(day).uppercased(),0.70,0.105,0.32,24,0x283E56,font:"Noteworthy-Bold",typeface:.handwritten,bold:true),optional:false)}
                    let lo=0.175,hi=0.855
                    var nodes=[LayerPoint(x:0.5,y:0)]
                    for (i,y) in ys.enumerated(){nodes.append(LayerPoint(x:i%2==0 ? 0.95:0.05,y:(y-lo)/(hi-lo)))}
                    nodes.append(LayerPoint(x:0.5,y:1))
                    let line=path(.serpent,0.5,(lo+hi)/2,0.27,hi-lo,0x393B37,stroke:1.0,nodes:nodes)
                    behind.append(line)
                    for (i,y) in ys.enumerated(){behind.append(path(.heart,i%2==0 ? 0.6215:0.3785,y,0.054,0.041,colors[i%colors.count],filled:true,angle:i%2==0 ? -14:13))}
                }
                let fmt=DateFormatter();fmt.locale=Locale(identifier:"en_US_POSIX");fmt.dateFormat="HH:mm"
                for p in placements {
                    let m=media[p.index],event=metrics[m.id]?.event
                    let box=p.bounds
                    let x=p.center.x/340
                    if let stamp=event?.localClock ?? event?.timestamp.map({fmt.string(from:$0)}) {
                        let y=(box.minY-section.top-9)/section.height
                        add(text(stamp+(voyage ? "":" ·"),x,y,0.28,14,voyage ? 0xF6EAD4:0x283E56,font:"Noteworthy-Bold",typeface:.handwritten,bold:true),optional:false)
                    }
                    if let location=event?.location,!location.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                        let y=(box.maxY-section.top+8)/section.height
                        add(text(String(location.prefix(80)),x,y,0.23,11,voyage ? 0xF6EAD4:0x283E56,font:"AvenirNext-Regular"),optional:false)
                    }
                }
            }
        }
        return (behind,front)
    }
}
