import SwiftUI
import UIKit

struct JournalTextAppearance:Codable,Equatable {
    var stroke:Double=0
    var strokeColor:JournalRGB?=nil
    var shadow:Double=0
    var corner:Double=0
    var padding:Double=0
    var opacity:Double=1
    // Optional fields preserve legacy Codable manifests.
    var glyphOpacity:Double?=nil
    var strokeOpacity:Double?=nil
    var strokeEnabled:Bool?=nil
    var shadowColor:JournalRGB?=nil
    var shadowOpacity:Double?=nil
    var shadowDistance:Double?=nil
    var shadowAngle:Double?=nil
    var shadowEnabled:Bool?=nil
    var glowColor:JournalRGB?=nil
    var glowOpacity:Double?=nil
    var glowWidth:Double?=nil
    var glowBlur:Double?=nil
    var glowEnabled:Bool?=nil
    var backgroundEnabled:Bool?=nil
    var valid:Bool {
        stroke.isFinite && (0...3).contains(stroke) && (strokeColor?.valid ?? true) &&
        shadow.isFinite && (0...8).contains(shadow) &&
        corner.isFinite && (0...24).contains(corner) &&
        padding.isFinite && (0...16).contains(padding) &&
        opacity.isFinite && (0...1).contains(opacity) &&
        [glyphOpacity,strokeOpacity,shadowOpacity,glowOpacity].allSatisfy { $0.map { $0.isFinite && (0...1).contains($0) } ?? true } &&
        [shadowDistance,glowWidth,glowBlur].allSatisfy { $0.map { $0.isFinite && (0...24).contains($0) } ?? true } &&
        (shadowAngle.map { $0.isFinite && (0...360).contains($0) } ?? true) &&
        (shadowColor?.valid ?? true) && (glowColor?.valid ?? true)
    }
    var nonNeutral:Self?{self == .init() ? nil:self}
    var activeStroke:Double { strokeEnabled == false ? 0:stroke }
    var activeShadow:Double { shadowEnabled == false ? 0:shadow }
    var hasShadow:Bool { shadowEnabled ?? (shadow>0) }
    var activeGlow:Double { glowEnabled == true ? (glowWidth ?? 0)+(glowBlur ?? 0)*2:0 }
    var extent:Double { max(max(activeStroke,hasShadow ? activeShadow*2+(shadowDistance ?? 0):0),activeGlow)+(backgroundEnabled == false ? 0:padding) }
    var shadowOffset:CGSize {
        let radians=(shadowAngle ?? 90)*Double.pi/180
        let distance=shadowDistance ?? shadow/2
        return CGSize(width:cos(radians)*distance,height:sin(radians)*distance)
    }
}

extension PersonalLayer {
    var textEffects:JournalTextAppearance {textAppearance ?? .init()}
    mutating func changeTextEffects(_ change:(inout JournalTextAppearance)->Void) {
        guard isText else{return}
        var value=textEffects;change(&value)
        if value.valid {textAppearance=value.nonNeutral}
    }
}

