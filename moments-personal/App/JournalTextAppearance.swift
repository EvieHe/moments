import SwiftUI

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
    var activeGlow:Double { glowEnabled == true ? (glowWidth ?? 0)+(glowBlur ?? 0)*2:0 }
    var extent:Double { max(max(activeStroke,activeShadow*2+(shadowEnabled == false ? 0:shadowDistance ?? 0)),activeGlow)+padding }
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
            .padding(style.padding*factor)
            .background {
                if !showArtwork {
                    RoundedRectangle(cornerRadius:style.corner*factor)
                        .fill(background.opacity(style.opacity))
                }
            }
            .padding((style.extent-style.padding)*factor)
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
        .shadow(color:effects.activeShadow>0 ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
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
        .shadow(color:effects.activeShadow>0 ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}
