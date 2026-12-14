import SwiftUI

/// Local display settings affect collection and daily tiles, not saved pages.
enum StickerListBackdrop:String,CaseIterable,Codable,Identifiable {
    case clear="None", cream="Cream", sage="Sage", gray="Gray"
    var id:String {rawValue}
    var color:Color {
        switch self {
        case .clear:.clear
        case .cream:Color(red:0.95,green:0.92,blue:0.86)
        case .sage:Color(red:0.86,green:0.90,blue:0.85)
        case .gray:Color(red:0.89,green:0.89,blue:0.88)
        }
    }
}

/// Collection surfaces resolve the current display digest, unlike immutable
/// journal placement snapshots.
@MainActor
struct CollectionStickerArtwork: View {
    @ObservedObject var store:PersonalStore
    let id:String
    let tier:JournalPreviewTier
    var widthScale:Double=0.35
    var trim:TemplateStickerTrim?=nil
    @AppStorage("moments.sticker.list.edge") private var edgeWidth=2.2
    @AppStorage("moments.sticker.list.shadow") private var shadow=true
    @AppStorage("moments.sticker.list.backdrop") private var backdrop=StickerListBackdrop.clear.rawValue
    @AppStorage("moments.sticker.list.outline") private var outline=true
    @AppStorage("moments.sticker.list.outline.color") private var outlineColor="#FFFDF8"
    @AppStorage("moments.sticker.list.shadow.color") private var shadowColor="#302820"
    @AppStorage("moments.sticker.list.shadow.opacity") private var shadowOpacity=0.10
    @AppStorage("moments.sticker.list.shadow.radius") private var shadowRadius=4.0
    @AppStorage("moments.sticker.list.shadow.x") private var shadowX=0.0
    @AppStorage("moments.sticker.list.shadow.y") private var shadowY=2.0
    private var appearanceShadow: StickerDisplayShadow {
        StickerDisplayShadow(color:(JournalColorPalette.parse(shadowColor)?.color ?? .black).opacity(min(0.4,max(0,shadowOpacity))),
            radius:CGFloat(min(10,max(0,shadowRadius))),
            offset:CGSize(width:min(8,max(-8,shadowX)),height:min(8,max(-8,shadowY))))
    }
    var body:some View {
        let record=store.dailySticker(id)
        let bg=record?.listBackdrop ?? StickerListBackdrop(rawValue:backdrop) ?? .clear
        JournalThumbnail(store:store,key:record?.displayAsset ?? id,tier:tier,showProgress:false) {image in
            let visible=JournalStickerAlpha.crop(image,trim:trim) ?? image
            Group {
                if let style=record?.receivedAppearance {
                    PersonalCutout(image:visible,edge:.original,width:style.thickness,hasShadow:shadow,
                        customTint:style.color.color,outlinePattern:style.pattern,outlineGap:style.gap,outlineUnit:widthScale,displayShadow:appearanceShadow)
                } else {
                    PersonalCutout(image:visible,edge:outline ? .white:.original,width:min(4,max(1,edgeWidth)),hasShadow:shadow,
                        customTint:JournalColorPalette.parse(outlineColor)?.color,displayShadow:appearanceShadow)
                }
            }.background(bg.color,in:RoundedRectangle(cornerRadius:9))
        }
    }
}

/// One visual and geometry contract for daily, collection and editor pickers.
/// IDs and actions remain owned by each host, so no record is implicitly
/// restored into the library or inserted in a journal.
enum StickerGridMetrics {
    static let inset:CGFloat=18
    static let columnGap:CGFloat=9
    static let rowGap:CGFloat=16
    static let artworkInset:CGFloat=5
    static func columns(_ value:Int)->[GridItem] {
        Array(repeating:GridItem(.flexible(minimum:0),spacing:columnGap),count:max(1,value))
    }
    static func tileWidth(viewport:CGFloat,columns:Int)->CGFloat {
        let count=max(1,columns)
        return max(1,(viewport-2*inset-CGFloat(count-1)*columnGap)/CGFloat(count))
    }
}

@MainActor
struct StickerGridArtwork:View {
    let store:PersonalStore
    let asset:String
    let tier:JournalPreviewTier
    var trim:TemplateStickerTrim?=nil
    var selected:Bool=false
    var aspect:CGFloat=1
    var reveal:JournalRevealPhase = .immediate
    var revealOrder:Int=0
    var body:some View {
        Color.clear.aspectRatio(aspect,contentMode:.fit)
            .overlay {
                CollectionStickerArtwork(store:store,id:asset,tier:tier,trim:trim)
                    .padding(StickerGridMetrics.artworkInset)
                    .journalReveal(reveal,style:.tile,order:revealOrder)
            }
            .overlay(alignment:.topTrailing) {
                if selected {MomentIcon("checkmark.circle.fill",size:19).padding(3)}
            }
    }
}


