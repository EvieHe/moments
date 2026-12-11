import SwiftUI

struct JournalTextAppearance:Codable,Equatable {
    var stroke:Double=0
    var strokeColor:JournalRGB?=nil
    var shadow:Double=0
    var corner:Double=0
    var padding:Double=0
    var opacity:Double=1
    var valid:Bool {
        stroke.isFinite && (0...3).contains(stroke) && (strokeColor?.valid ?? true) &&
        shadow.isFinite && (0...8).contains(shadow) &&
        corner.isFinite && (0...24).contains(corner) &&
        padding.isFinite && (0...16).contains(padding) &&
        opacity.isFinite && (0...1).contains(opacity)
    }
    var nonNeutral:Self?{self == .init() ? nil:self}
    var extent:Double {max(stroke,shadow*2)+padding}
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
        let color=layer.textBackground?.color ?? .clear
        let background=grade?.transformedColor(color) ?? color
        content
            .padding(style.padding*factor)
            .background {
                if !showArtwork {
                    RoundedRectangle(cornerRadius:style.corner*factor)
                        .fill(background.opacity(style.opacity))
                }
            }
            .padding(max(style.stroke,style.shadow*2)*factor)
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
            .tracking((layer.letterSpacing ?? 0)*factor)
            .font(layer.noteFont(size:layer.noteSize*factor))
            .foregroundStyle(color)
            .lineSpacing((layer.lineSpacing ?? 0)*factor)
            .multilineTextAlignment(layer.noteTextAlignment)
            .fixedSize(horizontal:false,vertical:true)
            .frame(maxWidth:.infinity,alignment:layer.noteTextAlignment == .leading ? .leading:layer.noteTextAlignment == .trailing ? .trailing:.center)
    }
    var body:some View {
        ZStack {
            if effects.stroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph(effects.strokeColor?.color ?? .white)
                        .offset(x:cos(angle)*effects.stroke*factor,y:sin(angle)*effects.stroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer.noteColor)
        }
        .shadow(color:effects.shadow>0 ? .black.opacity(0.28):.clear,radius:effects.shadow*factor/2,y:effects.shadow*factor/2)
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
            if effects.stroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph(outline)
                        .offset(x:CGFloat(Foundation.cos(angle))*effects.stroke*factor,
                                y:CGFloat(Foundation.sin(angle))*effects.stroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer)
        }
        .shadow(color:effects.shadow>0 ? .black.opacity(0.28):.clear,radius:effects.shadow*factor/2,y:effects.shadow*factor/2)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}
