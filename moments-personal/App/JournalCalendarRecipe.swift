import Foundation

/// Gregorian date identities are independent of the user's display locale
/// and of the eventual photo assigned to each slot.
struct JournalCalendarRecipe: Codable, Equatable {
    enum Kind:String,Codable,CaseIterable,Identifiable {
        case quiet="Quiet month", blue="Blue hour", week="Seven quiet days", year="A year in pieces"
        var id:String {rawValue}
        var titleFont:String {
            switch self {case .quiet:"SouthParadise";case .blue:"OfficeTypeWritter";case .week:"GamaHand";case .year:"SilenceRocken"}
        }
        var filledOpacity:Double {self == .week ? 0.65:0.4}
        var defaultSize:Double {switch self {case .quiet:0.82;case .blue:0.84;case .week:0.9;case .year:0.88}}
    }
    var kind:Kind
    var year:Int
    var month:Int
    var day:Int
    var timeZoneID:String
    // New template definitions use the common Sunday-first convention;
    // absent retains the exact historical calendar layout.
    var weekStartsSunday:Bool?
    var size:Double
    var margin:Double=20
    var gapX:Double
    var gapY:Double
    // Optional overrides preserve the four approved default designs and
    // allow copies to be customized without altering stable date anchors.
    var shape:JournalRecipeGeometry.Shape?
    var aspect:Double?
    var corner:Double?
    var margins:JournalRecipeGeometry.Margins?
    struct DraftTransform:Codable,Equatable {
        var dx:Double=0
        var dy:Double=0
        var rotation:Double=0
        var scale:Double?
        var valid:Bool { [dx,dy,rotation].allSatisfy(\.isFinite) && abs(dx)<=680 && abs(dy)<=680 && abs(rotation)<=180 && (scale.map{(0.25...2.5).contains($0)} ?? true) }
    }
    var draftTransform:DraftTransform?
    var valid:Bool {
        (1900...2200).contains(year) && (1...12).contains(month) && (1...31).contains(day) &&
        TimeZone(identifier:timeZoneID) != nil && (0.45...1).contains(size) &&
        (0...48).contains(margin) && (0...30).contains(gapX) && (0...30).contains(gapY) && (aspect.map{(0.25...4).contains($0)} ?? true) && (corner.map{(0...0.5).contains($0)} ?? true) && (margins?.valid ?? true) && (draftTransform?.valid ?? true) && date != nil
    }
    var calendar:Calendar {
        var value=Calendar(identifier:.gregorian)
        value.timeZone=TimeZone(identifier:timeZoneID) ?? TimeZone(secondsFromGMT:0)!
        value.firstWeekday=weekStartsSunday.map{$0 ? 1:2} ?? (kind == .blue ? 1:2)
        value.locale=Locale(identifier:"en_US_POSIX")
        return value
    }
    var date:Date? {
        let parts=DateComponents(year:year,month:month,day:day,hour:12)
        guard let result=calendar.date(from:parts) else{return nil}
        let actual=calendar.dateComponents([.year,.month,.day],from:result)
        return actual.year==year && actual.month==month && actual.day==day ? result:nil
    }
    init(kind:Kind,date:Date,timeZone:TimeZone = .current) {
        var cal=Calendar(identifier:.gregorian);cal.timeZone=timeZone
        let parts=cal.dateComponents([.year,.month,.day],from:date)
        self.kind=kind;year=parts.year ?? 2026;month=parts.month ?? 1;day=parts.day ?? 1
        timeZoneID=timeZone.identifier;size=kind.defaultSize
        switch kind {
        case .quiet:gapX=6;gapY=17
        case .blue:gapX=0;gapY=0
        case .week:gapX=15;gapY=5
        case .year:gapX=12;gapY=8
        }
    }
    struct Slot:Equatable {
        let key:String
        let label:String
        let frame:CGRect
        let labelCenter:CGPoint
    }

