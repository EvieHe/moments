import SwiftUI
import UIKit

/// A page property, not a selectable canvas object. Legacy pages retain nil.
struct CompositionPaperStyle: Codable, Equatable {
    enum Background: String, CaseIterable, Codable, Identifiable {
        case color = "Color", ocean = "Ocean", forest = "Forest"
        var id: String {rawValue}
        var asset: String? { switch self {case .color:return nil;case .ocean:return "moments-voyage-ocean";case .forest:return "moments-voyage-forest"} }
    }
    enum Ratio: String, CaseIterable, Codable, Identifiable {
        case square = "1:1", portrait = "3:4", post = "4:5", story = "9:16", long = "Long"
        var id:String {rawValue}
        var height:CGFloat {switch self {case .square:return 340;case .portrait,.long:return 340*4/3;case .post:return 425;case .story:return 340*16/9}}
    }
    enum Border: String, CaseIterable, Codable, Identifiable {
        case none = "None", fine = "Fine", dashed = "Dashed", handDrawn = "Hand-drawn", corners = "Corners"
        var id:String {rawValue}
    }
    var presetID: String? = nil
    var background: Background = .color
    var color = JournalRGB(r:0.99,g:0.98,b:0.96)
    var grain: Double = 2
    var ratio: Ratio = .portrait
    var border: Border = .none
    var borderColor = JournalRGB(r:0.48,g:0.35,b:0.25)
    var borderWidth: Double = 0.9
    var borderInset: Double = 0.055
    var sectionTops: [Double] = [0]
    var valid:Bool {
        guard presetID.map({CompositionV3Planner.Preset(rawValue:$0) != nil}) ?? true,
              color.valid,borderColor.valid,grain.isFinite,(0...8).contains(grain),
              borderWidth.isFinite,(0.5...4).contains(borderWidth),borderInset.isFinite,(0.02...0.16).contains(borderInset),
              (1...750).contains(sectionTops.count),sectionTops.allSatisfy({$0.isFinite && $0>=0 && $0+ratio.height<=340_000}),
              zip(sectionTops,sectionTops.dropFirst()).allSatisfy({$1 >= $0+ratio.height-0.01}) else{return false}
        if background == .color || ratio == .portrait {return true}
        // Other notebook ratios support the same single-sheet artwork.
        // Long-section and generated preset constraints remain unchanged.
        return presetID==nil && sectionTops==[0] && JournalPaperRatio(rawValue:ratio.rawValue) != nil
    }
    var reserve:CGRect {
        CGRect(x:0,y:0,width:340,height:max(340,(sectionTops.last ?? 0)+ratio.height))
    }
    func rects() -> [CGRect] {
        if ratio == .long {return [reserve]}
        return sectionTops.map{CGRect(x:0,y:$0,width:340,height:ratio.height)}
    }
    static func rgb(_ hex: UInt32)->JournalRGB {
        .init(r:Double((hex>>16)&255)/255,g:Double((hex>>8)&255)/255,b:Double(hex&255)/255)
    }
    static func preset(_ preset:CompositionV3Planner.Preset,forest:Bool=false)->Self {
        var value=Self();value.presetID=preset.rawValue
        switch preset {
        case .littleThings:value.color=rgb(0xF7F3E8);value.grain=3.5;value.border = .handDrawn;value.borderColor=rgb(0x92704F)
        case .foodDiary:value.color=rgb(0xF1E8D8);value.grain=3
        case .slowDays:value.color=rgb(0xFDFCF9);value.grain=0.7
        case .objectStory:value.color=rgb(0xFFFFFF);value.grain=0.3
        case .moodboard:value.color=rgb(0x49372F);value.grain=5
        case .dayByDay:value.color=rgb(0xFCFAF3);value.grain=2
        case .paperJourney:value.background=forest ? .forest:.ocean;value.color=rgb(forest ? 0x4C5830:0x216A92);value.grain=0
        }
        return value
    }
}