/// All displayed typography shares the same background and geometric margins.
/// Editing keeps the original text field and its insertion cursor.
struct JournalTextBackground:ViewModifier {
    let layer:PersonalLayer
    let unit:CGFloat
    var showArtwork=false
    var grade:ArtStudioColorGrade?=nil
    func body(content:Content)->some View {
        let style=layer.textEffects
        let factor=unit*layer.displayScale
        let color=style.backgroundEnabled == false ? Color.clear:layer.textBackground?.color ?? .clear
        let background=grade?.transformedColor(color) ?? color
        content
            .padding((style.backgroundEnabled == false ? 0:style.padding)*factor)
            .background {
                if !showArtwork {
                    RoundedRectangle(cornerRadius:style.corner*factor)
                        .fill(background.opacity(style.opacity))
                }
            }
            .padding((style.extent-(style.backgroundEnabled == false ? 0:style.padding))*factor)
    }
}
struct JournalStyledText:View {
    let layer:PersonalLayer
    let unit:CGFloat
    private var factor:CGFloat {unit*layer.displayScale}
    private var effects:JournalTextAppearance {layer.textEffects}
    private func glyph(_ color:Color)->some View {
        Text(layer.content ?? "")
            .underline(layer.underlined == true)
            .strikethrough(layer.struckThrough == true)
            .tracking((layer.letterSpacing ?? 0)*factor)
            .font(layer.noteFont(size:layer.noteSize*factor))
            .foregroundStyle(color)
            .lineSpacing((layer.lineSpacing ?? 0)*factor)
            .multilineTextAlignment(layer.noteTextAlignment)
            .fixedSize(horizontal:layer.explicitTextLines == true,vertical:true)
            .frame(maxWidth:.infinity,alignment:layer.noteTextAlignment == .leading ? .leading:layer.noteTextAlignment == .trailing ? .trailing:.center)
    }
    var body:some View {
        ZStack {
            if effects.activeStroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph((effects.strokeColor?.color ?? .white).opacity(effects.strokeOpacity ?? 1))
                        .offset(x:cos(angle)*effects.activeStroke*factor,y:sin(angle)*effects.activeStroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer.noteColor.opacity(effects.glyphOpacity ?? 1))
        }
        .shadow(color:effects.activeGlow>0 ? (effects.glowColor?.color ?? .white).opacity(effects.glowOpacity ?? 0.6):.clear,radius:effects.activeGlow*factor/2)
        .shadow(color:effects.hasShadow ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
        .background(layer.highlight?.color.opacity(0.35) ?? .clear)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}

struct JournalSpecialStyledText:View {
    let layer:PersonalLayer
    let unit:CGFloat
    private var factor:CGFloat {unit*layer.displayScale}
    private var effects:JournalTextAppearance {layer.textEffects}
    @ViewBuilder private func glyph(_ value:PersonalLayer)->some View {
        if value.compositionTextCurve != nil {
            CompositionArcTextArt(layer:value,unit:unit)
        } else {
            JournalCompactTextArt(layer:value,unit:unit)
        }
    }
    private var outline:PersonalLayer {
        var next=layer
        next.customInk=effects.strokeColor ?? JournalRGB(r:1,g:1,b:1)
        return next
    }
    var body:some View {
        ZStack {
            if effects.activeStroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph(outline).opacity(effects.strokeOpacity ?? 1)
                        .offset(x:CGFloat(Foundation.cos(angle))*effects.activeStroke*factor,
                                y:CGFloat(Foundation.sin(angle))*effects.activeStroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer).opacity(effects.glyphOpacity ?? 1)
        }
        .shadow(color:effects.activeGlow>0 ? (effects.glowColor?.color ?? .white).opacity(effects.glowOpacity ?? 0.6):.clear,radius:effects.activeGlow*factor/2)
        .shadow(color:effects.hasShadow ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}


/// Explicit-line text shares its measured glyph layout with the object's bounds.
/// Effects are composed locally, before the common non-destructive text mask.
struct JournalExplicitTextArt:View {
    let layer:PersonalLayer
    let unit:CGFloat
    var body:some View {
        let factor=unit*layer.displayScale
        let effects=layer.textEffects
        let layout=JournalTextMetrics.explicitLayout(layer)
        Canvas { context,_ in
            context.withCGContext { cg in
                cg.saveGState()
                cg.scaleBy(x:factor,y:factor)
                cg.translateBy(x:effects.extent,y:effects.extent)
                UIGraphicsPushContext(cg)
                defer { UIGraphicsPopContext();cg.restoreGState() }
                if effects.backgroundEnabled != false,let color=layer.textBackground {
                    // Fill the union once, not one translucent box per line.
                    let path=CGMutablePath()
                    for line in layout.lines where !line.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                        let r=line.rect.insetBy(dx:-effects.padding,dy:-effects.padding)
                        let radius=min(effects.corner,min(r.width,r.height)/2)
                        path.addRoundedRect(in:r,cornerWidth:radius,cornerHeight:radius)
                    }
                    cg.addPath(path)
                    cg.setFillColor(UIColor(color.color).withAlphaComponent(effects.opacity).cgColor)
                    cg.fillPath()
                }
                if let highlight=layer.highlight {
                    cg.setFillColor(UIColor(highlight.color).withAlphaComponent(0.35).cgColor)
                    for line in layout.lines where !line.text.isEmpty {cg.fill(line.rect)}
                }
                let base:[NSAttributedString.Key:Any]=[
                    .font:layout.font,.kern:layer.letterSpacing ?? 0,
                    .underlineStyle:layer.underlined == true ? NSUnderlineStyle.single.rawValue:0,
                    .strikethroughStyle:layer.struckThrough == true ? NSUnderlineStyle.single.rawValue:0
                ]
                func draw(_ color:UIColor,stroke:UIColor?=nil,width:Double=0) {
                    var attributes=base
                    attributes[.foregroundColor]=color
                    if let stroke,width>0 {
                        attributes[.strokeColor]=stroke
                        attributes[.strokeWidth] = -100*width/max(1,Double(layout.font.pointSize))
                    }
                    for run in layout.runs where !run.text.isEmpty {
                        if run.rotated {
                            cg.saveGState()
                            cg.translateBy(x:run.rect.maxX,y:run.rect.minY)
                            cg.rotate(by:.pi/2)
                            (run.text as NSString).draw(at:.zero,withAttributes:attributes)
                            cg.restoreGState()
                        } else {
                            (run.text as NSString).draw(at:run.rect.origin,withAttributes:attributes)
                        }
                    }
                }
                let ink=UIColor(layer.noteColor).withAlphaComponent(effects.glyphOpacity ?? 1)
                let outline=UIColor(effects.strokeColor?.color ?? .white).withAlphaComponent(effects.strokeOpacity ?? 1)
                if effects.activeGlow>0 {
                    let color=UIColor(effects.glowColor?.color ?? .white).withAlphaComponent(effects.glowOpacity ?? 0.6)
                    cg.saveGState()
                    cg.setShadow(offset:.zero,blur:effects.glowBlur ?? 3,color:color.cgColor)
                    draw(.clear,stroke:color,width:effects.glowWidth ?? 2)
                    cg.restoreGState()
                }
                if effects.hasShadow {
                    let color=UIColor(effects.shadowColor?.color ?? .black).withAlphaComponent(effects.shadowOpacity ?? 0.28)
                    cg.saveGState()
                    cg.setShadow(offset:effects.shadowOffset,blur:effects.activeShadow/2,color:color.cgColor)
                    cg.beginTransparencyLayer(auxiliaryInfo:nil)
                    draw(ink,stroke:outline,width:effects.activeStroke)
                    cg.endTransparencyLayer()
                    cg.restoreGState()
                } else {
                    draw(ink,stroke:outline,width:effects.activeStroke)
                }
            }
        }
        .frame(width:(layout.size.width+effects.extent*2)*factor,height:(layout.size.height+effects.extent*2)*factor)
        .accessibilityLabel(layer.content ?? "")
    }
}


/// One non-destructive brush command in the element's unscaled, unrotated
/// center-relative logical coordinate system. It is a value, not shared art.
struct JournalTextMaskStroke:Codable,Equatable {
    var points:[LayerPoint]
    var radius:Double
    var hardness:Double
    var restore:Bool
    static let maxPoints=2048
    static let maxStrokes=256
    var valid:Bool {
        !points.isEmpty && points.count<=Self.maxPoints &&
        radius.isFinite && (0.1...500).contains(radius) &&
        hardness.isFinite && (0...1).contains(hardness) &&
        points.allSatisfy { $0.x.isFinite && $0.y.isFinite && abs($0.x)<=20_000 && abs($0.y)<=20_000 }
    }
    mutating func append(_ point:LayerPoint) {
        if let last=points.last,hypot(last.x-point.x,last.y-point.y)<max(0.1,radius*0.12) {return}
        if points.count>=Self.maxPoints {
            points=points.enumerated().compactMap { $0.offset.isMultiple(of:2) ? $0.element:nil }
        }
        points.append(point)
    }
}

struct JournalTextAlphaMask:View {
    let strokes:[JournalTextMaskStroke]
    let factor:CGFloat
    var body:some View {
        Canvas { context,size in
            context.drawLayer { canvas in
                canvas.fill(Path(CGRect(origin:.zero,size:size)),with:.color(.white))
                for stroke in strokes where stroke.valid {
                    canvas.blendMode=stroke.restore ? .normal:.destinationOut
                    let radius=stroke.radius*factor
                    func screen(_ point:LayerPoint)->CGPoint {
                        CGPoint(x:size.width/2+point.x*factor,y:size.height/2+point.y*factor)
                    }
                    let points=stroke.points.map(screen)
                    guard let first=points.first else{continue}
                    if stroke.hardness>=0.999 {
                        var path=Path()
                        path.move(to:first)
                        for point in points.dropFirst() {path.addLine(to:point)}
                        canvas.stroke(path,with:.color(.white),style:StrokeStyle(lineWidth:radius*2,lineCap:.round,lineJoin:.round))
                        canvas.fill(Path(ellipseIn:CGRect(x:first.x-radius,y:first.y-radius,width:radius*2,height:radius*2)),with:.color(.white))
                    } else {
                        func dab(_ point:CGPoint) {
                            let gradient=Gradient(stops:[.init(color:.white,location:0),
                                .init(color:.white,location:stroke.hardness),
                                .init(color:.clear,location:1)])
                            canvas.fill(Path(ellipseIn:CGRect(x:point.x-radius,y:point.y-radius,width:radius*2,height:radius*2)),
                                with:.radialGradient(gradient,center:point,startRadius:0,endRadius:radius))
                        }
                        dab(first)
                        for index in 1..<points.count {
                            let from=points[index-1],to=points[index]
                            let distance=hypot(to.x-from.x,to.y-from.y)
                            let count=max(1,min(1024,Int(ceil(distance/max(0.5,radius*0.22)))))
                            for step in 1...count {
                                let t=CGFloat(step)/CGFloat(count)
                                dab(CGPoint(x:from.x+(to.x-from.x)*t,y:from.y+(to.y-from.y)*t))
                            }
                        }
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct JournalTextMaskModifier:ViewModifier {
    let layer:PersonalLayer
    let unit:CGFloat
    @ViewBuilder func body(content:Content)->some View {
        if let strokes=layer.textMask,!strokes.isEmpty {
            content.mask(JournalTextAlphaMask(strokes:strokes,factor:unit*layer.displayScale))
        } else {content}
    }
}

/// Interactive brush overlay lives above the entire paper but only sends
/// local alpha operations for the specified immutable target.
struct JournalTextEraseSurface:View {
    let target:PersonalLayer
    let center:CGPoint
    let unit:CGFloat
    let diameter:Double
    let hardness:Double
    let restore:Bool
    let canDraw:()->Bool
    let preview:(PersonalLayer)->Void
    let finish:()->Void
    let cancel:()->Void
    let limit:()->Void
    @State private var active:JournalTextMaskStroke?
    @State private var baseline:PersonalLayer?
    @State private var cursor:CGPoint?
    @GestureState private var tracking=false

    private func local(_ point:CGPoint)->LayerPoint {
        let factor=max(0.001,unit*target.displayScale)
        let angle=target.angle*Double.pi/180
        let x=(point.x-center.x)/factor,y=(point.y-center.y)/factor
        return LayerPoint(x:x*cos(angle)+y*sin(angle),y:-x*sin(angle)+y*cos(angle))
    }
    private func clear() {active=nil;baseline=nil;cursor=nil}
    var body:some View {
        Rectangle().fill(.clear).contentShape(Rectangle())
            .overlay {
                if let cursor {
                    Circle().strokeBorder(.white,lineWidth:1.5)
                        .overlay {Circle().strokeBorder(.black.opacity(0.5),lineWidth:0.5).padding(2)}
                        .frame(width:diameter,height:diameter).position(cursor).allowsHitTesting(false)
                }
            }
            .highPriorityGesture(DragGesture(minimumDistance:0,coordinateSpace:.local)
                .updating($tracking){_,state,transaction in state=true;transaction.animation=nil}
                .onChanged { value in
                    guard canDraw() else {if active != nil {cancel();clear()};return}
                    if baseline==nil {
                        guard (target.textMask?.count ?? 0)<JournalTextMaskStroke.maxStrokes else {return}
                        baseline=target
                        active=JournalTextMaskStroke(points:[],radius:max(0.1,min(500,diameter/(2*max(0.001,unit*target.displayScale)))),hardness:hardness,restore:restore)
                    }
                    guard let baseline,var stroke=active else{return}
                    stroke.append(local(value.location));active=stroke;cursor=value.location
                    var next=baseline;next.textMask=(baseline.textMask ?? [])+[stroke]
                    preview(next)
                }.onEnded { _ in
                    if active != nil {
                        if canDraw(){finish()}else{cancel()}
                    } else if (target.textMask?.count ?? 0)>=JournalTextMaskStroke.maxStrokes {limit()}
                    clear()
                })
            .onChange(of:tracking){was,now in
                if was && !now {
                    Task { @MainActor in
                        await Task.yield()
                        if !tracking && active != nil {cancel();clear()}
                    }
                }
            }
            .onDisappear {if active != nil {cancel();clear()}}
            .accessibilityLabel("Text eraser canvas")
    }
}
