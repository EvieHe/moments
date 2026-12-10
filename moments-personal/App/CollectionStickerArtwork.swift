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
    var body:some View {
        let record=store.dailySticker(id)
        let bg=record?.listBackdrop ?? StickerListBackdrop(rawValue:backdrop) ?? .clear
        JournalThumbnail(store:store,key:record?.displayAsset ?? id,tier:tier,showProgress:false) {image in
            let visible=JournalStickerAlpha.crop(image,trim:trim) ?? image
            Group {
                if let style=record?.receivedAppearance {
                    PersonalCutout(image:visible,edge:.original,width:style.thickness,hasShadow:shadow,
                        customTint:style.color.color,outlinePattern:style.pattern,outlineGap:style.gap,outlineUnit:widthScale)
                } else {
                    PersonalCutout(image:visible,edge:.white,width:min(4,max(1,edgeWidth)),hasShadow:shadow)
                }
            }.background(bg.color,in:RoundedRectangle(cornerRadius:9))
        }
    }
}