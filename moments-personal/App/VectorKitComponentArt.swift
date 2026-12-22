import SwiftUI

/// Source-coordinate art rebuilt from V1 SVG outlines, with live native text
/// and component fields. The original outlined lettering remains untouched.
struct VectorKitComponentArt: View {
    let value: JournalDecoration
    var reflow=false

    var body: some View {
        GeometryReader { geo in
            if reflow,let spec=value.kitComponentSpec,spec.textKind=="text",spec.multiFields==nil,
               [.box,.pill,.ellipse,.smallEllipse].contains(spec.family) {
                flexibleLabel(spec:spec,size:geo.size)
            } else if let spec=value.kitComponentSpec, let id=value.kitAssetID,
               let box=VectorKitBundle.asset(id)?.viewBox,box.count==4 {
                let unit=min(geo.size.width/box[2],geo.size.height/box[3])
                let size=CGSize(width:box[2]*unit,height:box[3]*unit)
                let transform=CGAffineTransform(a:unit,b:0,c:0,d:unit,tx:-box[0]*unit,ty:-box[1]*unit)
                ZStack(alignment:.topLeading) {
                    Canvas { context,_ in
                        drawShape(context:context,spec:spec,transform:transform,unit:unit)
                    }
                    if let typography=KitLabelTypography.source[id],let text=value.kitText,
                       let asset=VectorKitBundle.asset(id) {
                        KitNativeLabel(text:text,typography:typography,color:value.color,
                            isOriginal:text==VectorKitBundle.defaultComponentText(asset),unit:unit,box:box)
                    } else { componentText(spec:spec,unit:unit,box:box) }
                }.frame(width:size.width,height:size.height)
                    .position(x:geo.size.width/2,y:geo.size.height/2)
            }
        }
    }
    private func flexibleLabel(spec:KitComponentSpec,size:CGSize)->some View {
        let background=spec.colorEditable ? value.kitBackground:spec.background
        let stroke=max(0.5,min(size.width,size.height)*0.025)
        let radius=spec.family == .pill ? min(size.width,size.height)/2:0
        return ZStack {
            if spec.family == .ellipse || spec.family == .smallEllipse {
                Ellipse().fill(background?.color ?? .clear)
                    .overlay{Ellipse().strokeBorder(spec.outline?.color ?? .clear,lineWidth:stroke)}
            } else {
                RoundedRectangle(cornerRadius:radius).fill(background?.color ?? .clear)
                    .overlay{RoundedRectangle(cornerRadius:radius).strokeBorder(spec.outline?.color ?? .clear,lineWidth:stroke)}
            }
            Text(value.kitText ?? "").font(.system(size:max(1,min(size.height*0.45,size.width*0.30)),weight:.semibold))
                .foregroundStyle(value.color.color).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.15)
                .padding(max(1,min(size.width,size.height)*0.10))
        }.frame(width:size.width,height:size.height)
    }
    private func drawShape(context:GraphicsContext,spec:KitComponentSpec,transform:CGAffineTransform,unit:CGFloat) {
        let bg=spec.colorEditable ? value.kitBackground : spec.background
        func paint(_ path:Path,fill:JournalRGB?=nil,stroke:JournalRGB?=nil,width:CGFloat=2,dash:[CGFloat]=[]) {
            let p=path.applying(transform)
            if let fill { context.fill(p,with:.color(fill.color)) }
            if let stroke { context.stroke(p,with:.color(stroke.color),style:StrokeStyle(lineWidth:width*unit,lineCap:.round,lineJoin:.round,dash:dash.map{$0*unit})) }
        }
        func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat=0)->Path {
            Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:radius)
        }
        func ellipse(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat)->Path { Path(ellipseIn:CGRect(x:x,y:y,width:w,height:h)) }
        func line(_ pts:[CGPoint],closed:Bool=false)->Path {
            var p=Path();p.addLines(pts);if closed{p.closeSubpath()};return p
        }
        switch spec.family {
        case .box: paint(rect(15,18,270,84),fill:bg,stroke:spec.outline)
        case .pill: paint(rect(15,25,270,70,35),fill:bg)
        case .ellipse: paint(ellipse(15,13,270,94),fill:bg,stroke:spec.outline,width:3)
        case .smallEllipse: paint(ellipse(30,16,240,88),fill:bg,stroke:spec.outline,width:3)
        case .brackets:
            var p=Path()
            p.move(to:CGPoint(x:76,y:42));p.addLine(to:CGPoint(x:76,y:19));p.addLine(to:CGPoint(x:110,y:19))
            p.move(to:CGPoint(x:190,y:19));p.addLine(to:CGPoint(x:224,y:19));p.addLine(to:CGPoint(x:224,y:42))
            p.move(to:CGPoint(x:224,y:78));p.addLine(to:CGPoint(x:224,y:101));p.addLine(to:CGPoint(x:190,y:101))
            p.move(to:CGPoint(x:110,y:101));p.addLine(to:CGPoint(x:76,y:101));p.addLine(to:CGPoint(x:76,y:78))
            paint(p,stroke:spec.outline,width:4)
        case .tag:
            paint(line([CGPoint(x:28,y:60),CGPoint(x:72,y:22),CGPoint(x:265,y:22),CGPoint(x:265,y:98),CGPoint(x:72,y:98)],closed:true),stroke:spec.outline,width:3)
            paint(ellipse(65,51,18,18),stroke:spec.outline,width:3)
        case .bubble:
            var p=Path();p.move(to:CGPoint(x:41,y:18));p.addLine(to:CGPoint(x:258,y:18))
            p.addQuadCurve(to:CGPoint(x:280,y:43),control:CGPoint(x:280,y:18));p.addLine(to:CGPoint(x:280,y:75))
            p.addQuadCurve(to:CGPoint(x:258,y:98),control:CGPoint(x:280,y:98))
            for point in [CGPoint(x:83,y:98),CGPoint(x:54,y:113),CGPoint(x:59,y:98),CGPoint(x:41,y:98)] { p.addLine(to:point) }
            p.addQuadCurve(to:CGPoint(x:19,y:75),control:CGPoint(x:19,y:98));p.addLine(to:CGPoint(x:19,y:43))
            p.addQuadCurve(to:CGPoint(x:41,y:18),control:CGPoint(x:19,y:18));p.closeSubpath()
            paint(p,fill:bg,stroke:spec.outline,width:3)
        case .cloud:
            var p=Path();p.move(to:CGPoint(x:39,y:88))
            let curves:[[CGFloat]]=[[7,85,7,41,40,35],[45,7,91,5,107,27],[129,5,169,9,181,29],[212,7,253,22,256,43],[292,46,295,89,263,95],[233,111,205,96,185,99],[160,116,128,107,111,100],[89,113,60,105,39,88]]
            for v in curves { p.addCurve(to:CGPoint(x:v[4],y:v[5]),control1:CGPoint(x:v[0],y:v[1]),control2:CGPoint(x:v[2],y:v[3])) }
            p.closeSubpath();paint(p,fill:bg,stroke:spec.outline,width:3)
        case .flag:
            var p=Path();p.move(to:CGPoint(x:16,y:30));p.addQuadCurve(to:CGPoint(x:150,y:30),control:CGPoint(x:80,y:7));p.addQuadCurve(to:CGPoint(x:284,y:30),control:CGPoint(x:220,y:53))
            p.addLine(to:CGPoint(x:284,y:90));p.addQuadCurve(to:CGPoint(x:150,y:90),control:CGPoint(x:220,y:68));p.addQuadCurve(to:CGPoint(x:16,y:90),control:CGPoint(x:80,y:112));p.closeSubpath();paint(p,fill:bg)
        case .ribbon: paint(line([CGPoint(x:15,y:24),CGPoint(x:285,y:24),CGPoint(x:263,y:60),CGPoint(x:285,y:96),CGPoint(x:15,y:96),CGPoint(x:37,y:60)],closed:true),fill:bg,stroke:spec.outline)
        case .dashed: paint(rect(18,18,264,84,26),stroke:spec.outline,width:3,dash:[8,7])
        case .doubleBox:
            paint(rect(17,19,266,82,14),stroke:spec.outline,width:3)
            paint(rect(23,24,254,71,12),stroke:spec.outline,width:2)
        case .rounded: paint(rect(15,12,270,96,18),fill:bg,stroke:spec.outline)
        case .seal:
            paint(ellipse(96,6,108,108),fill:bg)
            paint(ellipse(103,13,94,94),stroke:spec.outline)
        case .dateTicket:
            var p=Path();p.move(to:CGPoint(x:19,y:17));p.addLine(to:CGPoint(x:281,y:17));p.addLine(to:CGPoint(x:281,y:37));p.addQuadCurve(to:CGPoint(x:281,y:83),control:CGPoint(x:254,y:60))
            for point in [CGPoint(x:281,y:103),CGPoint(x:19,y:103),CGPoint(x:19,y:83)] { p.addLine(to:point) }
            p.addQuadCurve(to:CGPoint(x:19,y:37),control:CGPoint(x:46,y:60));p.closeSubpath()
            paint(p,fill:bg,stroke:spec.outline,width:3)
            paint(line([CGPoint(x:50,y:65),CGPoint(x:250,y:65)]),stroke:spec.outline,dash:[3,5])
        case .calendar:
            paint(rect(88,5,124,110,10),fill:bg,stroke:spec.outline)
            paint(rect(88,5,124,35,8),fill:KitComponentSpec.rgb(0xb0806c))
            for x in [CGFloat(115),CGFloat(185)] { paint(line([CGPoint(x:x,y:1),CGPoint(x:x,y:15)]),stroke:spec.foreground,width:4) }
        case .palette:
            let colors=value.kitColors ?? JournalDecoration.originalKitColors
            for (i,color) in colors.enumerated() { paint(ellipse(43+80*CGFloat(i),33,54,54),fill:color) }
        case .progress:
            paint(rect(20,39,260,42,6),stroke:spec.outline,width:3)
            let progress=min(1,max(0,value.kitData?.scalar ?? 0))
            // Preserve the original seven visible bars at its initial 7/12 value;
            // extend that exact repeated geometry as the user edits progress.
            for i in 0..<12 {
                let x=CGFloat(i)*19.5+21.5
                let path=line([CGPoint(x:x,y:76.2),CGPoint(x:x+14.5,y:43.8),CGPoint(x:x+24.5,y:43.8),CGPoint(x:x+10,y:76.2)],closed:true)
                let fraction=min(1,max(0,progress*12-Double(i)))
                if fraction>=1 { paint(path,fill:spec.foreground) }
                else if fraction>0 {
                    var clipped=context
                    let clip=CGRect(x:x,y:43.8,width:24.5*CGFloat(fraction),height:32.4)
                    clipped.clip(to:Path(clip).applying(transform))
                    clipped.fill(path.applying(transform),with:.color(spec.foreground.color))
                }
            }
        case .weekRange, .count:
            paint(rect(10,9,280,102,18),fill:bg,stroke:spec.outline)
            let accent:UInt32=value.kitAssetID=="b-11" ? 0x87956e : value.kitAssetID=="b-12" ? 0xc58d78 : 0xe9b746
            var p=Path();p.move(to:CGPoint(x:58,y:99));p.addQuadCurve(to:CGPoint(x:242,y:98),control:CGPoint(x:145,y:90))
            paint(p,stroke:KitComponentSpec.rgb(accent),width:5)
        case .tracker:
            let flags=value.kitData?.flags ?? Array(repeating:false,count:7)
            for i in 0..<7 {
                let x=CGFloat(24+42*i)
                paint(ellipse(x-10,67,20,20),fill:flags.indices.contains(i) && flags[i] ? spec.foreground : nil,stroke:spec.outline)
            }
        case .checklist:
            paint(rect(17,9,266,102,8),fill:bg)
            let items=value.kitData?.items ?? []
            for i in 0..<3 {
                let y=CGFloat(30+31*i)
                let checked=items.indices.contains(i) && items[i].checked
                paint(ellipse(29,y-8,16,16),fill:checked ? spec.foreground : nil,stroke:spec.outline)
                if checked {
                    paint(line([CGPoint(x:32,y:y),CGPoint(x:36,y:y+4),CGPoint(x:42,y:y-4)]),stroke:KitComponentSpec.rgb(0xffffff),width:2)
                }
            }
        case .music:
            paint(rect(12,7,276,106,12),fill:bg)
            paint(rect(24,19,47,47,4),fill:KitComponentSpec.rgb(0xe8e3da))
            paint(line([CGPoint(x:25,y:74),CGPoint(x:275,y:74)]),stroke:KitComponentSpec.rgb(0xaaaaaa))
            let x=25+250*CGFloat(min(1,max(0,value.kitData?.scalar ?? 0)))
            paint(ellipse(x-4,70,8,8),fill:spec.foreground)
            for n in [90,110] {
                paint(line([CGPoint(x:n,y:83),CGPoint(x:n-14,y:92),CGPoint(x:n,y:101)],closed:true),fill:spec.foreground)
            }
            for n in [190,210] {
                paint(line([CGPoint(x:n,y:83),CGPoint(x:n+14,y:92),CGPoint(x:n,y:101)],closed:true),fill:spec.foreground)
            }
            paint(rect(143,83,5,18),fill:spec.foreground);paint(rect(153,83,5,18),fill:spec.foreground)
        case .renamePanel, .retryPanel:
            paint(rect(15,8,270,104,9),fill:bg,stroke:spec.outline)
            paint(rect(33,52,234,24,4),fill:KitComponentSpec.rgb(0xffffff),stroke:KitComponentSpec.rgb(0xbbbbbb))
            paint(line([CGPoint(x:15,y:83),CGPoint(x:285,y:83)]),stroke:KitComponentSpec.rgb(0xcccccc),width:1)
            paint(line([CGPoint(x:150,y:83),CGPoint(x:150,y:112)]),stroke:KitComponentSpec.rgb(0xcccccc),width:1)
        case .dateLine,.dictionary: break
        }
    }

    @ViewBuilder private func componentText(spec:KitComponentSpec,unit:CGFloat,box:[Double])->some View {
        let text=value.kitText ?? ""
        switch spec.family {
        case .palette,.progress: EmptyView()
        case .weekRange:
            let dates=value.kitData?.strings ?? [:]
            let start=dates["startDate"] ?? "",end=dates["endDate"] ?? ""
            let calendar=Calendar(identifier:.iso8601)
            let week=PersonalDay.date(start).map { calendar.component(.weekOfYear,from:$0) } ?? 0
            let from=Self.formattedDate(start,"MM.dd"),to=Self.formattedDate(end,"MM.dd")
            let sameYear=start.prefix(4)==end.prefix(4)
            let range=sameYear ? from+"–"+to : Self.formattedDate(start,"yyyy.MM.dd")+"–"+Self.formattedDate(end,"yyyy.MM.dd")
            label("WEEK "+String(week),x:150,y:28,w:230,h:30,font:30,unit:unit,box:box,color:value.color,weight:.regular)
            label(range,x:150,y:72,w:250,h:38,font:42,unit:unit,box:box,color:value.color,weight:.bold)
        case .count:
            let unitText=value.kitData?.strings["unit"] ?? ""
            let title=value.kitAssetID=="b-12" ? "睡眠均值" : value.kitAssetID=="b-11" ? "本周运动" : "本周吃了"
            label(title,x:150,y:29,w:230,h:30,font:26,unit:unit,box:box,color:value.color,weight:.regular)
            label((value.kitData?.displayScalar ?? "")+" "+unitText,x:150,y:69,w:250,h:48,font:49,unit:unit,box:box,color:value.color,weight:value.kitAssetID=="b-12" ? .bold:.regular)
        case .tracker:
            ForEach(Array(["MON","TUE","WED","THU","FRI","SAT","SUN"].enumerated()),id:\.offset) { i,day in
                label(day,x:CGFloat(24+42*i),y:34,w:40,h:16,font:14,unit:unit,box:box,color:value.color,weight:.regular,design:.monospaced)
            }
        case .checklist:
            let items=value.kitData?.items ?? []
            ForEach(items.indices,id:\.self) { i in
                label(items[i].text,x:160,y:CGFloat(30+31*i),w:213,h:24,font:23,unit:unit,box:box,color:value.color,weight:.regular)
            }
        case .music:
            label(value.kitData?.strings["title"] ?? "",x:178,y:30,w:192,h:22,font:22,unit:unit,box:box,color:value.color)
            label(value.kitData?.strings["subtitle"] ?? "",x:178,y:49,w:192,h:18,font:18,unit:unit,box:box,color:value.color,weight:.regular)
        case .dictionary:
            label(value.kitData?.strings["title"] ?? "",x:150,y:31,w:260,h:44,font:42,unit:unit,box:box,color:value.color,weight:.bold,design:.serif)
            label(value.kitData?.strings["definition"] ?? "",x:150,y:74,w:260,h:30,font:20,unit:unit,box:box,color:value.color,lines:2,weight:.regular)
        case .renamePanel,.retryPanel:
            label(value.kitData?.strings["title"] ?? "",x:150,y:32,w:242,h:31,font:26,unit:unit,box:box,color:value.color)
            label(value.kitData?.strings[spec.family == .renamePanel ? "value" : "message"] ?? "",x:150,y:64,w:220,h:20,font:18,unit:unit,box:box,color:value.color)
            label("Cancel",x:82,y:97,w:124,h:21,font:17,unit:unit,box:box,color:value.color,weight:.regular)
            label("Save",x:217,y:97,w:124,h:21,font:17,unit:unit,box:box,color:value.color,weight:.regular)
        case .calendar:
            let date=PersonalDay.date(text)
            let month=date?.formatted(.dateTime.month(.abbreviated).locale(PersonalDay.displayLocale)).uppercased() ?? ""
            let number=String(text.suffix(2))
            let weekday=date?.formatted(.dateTime.weekday(.abbreviated).locale(PersonalDay.displayLocale)).uppercased() ?? ""
            label(month,x:150,y:23,w:112,h:24,font:20,unit:unit,box:box,color:KitComponentSpec.rgb(0xffffff))
            label(number,x:150,y:70,w:105,h:49,font:49,unit:unit,box:box,color:value.color)
            label(weekday,x:150,y:102,w:100,h:16,font:13,unit:unit,box:box,color:value.color)
        case .dateTicket:
            label("DATE",x:150,y:42,w:208,h:35,font:27,unit:unit,box:box,color:value.color,weight:.regular,design:.monospaced)
            label(Self.formattedDate(text,"yyyy.MM.dd"),x:150,y:84,w:230,h:26,font:24,unit:unit,box:box,color:value.color,weight:.regular,design:.monospaced)
        case .dateLine:
            label(Self.formattedDate(text,"MMM dd / yyyy").uppercased(),x:box[0]+box[2]/2,y:box[1]+box[3]/2,w:box[2],h:box[3],font:30,unit:unit,box:box,color:value.color,weight:.regular,design:.monospaced)
        case .seal: label(text,x:150,y:60,w:86,h:75,font:62,unit:unit,box:box,color:value.color)
        case .tag: label(text,x:176,y:60,w:166,h:60,font:32,unit:unit,box:box,color:value.color)
        case .brackets: label(text,x:150,y:60,w:126,h:65,font:30,unit:unit,box:box,color:value.color)
        case .bubble: label(text,x:150,y:57,w:226,h:64,font:43,unit:unit,box:box,color:value.color)
        case .smallEllipse: label(text,x:150,y:60,w:224,h:68,font:42,unit:unit,box:box,color:value.color,italic:true)
        default: label(text,x:150,y:60,w:min(238,box[2]-12),h:min(68,box[3]-12),font:44,unit:unit,box:box,color:value.color)
        }
    }
    private static func formattedDate(_ key:String,_ pattern:String)->String {
        guard let date=PersonalDay.date(key) else { return "" }
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.calendar=PersonalDay.calendar
        formatter.timeZone=PersonalDay.calendar.timeZone
        formatter.dateFormat=pattern
        return formatter.string(from:date)
    }
    private func label(_ text:String,x:CGFloat,y:CGFloat,w:CGFloat,h:CGFloat,font:CGFloat,unit:CGFloat,box:[Double],color:JournalRGB,italic:Bool=false,lines:Int=1,weight:Font.Weight = .semibold,design:Font.Design = .default)->some View {
        let base=Font.system(size:font*unit,weight:weight,design:design)
        return Text(text).font(italic ? base.italic() : base).foregroundStyle(color.color)
            .lineLimit(lines).minimumScaleFactor(0.12)
            .frame(width:max(0,w*unit),height:max(0,h*unit))
            .position(x:(x-box[0])*unit,y:(y-box[1])*unit)
    }
}
