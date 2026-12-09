import SwiftUI

/// A page-level route, independent from selected-object Layout.
struct PageLayoutPanel:View {
    let ratio:JournalPaperRatio?
    let composition:Bool
    let ink:Color
    let setRatio:(JournalPaperRatio?)->Void
    let auto:()->Void
    let compose:()->Void
    let paper:()->Void
    let template:(String)->Void
    let photos:()->Void
    @State private var category="Ratio"
    private let categories=["Ratio","Auto","Template","Photo"]
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:3) {
                ForEach(categories,id:\.self) {name in
                    Button {category=name} label:{
                        Text(MomentL10n.text(name)).font(.caption.weight(category==name ? .semibold:.regular))
                            .frame(maxWidth:.infinity,minHeight:44)
                            .background(ink.opacity(category==name ? 0.13:0.03),in:Capsule())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("layout-category-"+name)
                        .accessibilityAddTraits(category==name ? .isSelected:[])
                }
            }
            switch category {
            case "Ratio":
                if composition {
                    choice("Page appearance",selected:false,action:paper)
                        .accessibilityIdentifier("compose-page-appearance")
                } else {
                HStack(spacing:5) {
                    ForEach(JournalPaperRatio.allCases,id:\.self) {value in
                        choice(value.rawValue,selected:ratio==value) {setRatio(value)}
                    }
                    choice("Free",selected:ratio==nil){setRatio(nil)}
                }
                }
            case "Auto":
                choice("Auto layout",selected:false,action:auto)
                    .accessibilityIdentifier("layout-open-auto")
            case "Template":
                ScrollView(.horizontal) {
                    HStack(spacing:5) {
                        choice("Compose current page",selected:false,action:compose)
                            .accessibilityIdentifier("compose-current-page")
                        ForEach(JournalTemplateComposition.choices.indices,id:\.self) {i in
                            let value=JournalTemplateComposition.choices[i]
                            choice(value.1,selected:false){template(value.0)}
                                .accessibilityIdentifier("choose-vector-template-"+value.0)
                        }
                    }
                }.scrollIndicators(.hidden)
            default:
                choice("Photo layouts",selected:false,action:photos)
                    .accessibilityIdentifier("layout-open-photo")
            }
        }.foregroundStyle(ink)
    }
    private func choice(_ title:String,selected:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {
            Text(MomentL10n.text(title)).font(.caption.weight(.medium))
                .padding(.horizontal,10).frame(minHeight:44)
                .background(ink.opacity(selected ? 0.16:0.055),in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
}
