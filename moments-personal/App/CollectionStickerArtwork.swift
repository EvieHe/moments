import SwiftUI

/// Collection surfaces resolve the current display digest, unlike immutable
/// journal placement snapshots.
@MainActor
struct CollectionStickerArtwork: View {
    @ObservedObject var store:PersonalStore
    let id:String
    let tier:JournalPreviewTier
    var widthScale:Double=0.35
    var trim:TemplateStickerTrim?=nil
    var body:some View {
        let record=store.dailySticker(id)
        JournalThumbnail(store:store,key:record?.displayAsset ?? id,tier:tier,showProgress:false) {image in
            let visible=JournalStickerAlpha.crop(image,trim:trim) ?? image
            if let style=record?.receivedAppearance {
                PersonalCutout(image:visible,edge:.original,width:style.thickness,hasShadow:false,
                    customTint:style.color.color,outlinePattern:style.pattern,outlineGap:style.gap,outlineUnit:widthScale)
            } else {
                PersonalCutout(image:visible,edge:.white,width:1.4,hasShadow:false)
            }
        }
    }
}