    /// A date with multiple collected cutouts is ambiguous until the user
    /// explicitly chooses its representative. Never infer one from a shared
    /// source-photo digest: one photo can produce several distinct stickers.
    static func resolveDailyRepresentative(_ records:[DailyStickerRecord],representativeID:UUID?)->DailyStickerRecord? {
        if let representativeID,let selected=records.first(where:{$0.id==representativeID}) {return selected}
        // A stale selection is harmless when only one valid record remains.
        // Never guess when two or more candidates are still present.
        return records.count==1 ? records[0]:nil
    }
    private func key(_ value:Date)->String {
        let c=calendar.dateComponents([.year,.month,.day],from:value)
        return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)
    }
    private func formatter(_ format:String)->DateFormatter {
        let f=DateFormatter();f.calendar=calendar;f.timeZone=calendar.timeZone;f.locale=Locale(identifier:"en_US_POSIX");f.dateFormat=format
        return f
    }
    var title:String {
        switch kind {
        case .quiet:return date.map{formatter("MMMM").string(from:$0)+", slowly"} ?? "Quiet month"
        case .blue:return "The days between"
        case .week:return "Seven quiet days"
        case .year:return "A year in pieces"
        }
    }
    var subtitle:String {
        guard let date else{return ""}
        switch kind {
        case .quiet:return "LITTLE THINGS  /  "+String(year)
        case .blue:return formatter("MMMM yyyy").string(from:date).uppercased()
        case .year:return String(year)+"  /  TWELVE MOMENTS"
        case .week:
            guard let start=calendar.dateInterval(of:.weekOfYear,for:date)?.start,
                  let end=calendar.date(byAdding:.day,value:6,to:start) else{return ""}
            return formatter("MMM dd").string(from:start).uppercased()+"—"+formatter("MMM dd, yyyy").string(from:end).uppercased()
        }
    }

    func safeRect(in paper:CGRect)->CGRect {(margins ?? .init(margin)).inset(paper)}

    /// The calendar grid owns full cells, including leading and trailing
    /// blanks. Photo frames can be smaller than cells; neither gaps nor a
    /// custom photo shape should move the date labels or the grid itself.
    func monthGrid(in paper:CGRect)->(rect:CGRect,rows:Int,offset:Int)? {
        guard kind == .quiet || kind == .blue,valid,let date,
              let start=calendar.dateInterval(of:.month,for:date)?.start,
              let range=calendar.range(of:.day,in:.month,for:date) else{return nil}
        let safe=safeRect(in:paper)
        let top=safe.minY+min(72,safe.height*0.2)
        let available=CGRect(x:safe.minX,y:top,width:safe.width,height:safe.maxY-top)
        let width=available.width*size,height=available.height*size
        let y=kind == .blue ? available.maxY-height:available.midY-height/2
        let offset=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7
        let rows=(offset+range.count+6)/7
        let rect=CGRect(x:available.midX-width/2-gapX/2,y:y+14-gapY/2,
                        width:width+gapX,height:height-14+gapY)
        guard rect.width>0,rect.height>0,rows>0 else{return nil}
        return (rect,rows,offset)
    }

    /// Logical 340-point paper geometry. Empty and filled slots have exactly
    /// the same label anchor. Dates are never shifted to make room for media.
    func slots(in paper:CGRect)->[Slot]? {
        guard valid,let date,paper.width>0,paper.height>0 else{return nil}
        let safe=safeRect(in:paper)
        let top=safe.minY+min(72,safe.height*0.2)
        let available=CGRect(x:safe.minX,y:top,width:safe.width,height:safe.maxY-top)
        guard available.width>0,available.height>0 else{return nil}
        let width=available.width*size,height=available.height*size
        let y=kind == .blue ? available.maxY-height:available.midY-height/2
        let target=CGRect(x:available.midX-width/2,y:y,width:width,height:height)
        var slots:[Slot]=[]
        if kind == .year {
            let cw=(target.width-2*gapX)/3,ch=(target.height-3*gapY)/4
            guard cw>0,ch>12 else{return nil}
            for index in 0..<12 {
                let x=target.minX+Double(index%3)*(cw+gapX),y=target.minY+Double(index/3)*(ch+gapY)
                let h=min(ch-12,cw*0.75),w=h*4/3
                let frame=CGRect(x:x+(cw-w)/2,y:y,width:w,height:h)
                let monthDate=calendar.date(from:DateComponents(year:year,month:index+1,day:1,hour:12))!
                slots.append(Slot(key:String(key(monthDate).prefix(7)),label:formatter("MMM").string(from:monthDate).uppercased(),frame:frame,labelCenter:CGPoint(x:x+cw/2,y:y+h+6)))
            }
        } else if kind == .week {
            guard let start=calendar.dateInterval(of:.weekOfYear,for:date)?.start else{return nil}
            let ch=(target.height-6*gapY)/7
            let w=min(target.width*0.58,ch*4/3),h=w*0.75
            guard h>0,w>0 else{return nil}
            for index in 0..<7 {
                guard let d=calendar.date(byAdding:.day,value:index,to:start) else{return nil}
                let cy=target.minY+Double(index)*(ch+gapY)+ch/2
                let frame=CGRect(x:target.maxX-w,y:cy-h/2,width:w,height:h)
                slots.append(Slot(key:key(d),label:formatter("EEE dd").string(from:d).uppercased(),frame:frame,labelCenter:CGPoint(x:target.minX+(target.width-w-gapX)/2,y:cy)))
            }
        } else {
            guard let start=calendar.dateInterval(of:.month,for:date)?.start,let range=calendar.range(of:.day,in:.month,for:date) else{return nil}
            let offset=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7
            let rows=(offset+range.count+6)/7
            let cw=(target.width-6*gapX)/7
            let ch=(target.height-14-Double(rows-1)*gapY)/Double(rows)
            let edge=min(cw,ch)
            guard edge>0 else{return nil}
            for index in 0..<range.count {
                guard let d=calendar.date(byAdding:.day,value:index,to:start) else{return nil}
                let cell=index+offset
                let cx=target.minX+Double(cell%7)*(cw+gapX)+cw/2
                let cy=target.minY+14+Double(cell/7)*(ch+gapY)+ch/2
                let frame=CGRect(x:cx-edge/2,y:cy-edge/2,width:edge,height:edge)
                let anchor=kind == .blue ? CGPoint(x:cx-(cw+gapX)/2+7,y:cy-(ch+gapY)/2+7):CGPoint(x:cx,y:cy+3)
                slots.append(Slot(key:key(d),label:String(index+1),frame:frame,labelCenter:anchor))
            }
        }
        if let shape,shape != .natural {
            let target=shape == .circle || shape == .square || shape == .star ? 1:(aspect ?? 1)
            slots=slots.map { slot in
                let width=min(slot.frame.width,slot.frame.height*target)
                let height=width/target
                let frame=CGRect(x:slot.frame.midX-width/2,y:slot.frame.midY-height/2,width:width,height:height)
                return Slot(key:slot.key,label:slot.label,frame:frame,labelCenter:slot.labelCenter)
            }
        }
        guard Set(slots.map(\.key)).count==slots.count,
              slots.allSatisfy({JournalRecipeGeometry.contains(paper,$0.frame)}) else{return nil}
        return slots
    }
}

 
/// Calendar definitions contain geometry and a default period only, never
/// page instances, private media, authored text or resource identifiers.
struct JournalSavedCalendar: Codable, Equatable, Identifiable {
    let id:UUID
    var name:String
    let version:Int
    let recipe:JournalCalendarRecipe
    var valid:Bool {
        version==1 && !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        name.count<=60 && recipe.valid
    }
    init(name:String,recipe:JournalCalendarRecipe) {
        id=UUID();self.name=name;version=1;self.recipe=recipe
    }
}