/// The existing Settings/Stickers section owns these preferences. Preview
/// and consumers use CollectionStickerArtwork, not a second image renderer.
@MainActor
struct StickerListSettings: View {
    let store: PersonalStore
    let previewAssets: [String]
    @AppStorage("moments.sticker.list.edge") private var edgeWidth=2.2
    @AppStorage("moments.sticker.list.shadow") private var shadow=true
    @AppStorage("moments.sticker.list.backdrop") private var backdrop=StickerListBackdrop.clear.rawValue
    @AppStorage("moments.sticker.list.outline") private var outline=true
    @AppStorage("moments.sticker.list.outline.color") private var outlineColor="#FFFDF8"
    @AppStorage("moments.sticker.list.shadow.color") private var shadowColor="#302820"
    @AppStorage("moments.sticker.list.shadow.opacity") private var shadowOpacity=0.10
    @AppStorage("moments.sticker.list.shadow.radius") private var shadowRadius=4.0
    @AppStorage("moments.sticker.list.shadow.x") private var shadowX=0.0
    @AppStorage("moments.sticker.list.shadow.y") private var shadowY=2.0
    @AppStorage("moments.sticker.ribbon.density") private var density=4.5
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing=10.0

    private func color(_ value: Binding<String>, fallback: Color) -> Binding<Color> {
        Binding(get:{JournalColorPalette.parse(value.wrappedValue)?.color ?? fallback},
                set:{next in if let rgb=JournalRGB(color:next) {value.wrappedValue=JournalColorPalette.hex(rgb)}})
    }
    private func adjustment(_ title:String, _ value:Binding<Double>, range:ClosedRange<Double>, step:Double) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(MomentL10n.text(title)).font(.caption)
            Slider(value:value,in:range,step:step).accessibilityLabel(MomentL10n.text(title))
        }
    }
    var body: some View {
        if !previewAssets.isEmpty {
            HStack(spacing:CGFloat(spacing)) {
                ForEach(Array(previewAssets.prefix(3)),id:\.self) { key in
                    CollectionStickerArtwork(store:store,id:key,tier:.small)
                        .frame(height:68).frame(maxWidth:.infinity)
                }
            }.padding(.vertical,8).accessibilityHidden(true)
        }
        DisclosureGroup(MomentL10n.text("Outline")) {
            Toggle(MomentL10n.text("Outline"),isOn:$outline)
            if outline {
                ColorPicker(MomentL10n.text("Edge color"),selection:color($outlineColor,fallback:.white),supportsOpacity:false)
                adjustment("Width",$edgeWidth,range:1...4,step:0.2)
            }
        }
        DisclosureGroup(MomentL10n.text("Shadow")) {
            Toggle(MomentL10n.text("Shadow"),isOn:$shadow)
            if shadow {
                ColorPicker(MomentL10n.text("Color"),selection:color($shadowColor,fallback:.black),supportsOpacity:false)
                adjustment("Opacity",$shadowOpacity,range:0...0.4,step:0.01)
                adjustment("Blur",$shadowRadius,range:0...10,step:0.5)
                adjustment("Horizontal offset",$shadowX,range:-8...8,step:0.5)
                adjustment("Vertical offset",$shadowY,range:-8...8,step:0.5)
            }
        }
        DisclosureGroup(MomentL10n.text("Size & spacing")) {
            adjustment("Size",$density,range:2...6,step:0.5)
            adjustment("Spacing",$spacing,range:4...20,step:1)
        }
        Picker(MomentL10n.text("Background"),selection:$backdrop) {
            ForEach(StickerListBackdrop.allCases) {value in
                Text(MomentL10n.text(value.rawValue)).tag(value.rawValue)
            }
        }
        Button(MomentL10n.text("Restore default")) {
            outline=true;edgeWidth=2.2;outlineColor="#FFFDF8"
            shadow=true;shadowColor="#302820";shadowOpacity=0.10;shadowRadius=4;shadowX=0;shadowY=2
            backdrop=StickerListBackdrop.clear.rawValue;density=4.5;spacing=10
        }
    }
}
