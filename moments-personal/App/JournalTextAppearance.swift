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
                    for line in layout.lines where !line.text.isEmpty {
                        (line.text as NSString).draw(at:line.rect.origin,withAttributes:attributes)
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
