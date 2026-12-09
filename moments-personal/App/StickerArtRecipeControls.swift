import SwiftUI

/// Shared, local-only recipe controls for detail, library and canvas/template review.
@MainActor
struct StickerArtRecipeControls: View {
    let recipe:StickerArtRecipe?
    let ink:Color
    let prefix:String
    let allowsRestore:Bool
    let disabled:Bool
    let change:(StickerArtRecipe?)->Void
    @State private var adjust=false

    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text(MomentL10n.text("Art style")).font(.caption.weight(.medium))
                Spacer()
                Button {choose(.colorOnly)} label:{
                    Text(MomentL10n.text("Color only")).font(.caption.weight(.medium))
                        .padding(.horizontal,12).frame(minHeight:44)
                        .background(ink.opacity(recipe?.style == .colorOnly ? 0.16:0.05),in:Capsule())
                }.buttonStyle(.plain)
                    .accessibilityIdentifier(prefix+"Color only")
                    .accessibilityAddTraits(recipe?.style == .colorOnly ? .isSelected:[])
            }
            ScrollView(.horizontal) {
                HStack(spacing:5) {
                    if allowsRestore {chip("Original",selected:recipe==nil){emit(nil)}}
                    ForEach(StickerArtStyle.drawingCases,id:\.self) {style in
                        chip(style.rawValue,selected:recipe?.style==style){choose(style)}
                    }
                }
            }.scrollIndicators(.hidden)
            if recipe != nil {
                Text(MomentL10n.text("Color tone")).font(.caption.weight(.medium))
                ScrollView(.horizontal) {
                    HStack(spacing:5) {
                        ForEach(tones,id:\.self) {tone in
                            chip(tone.rawValue,selected:recipe?.tone==tone) {
                                guard var next=recipe else{return}
                                next.tone=tone;emit(next)
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
                HStack {
                    Button {adjust.toggle()} label:{
                        Label(MomentL10n.text("Adjust color"),systemImage:adjust ? "chevron.up":"slider.horizontal.3")
                            .font(.caption.weight(.medium)).frame(minHeight:32)
                    }.buttonStyle(.plain).accessibilityIdentifier(prefix+"adjust-color")
                    Spacer()
                    if recipe?.customGrade != nil {
                        Button(MomentL10n.text("Reset adjustments")) {
                            guard var next=recipe else{return}
                            next.customGrade=nil;emit(next)
                        }.font(.caption).accessibilityIdentifier(prefix+"reset-color")
                    }
                }
                if adjust {
                    ScrollView {
                        VStack(spacing:8) {
                            slider("Brightness",\.brightness)
                            slider("Contrast",\.contrast)
                            slider("Saturation",\.saturation)
                            slider("Temperature",\.temperature)
                            slider("Tint",\.tint)
                            slider("Fade",\.fade,range:0...100)
                        }
                    }.frame(maxHeight:152)
                }
            }
        }.foregroundStyle(ink).disabled(disabled)
    }

    private var tones:[StickerArtTone] {
        guard let recipe,!StickerArtStyle.legacyCases.contains(recipe.style) else{return StickerArtTone.allCases}
        return [.natural]+StickerArtTone.allCases.filter{$0 != .natural}
    }
    private func emit(_ next:StickerArtRecipe?) {
        guard next != recipe else {return}
        change(next)
    }
    private func choose(_ style:StickerArtStyle) {
        var next=recipe ?? StickerArtRecipe()
        if next.style != style {
            if style == .colorOnly || (style.medium != nil && next.style.medium == nil) {
                next.tone = .natural;next.customGrade=nil
            }
            next.style=style
        }
        emit(next)
    }
    private func chip(_ title:String,selected:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {
            Text(MomentL10n.text(title)).font(.system(size:11,weight:.medium))
                .multilineTextAlignment(.center).frame(width:76,height:44)
                .background(ink.opacity(selected ? 0.15:0.035),in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain)
            .accessibilityIdentifier(prefix+title)
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
    private func slider(_ label:String,_ key:WritableKeyPath<ArtStudioColorGrade,Int>,range:ClosedRange<Double> = -100...100)->some View {
        let value=(recipe?.customGrade ?? .init())[keyPath:key]
        return HStack(spacing:8) {
            Text(MomentL10n.text(label)).font(.caption2).frame(width:74,alignment:.leading)
            Slider(value:Binding(get:{Double((recipe?.customGrade ?? .init())[keyPath:key])},set:{v in
                guard var next=recipe else{return}
                var grade=next.customGrade ?? .init()
                grade[keyPath:key]=Int(v.rounded())
                next.customGrade=grade.isNeutral ? nil:grade
                emit(next)
            }),in:range,step:1).tint(ink)
                .accessibilityLabel(MomentL10n.text(label))
                .accessibilityIdentifier(prefix+"grade-"+label)
            Text("\(value)").font(.caption2.monospacedDigit()).frame(width:30,alignment:.trailing)
        }
    }
}
