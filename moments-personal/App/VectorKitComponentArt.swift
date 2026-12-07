import SwiftUI

/// Source-coordinate art rebuilt from V1 SVG outlines, with live native text
/// and component fields. The original outlined lettering remains untouched.
struct VectorKitComponentArt: View {
    let value: JournalDecoration

    var body: some View {
        GeometryReader { geo in
            if let spec=value.kitComponentSpec, let id=value.kitAssetID,
               let box=VectorKitBundle.asset(id)?.viewBox,box.count==4 {
                let unit=min(geo.size.width/box[2],geo.size.height/box[3])
                let size=CGSize(width:box[2]*unit,height:box[3]*unit)
                let transform=CGAffineTransform(a:unit,b:0,c:0,d:unit,tx:-box[0]*unit,ty:-box[1]*unit)
                ZStack(alignment:.topLeading) {
                    Canvas { context,_ in
                        drawShape(context:context,spec:spec,transform:transform,unit:unit)
                    }
                    componentText(spec:spec,unit:unit,box:box)
                }.frame(width:size.width,height:size.height)
                    .position(x:geo.size.width/2,y:geo.size.height/2)
            }
        }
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
            p.addLines([CGPoint(x:258,y:98),CGPoint(x:83,y:98),CGPoint(x:54,y:113),CGPoint(x:59,y:98),CGPoint(x:41,y:98)])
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
            paint(rect(23,24,254,71,12),stroke:spec.outline)
        case .rounded: paint(rect(15,12,270,96,18),fill:bg,stroke:spec.outline)
        case .seal:
            paint(ellipse(96,6,108,108),fill:bg)
            paint(ellipse(103,13,94,94),stroke:spec.outline)
        case .dateTicket:
            var p=Path();p.move(to:CGPoint(x:19,y:17));p.addLine(to:CGPoint(x:281,y:17));p.addLine(to:CGPoint(x:281,y:37));p.addQuadCurve(to:CGPoint(x:281,y:83),control:CGPoint(x:254,y:60))
            p.addLines([CGPoint(x:281,y:83),CGPoint(x:281,y:103),CGPoint(x:19,y:103),CGPoint(x:19,y:83)])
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
        case .dateLine: break
        }
    }

    @ViewBuilder private func componentText(spec:KitComponentSpec,unit:CGFloat,box:[Double])->some View {
        let text=value.kitText ?? ""
        switch spec.family {
        case .palette: EmptyView()
        case .calendar:
            let date=PersonalDay.date(text)
            let month=date?.formatted(.dateTime.month(.abbreviated).locale(PersonalDay.displayLocale)).uppercased() ?? ""
            let number=String(text.suffix(2))
            let weekday=date?.formatted(.dateTime.weekday(.abbreviated).locale(PersonalDay.displayLocale)).uppercased() ?? ""
            label(month,x:150,y:23,w:112,h:24,font:20,unit:unit,box:box,color:KitComponentSpec.rgb(0xffffff))
            label(number,x:150,y:70,w:105,h:49,font:49,unit:unit,box:box,color:value.color)
            label(weekday,x:150,y:102,w:100,h:16,font:13,unit:unit,box:box,color:value.color)
        case .dateTicket:
            label("DATE",x:150,y:42,w:208,h:35,font:27,unit:unit,box:box,color:value.color)
            label(text,x:150,y:84,w:230,h:26,font:24,unit:unit,box:box,color:value.color)
        case .dateLine:
            label(text,x:box[0]+box[2]/2,y:box[1]+box[3]/2,w:box[2],h:box[3],font:30,unit:unit,box:box,color:value.color)
        case .seal: label(text,x:150,y:60,w:86,h:75,font:62,unit:unit,box:box,color:value.color)
        case .tag: label(text,x:176,y:60,w:166,h:60,font:32,unit:unit,box:box,color:value.color)
        case .brackets: label(text,x:150,y:60,w:126,h:65,font:30,unit:unit,box:box,color:value.color)
        case .bubble: label(text,x:150,y:57,w:226,h:64,font:43,unit:unit,box:box,color:value.color)
        case .smallEllipse: label(text,x:150,y:60,w:224,h:68,font:42,unit:unit,box:box,color:value.color,italic:true)
        default: label(text,x:150,y:60,w:min(238,box[2]-12),h:min(68,box[3]-12),font:44,unit:unit,box:box,color:value.color)
        }
    }
    private func label(_ text:String,x:CGFloat,y:CGFloat,w:CGFloat,h:CGFloat,font:CGFloat,unit:CGFloat,box:[Double],color:JournalRGB,italic:Bool=false)->some View {
        let base=Font.system(size:font*unit,weight:.semibold)
        return Text(text).font(italic ? base.italic() : base).foregroundStyle(color.color)
            .lineLimit(1).minimumScaleFactor(0.12)
            .frame(width:max(0,w*unit),height:max(0,h*unit))
            .position(x:(x-box[0])*unit,y:(y-box[1])*unit)
    }
}