extension PersonalPage {
    var requiresCompositionReader:Bool {
        compositionPaper != nil || items.contains{$0.compositionGenerated == true || $0.compositionTextCurve != nil || $0.decoration?.compositionShape != nil || $0.dailyPlacementEvent != nil}
    }
    func compositionExtent(items replacement:[PersonalLayer]?=nil,reserve:CGRect?=nil,fitted:Bool=false)->CGRect {
        let values=replacement ?? items
        if let fixedBounds {return fixedBounds}
        guard let compositionPaper else {
            return fixedBounds ?? (fitted ? PaperBoardGeometry.fitted(values) : PaperBoardGeometry.extent(values,reserve:reserve))
        }
        let bounds=compositionPaper.reserve.union(reserve ?? .null)
        let occupied=PaperBoardGeometry.occupied(values)
        return occupied.isNull || bounds.contains(occupied) ? bounds:bounds.union(PaperBoardGeometry.fitted(values))
    }
}

/// The same paper is painted in the live canvas, static preview, cover and export.
/// All positions derive from logical coordinates; scrolling never reflows a page.
struct CompositionPaperSurface: View {
    let style:CompositionPaperStyle
    let board:PaperBoardGeometry
    let visibleHeight:CGFloat
    var body:some View {
        ZStack(alignment:.topLeading) {
            style.color.color
            if let name=style.background.asset,let image=UIImage(named:name) {
                ForEach(Array(style.sectionTops.enumerated()),id:\.offset) { _,top in
                    Image(uiImage:image).resizable().interpolation(.high)
                        .aspectRatio(contentMode:.fill)
                        .frame(width:340*board.unit,height:style.ratio.height*board.unit).clipped()
                        .position(x:(170-board.extent.minX)*board.unit,y:(top+style.ratio.height/2-board.extent.minY)*board.unit)
                }
            }
            Canvas { context,size in
                // A bounded deterministic paper grain, anchored to board coordinates.
                if style.grain>0 && style.background == .color {
                    let step=max(3,5*board.unit)
                    let nx=min(85,max(1,Int(ceil(size.width/step))))
                    let ny=min(120,max(1,Int(ceil(size.height/step))))
                    let dx=size.width/CGFloat(nx),dy=size.height/CGFloat(ny)
                    var seed:UInt64=0x2f3784ab12
                    for y in 0..<ny { for x in 0..<nx {
                        seed=seed &* 6364136223846793005 &+ 1
                        let u=CGFloat((seed>>32)&255)/255
                        let v=CGFloat((seed>>40)&255)/255
                        let d=max(0.25,min(1.2,board.unit*0.55))
                        let r=CGRect(x:(CGFloat(x)+u)*dx,y:(CGFloat(y)+v)*dy,width:d,height:d)
                        context.fill(Path(ellipseIn:r),with:.color((seed&1==0 ? Color.black:Color.white).opacity(style.grain*0.008)))
                    }}
                }
                guard style.border != .none else{return}
                for r in style.rects() {
                    let b=CGRect(x:(r.minX-board.extent.minX)*board.unit,y:(r.minY-board.extent.minY)*board.unit,width:r.width*board.unit,height:r.height*board.unit)
                    guard b.intersects(CGRect(origin:.zero,size:size)) else{continue}
                    let inset=340*style.borderInset*board.unit
                    let frame=b.insetBy(dx:inset,dy:inset)
                    guard frame.width>10,frame.height>10 else{continue}
                    let line=max(0.3,style.borderWidth*board.unit)
                    let p=Self.borderPath(frame,style:style.border,unit:board.unit)
                    let dash:[CGFloat]=style.border == .dashed || style.border == .handDrawn ? [max(1,4.2*board.unit),max(1,3.5*board.unit)]:[]
                    context.stroke(p,with:.color(style.borderColor.color),style:StrokeStyle(lineWidth:line,lineCap:.round,lineJoin:.round,dash:dash))
                }
            }
        }.frame(width:board.size.width,height:visibleHeight).clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
    private static func borderPath(_ r:CGRect,style:CompositionPaperStyle.Border,unit:CGFloat)->Path {
        if style == .corners {
            var p=Path();let d=min(r.width,r.height)*0.12
            for (x,y,sx,sy) in [(r.minX,r.minY,1.0,1.0),(r.maxX,r.minY,-1.0,1.0),(r.minX,r.maxY,1.0,-1.0),(r.maxX,r.maxY,-1.0,-1.0)] {
                p.move(to:CGPoint(x:x+sx*d,y:y));p.addLine(to:CGPoint(x:x,y:y));p.addLine(to:CGPoint(x:x,y:y+sy*d))
            };return p
        }
        if style != .handDrawn {return RoundedRectangle(cornerRadius:4*unit).path(in:r)}
        // Deliberately asymmetric rounded hand-drawn contour with a tiny top gap.
        var p=Path();let a=min(14*unit,r.width/8,r.height/8)
        let points=[CGPoint(x:r.midX+r.width*0.27,y:r.minY),CGPoint(x:r.maxX-a,y:r.minY+unit),CGPoint(x:r.maxX,y:r.minY+a),CGPoint(x:r.maxX-unit,y:r.maxY-a),CGPoint(x:r.maxX-a,y:r.maxY),CGPoint(x:r.midX+r.width*0.09,y:r.maxY-unit),CGPoint(x:r.midX-r.width*0.09,y:r.maxY),CGPoint(x:r.minX+a,y:r.maxY-unit),CGPoint(x:r.minX,y:r.maxY-a),CGPoint(x:r.minX+unit,y:r.minY+a),CGPoint(x:r.minX+a,y:r.minY),CGPoint(x:r.midX-r.width*0.27,y:r.minY+unit)]
        p.move(to:points[0]);var phase=0.0
        for (i,pt) in points.dropFirst().enumerated(){let prev=points[i];let dx=pt.x-prev.x,dy=pt.y-prev.y;let count=max(2,min(160,Int(hypot(dx,dy)/max(0.5,7*unit))))
            for j in 1...count {let t=CGFloat(j)/CGFloat(count);phase+=0.61;let noise=sin(phase)*0.9*unit+sin(phase*0.43)*1.25*unit
                p.addLine(to:CGPoint(x:prev.x+dx*t+(abs(dy)>abs(dx) ? noise:0),y:prev.y+dy*t+(abs(dx)>=abs(dy) ? noise:0)))
            }
        };return p
    }
}

/// Native editable vector shapes, extending the existing decoration renderer.
enum CompositionDecorShape: String,Codable,Equatable {case bow, heart, serpent, looseRule, button}
extension CompositionDecorShape {
    func path(_ box:CGRect,nodes:[LayerPoint]?,bend:Double)->Path {
        func pt(_ x:Double,_ y:Double)->CGPoint{CGPoint(x:box.minX+x*box.width,y:box.minY+y*box.height)}
        var p=Path()
        switch self {
        case .bow:
            p.move(to:pt(0.49,0.46));p.addQuadCurve(to:pt(0.09,0.14),control:pt(0.10,-0.03));p.addCurve(to:pt(0.49,0.46),control1:pt(-0.02,0.42),control2:pt(0.29,0.72))
            p.addQuadCurve(to:pt(0.92,0.12),control:pt(0.84,-0.03));p.addCurve(to:pt(0.49,0.46),control1:pt(1.06,0.39),control2:pt(0.72,0.70));p.move(to:pt(0.48,0.48));p.addQuadCurve(to:pt(0.17,0.96),control:pt(0.43,0.73));p.move(to:pt(0.52,0.49));p.addQuadCurve(to:pt(0.85,0.91),control:pt(0.67,0.75))
        case .heart:
            p.move(to:pt(0.51,0.89));p.addCurve(to:pt(0.11,0.25),control1:pt(0.30,0.70),control2:pt(-0.04,0.43));p.addQuadCurve(to:pt(0.49,0.30),control:pt(0.31,-0.04));p.addQuadCurve(to:pt(0.92,0.16),control:pt(0.78,-0.02));p.addCurve(to:pt(0.51,0.89),control1:pt(1.10,0.40),control2:pt(0.77,0.71));p.closeSubpath()
        case .serpent:
            let values=nodes ?? [LayerPoint(x:0.5,y:0),LayerPoint(x:0.84,y:0.25),LayerPoint(x:0.16,y:0.50),LayerPoint(x:0.84,y:0.75),LayerPoint(x:0.5,y:1)]
            guard let first=values.first else{return p};p.move(to:pt(first.x,first.y))
            for (a,b) in zip(values,values.dropFirst()) {let d=b.y-a.y;p.addCurve(to:pt(b.x,b.y),control1:pt(a.x,a.y+d*0.45),control2:pt(b.x,b.y-d*0.45))}
        case .looseRule:
            p.move(to:pt(0,0.60));p.addCurve(to:pt(1,0.34),control1:pt(0.25,0.06),control2:pt(0.60,0.69))
        case .button:
            p.addEllipse(in:box);p.addEllipse(in:box.insetBy(dx:box.width*0.14,dy:box.height*0.14))
            for x in [0.40,0.60] {for y in [0.40,0.60] {let c=pt(x,y);let d=box.width*0.09;p.addEllipse(in:CGRect(x:c.x-d/2,y:c.y-d/2,width:d,height:d))}}
        };return p
    }
}

/// Per-character placement along a smooth arc for the fixed Latin phrases.
/// A normal multiline/complex-script note falls back to native text shaping.
struct CompositionArcTextArt:View {
    let layer:PersonalLayer
    let unit:CGFloat
    var rendersBackground=true
    var body:some View {
        let content=layer.content ?? ""
        if content.contains("\n") || content.unicodeScalars.contains(where:{$0.value>=0x0590 && $0.value<=0x08ff}) {
            JournalCompactTextArt(layer:layer,unit:unit,rendersBackground:rendersBackground)
        } else {
            Canvas { context,size in
                let chars=content.map(String.init)
                guard !chars.isEmpty else{return}
                let desired=layer.noteSize*layer.displayScale*unit
                let font=JournalTextMetrics.font(size:desired,typeface:layer.typeface ?? .system,bold:layer.bold==true,italic:layer.italic==true,postScriptName:layer.fontPostScriptName)
                let widths=chars.map{($0 as NSString).size(withAttributes:[.font:font]).width}
                let total=widths.reduce(0,+)
                guard total>0 else{return}
                let factor=min(1,size.width*0.94/total)
                let lineWidth=total*factor
                let bend=CGFloat(layer.compositionTextCurve ?? 0)
                let amplitude=min(size.height*0.28,lineWidth*0.21)*bend
                var cursor=(size.width-lineWidth)/2
                for (i,ch) in chars.enumerated() {
                    let w=widths[i]*factor;let x=cursor+w/2;cursor+=w
                    let t=(x-size.width/2)/max(1,lineWidth/2)
                    let y=size.height/2-amplitude*(1-t*t)
                    let slope=4*amplitude*t/max(1,lineWidth)
                    var local=context;local.translateBy(x:x,y:y);local.rotate(by:.radians(atan(Double(slope))))
                    let glyph=Text(ch)
                        .font(Font(font.withSize(font.pointSize*factor)))
                        .foregroundColor(layer.noteColor)
                        .underline(layer.underlined == true)
                        .strikethrough(layer.struckThrough == true)
                    local.draw(glyph,at:.zero,anchor:.center)
                }
            }.accessibilityLabel(content)
        }
    }
}
