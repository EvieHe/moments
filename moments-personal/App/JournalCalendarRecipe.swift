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
        var emptyOpacity:Double {self == .year ? 0.85:0.9}
        var filledOpacity:Double {self == .year ? 0.85:self == .week ? 0.65:0.4}
        var defaultSize:Double {switch self {case .quiet:0.82;case .blue:0.84;case .week:0.9;case .year:0.88}}
    }
    // Absent on earlier pages. Calendar arithmetic stays independent of artwork.
    enum Print:String,Codable,CaseIterable {
        case nine,tree,sea,night
        var kind:Kind {
            switch self {
            case .nine,.sea:return .quiet
            case .night:return .blue
            case .tree:return .year
            }
        }
    }
    var printStyle:Print?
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
        (printStyle == nil || printStyle?.kind == kind) && (1900...2200).contains(year) && (1...12).contains(month) && (1...31).contains(day) &&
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
    /// Capacity is a date contract, independent of whether a particular
    /// spacing/size combination fits the target sheet.
    var capacity:Int {
        if printStyle == .nine {return 9}
        guard let date else{return 0}
        switch kind {
        case .week:return 7
        case .year:return 12
        default:return calendar.range(of:.day,in:.month,for:date)?.count ?? 0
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
        let offset=(calendar.component(.weekday,from:start)-calendar.firstWeekday+7)%7
        let rows=(offset+range.count+6)/7
        if let style=printStyle {
            guard style == .sea || style == .night else{return nil}
            let sea=style == .sea
            let top=paper.height*(sea ? 0.30:0.491)-(rows==6 ? paper.height*0.012:0)
            let maxStep=(paper.height-top-0.03*paper.height)/Double(rows)
            let scale=CGFloat(size/kind.defaultSize)
            let desired=paper.width*(sea ? 0.1148:0.1136)
            let availableWidth=paper.width-2*max(0,margin-20)
            let step=min(desired*scale,min(availableWidth/7,maxStep))
            let pitch=sea ? min(maxStep,max(step,paper.height*0.082*scale)):step
            guard step>0,pitch>0 else{return nil}
            let rect=CGRect(x:paper.midX-3.5*step,y:top,width:7*step,height:Double(rows)*pitch)
            return (rect,rows,offset)
        }
        let bottom=kind == .blue ? min(safe.maxY,paper.maxY-58*paper.height/453.333):safe.maxY
        let preferredTop=paper.minY+129*paper.height/453.333
        let minimumTop=kind == .blue ? safe.minY+min(150,safe.height*0.44):max(safe.minY+70,preferredTop)
        let heightBudget=min(safe.height*size,bottom-minimumTop)
        let edge=min((safe.width*size-6*gapX)/7,(heightBudget-Double(rows-1)*gapY)/Double(rows))
        guard edge>=1,edge.isFinite else{return nil}
        let contentHeight=Double(rows)*edge+Double(rows-1)*gapY
        let top=kind == .blue ? bottom-contentHeight:minimumTop
        let width=7*(edge+gapX),height=Double(rows)*(edge+gapY)
        let rect=CGRect(x:safe.midX-width/2,y:top-gapY/2,width:width,height:height)
        return (rect,rows,offset)
    }

    /// Reproduce the approved r6 geometry at portrait size; constrain the
    /// same proportions and actual inter-frame gaps on other paper ratios.
    func slots(in paper:CGRect)->[Slot]? {
        guard valid,let date,paper.width>0,paper.height>0 else{return nil}
        let safe=safeRect(in:paper)
        var slots:[Slot]=[]
        if let style=printStyle,style == .nine || style == .tree {
            let nine=style == .nine
            let scale=CGFloat(size/kind.defaultSize)
            let w=paper.width,h=paper.height
            let step=min((w-2*max(0,margin-20))/3,w*(nine ? 0.255:0.30)*scale)
            let pitch=nine ? min(w*0.313*scale,h*0.235):h*0.165*scale
            let width=min(step,w*(nine ? 0.215:0.206)*scale)-gapX
            let height=nine ? min(width,pitch)-gapY:min(pitch,h*(h/w>1.55 ? 0.104:0.113)*scale)-gapY
            let actualWidth=nine ? height:width
            guard min(height,actualWidth)>=12 else{return nil}
            let shortMonths=calendar.shortMonthSymbols
            for i in 0..<(nine ? 9:12) {
                let x=paper.midX+CGFloat(i%3-1)*step
                let row=CGFloat(i/3)
                let y:CGFloat=nine ? h*0.5+(row-1)*pitch-w*0.005:h*0.306+row*pitch+height/2
                let frame=CGRect(x:x-actualWidth/2,y:y-height/2,width:actualWidth,height:height)
                let label=nine ? "(\(i+1))":shortMonths[i].uppercased()
                let identity=nine ? "frame-\(i)":String(format:"%04d-%02d",year,i+1)
                let anchor=nine ? frame.maxY+min(0.035*w,(pitch-height)/2):frame.minY-h*0.0195
                slots.append(Slot(key:identity,label:label,frame:frame,labelCenter:CGPoint(x:x,y:anchor)))
            }
        } else if kind == .year {
            let top=max(safe.minY+65,paper.minY+108*paper.height/453.333)
            let budget=min(safe.height*size,safe.maxY-top)
            let h=min((safe.width*size-2*gapX)/4,(budget-3*(19+gapY))/4)
            let w=h*4/3
            guard w>0,h>0 else{return nil}
            let x0=safe.midX-(3*w+2*gapX)/2
            for index in 0..<12 {
                let x=x0+Double(index%3)*(w+gapX),y=top+Double(index/3)*(h+19+gapY)
                let frame=CGRect(x:x,y:y,width:w,height:h)
                guard let monthDate=calendar.date(from:DateComponents(year:year,month:index+1,day:1,hour:12)) else{return nil}
                slots.append(Slot(key:String(key(monthDate).prefix(7)),label:formatter("MMM").string(from:monthDate).uppercased(),frame:frame,labelCenter:CGPoint(x:x+w/2,y:y-6)))
            }
        } else if kind == .week {
            guard let start=calendar.dateInterval(of:.weekOfYear,for:date)?.start else{return nil}
            let top=max(safe.minY+62,paper.minY+99*paper.height/453.333)
            let budget=min(safe.height*size,safe.maxY-top)
            let h=min(39*size/0.9,(budget-6*gapY)/7,(safe.width*size-64-gapX)*0.75)
            let w=h*4/3
            guard h>0,w>0 else{return nil}
            let x0=safe.midX-(64+gapX+w)/2
            for index in 0..<7 {
                guard let d=calendar.date(byAdding:.day,value:index,to:start) else{return nil}
                let cy=top+Double(index)*(h+gapY)+h/2
                let frame=CGRect(x:x0+64+gapX,y:cy-h/2,width:w,height:h)
                slots.append(Slot(key:key(d),label:formatter("EEE  dd").string(from:d).uppercased(),frame:frame,labelCenter:CGPoint(x:x0+32,y:cy+3)))
            }
        } else {
            guard let start=calendar.dateInterval(of:.month,for:date)?.start,
                  let range=calendar.range(of:.day,in:.month,for:date),
                  let grid=monthGrid(in:paper) else{return nil}
            let stepX=grid.rect.width/7,stepY=grid.rect.height/Double(grid.rows)
            let edge:CGFloat
            if printStyle == .sea {
                edge=min(stepX,stepY)*0.7875-max(gapX,gapY)
            } else {edge=min(stepX-gapX,stepY-gapY)}
            if printStyle != nil && edge<12 {return nil}
            guard edge>0 else{return nil}
            for index in 0..<range.count {
                guard let d=calendar.date(byAdding:.day,value:index,to:start) else{return nil}
                let cell=index+grid.offset
                let cx=grid.rect.minX+(Double(cell%7)+0.5)*stepX
                let cy=grid.rect.minY+(Double(cell/7)+0.5)*stepY
                let frame=CGRect(x:cx-edge/2,y:cy-edge/2,width:edge,height:edge)
                let anchor:CGPoint
                if printStyle == .sea {anchor=CGPoint(x:cx,y:cy)}
                else if printStyle == .night {anchor=CGPoint(x:cx-stepX/2+5,y:cy-stepY/2+5)}
                else {anchor=kind == .blue ? CGPoint(x:grid.rect.minX+Double(cell%7)*stepX+7,y:grid.rect.minY+Double(cell/7)*stepY+7):CGPoint(x:cx,y:cy+3)}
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
