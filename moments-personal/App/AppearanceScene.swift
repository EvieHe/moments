import SwiftUI
import ImageIO
import UIKit

/// Curated photo candidates. No stock imagery is embedded in the public
/// repository. Preview uses the original provider's CDN; a selected image
/// is imported into the existing local, durable appearance media store.
struct AppearanceScene: Identifiable, Equatable {
    let id:String
    let zh:String
    let en:String
    let groupZH:String
    let groupEN:String
    let author:String
    let provider:String
    let imagePath:String
    let sourcePage:String
    var name:String {studioText(zh,en)}
    var group:String {studioText(groupZH,groupEN)}
    func url(width:Int)->URL? {
        URL(string:imagePath+(provider == "Pexels" ? "?auto=compress&cs=tinysrgb&w=\(width)" : "?auto=format&fit=max&fm=jpg&q=82&w=\(width)"))
    }
    static let all:[Self] = [
        .init(id:"O1", zh:"海面微光", en:"Ocean light", groupZH:"海洋", groupEN:"Ocean", author:"Jess Loiterton", provider:"Pexels", imagePath:"https://images.pexels.com/photos/6390690/pexels-photo-6390690.jpeg", sourcePage:"https://www.pexels.com/photo/ocean-waves-6390690"),
        .init(id:"O2", zh:"青绿浪花", en:"Turquoise foam", groupZH:"海洋", groupEN:"Ocean", author:"Griffin Wooldridge", provider:"Pexels", imagePath:"https://images.pexels.com/photos/34480294/pexels-photo-34480294.jpeg", sourcePage:"https://www.pexels.com/photo/turquoise-ocean-waves-with-white-foam-34480294"),
        .init(id:"O3", zh:"深青浪涌", en:"Ocean swell", groupZH:"海洋", groupEN:"Ocean", author:"Emre Ayata", provider:"Pexels", imagePath:"https://images.pexels.com/photos/31093846/pexels-photo-31093846.jpeg", sourcePage:"https://www.pexels.com/photo/dynamic-turquoise-ocean-waves-captured-in-motion-31093846"),
        .init(id:"O4", zh:"蓝色涟漪", en:"Blue ripples", groupZH:"海洋", groupEN:"Ocean", author:"Viktoriia Kondratiuk", provider:"Pexels", imagePath:"https://images.pexels.com/photos/17714015/pexels-photo-17714015.jpeg", sourcePage:"https://www.pexels.com/photo/a-close-up-of-the-ocean-waves-17714015"),
        .init(id:"F1", zh:"山林薄雾", en:"Mountain mist", groupZH:"森林", groupEN:"Forest", author:"Nikita Telam", provider:"Pexels", imagePath:"https://images.pexels.com/photos/38933695/pexels-photo-38933695.jpeg", sourcePage:"https://www.pexels.com/photo/misty-forest-in-the-mountains-38933695"),
        .init(id:"F2", zh:"幽深雾林", en:"Deep forest", groupZH:"森林", groupEN:"Forest", author:"Vizi Kata", provider:"Pexels", imagePath:"https://images.pexels.com/photos/38883470/pexels-photo-38883470.jpeg", sourcePage:"https://www.pexels.com/photo/moody-misty-forest-landscape-photography-38883470"),
        .init(id:"F3", zh:"冷雾杉林", en:"Silent pines", groupZH:"森林", groupEN:"Forest", author:"Joey Cedé", provider:"Pexels", imagePath:"https://images.pexels.com/photos/35898950/pexels-photo-35898950.jpeg", sourcePage:"https://www.pexels.com/photo/misty-forest-with-tall-trees-in-dense-fog-35898950"),
        .init(id:"F4", zh:"林间晨雾", en:"Forest haze", groupZH:"森林", groupEN:"Forest", author:"Lorenzo Castellino", provider:"Pexels", imagePath:"https://images.pexels.com/photos/13715367/pexels-photo-13715367.jpeg", sourcePage:"https://www.pexels.com/photo/photo-of-a-forest-with-fog-13715367"),
        .init(id:"M1", zh:"暮色雪湖", en:"Twilight lake", groupZH:"雪山湖泊", groupEN:"Mountains", author:"Francesco Ungaro", provider:"Pexels", imagePath:"https://images.pexels.com/photos/20112333/pexels-photo-20112333.jpeg", sourcePage:"https://www.pexels.com/photo/mountains-reflecting-in-a-lake-20112333"),
        .init(id:"M2", zh:"冰川倒影", en:"Glacial lake", groupZH:"雪山湖泊", groupEN:"Mountains", author:"Vasilis Karkalas", provider:"Pexels", imagePath:"https://images.pexels.com/photos/20563956/pexels-photo-20563956.jpeg", sourcePage:"https://www.pexels.com/photo/reflection-of-mountains-on-a-lake-at-glacier-national-park-20563956"),
        .init(id:"M3", zh:"静谧山湖", en:"Quiet lake", groupZH:"雪山湖泊", groupEN:"Mountains", author:"Valeria", provider:"Pexels", imagePath:"https://images.pexels.com/photos/41010017/pexels-photo-41010017.jpeg", sourcePage:"https://www.pexels.com/photo/scenic-mountain-landscape-with-lake-reflection-41010017"),
        .init(id:"M4", zh:"雪山留白", en:"Alpine snow", groupZH:"雪山湖泊", groupEN:"Mountains", author:"Inés Álvarez Fdez", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1514496959998-c01c40915c5f", sourcePage:"https://unsplash.com/photos/mountain-covered-with-snow-F-gfrzSIPZo"),
        .init(id:"C1", zh:"高山云海", en:"Sea of clouds", groupZH:"云海天空", groupEN:"Sky", author:"Chris", provider:"Pexels", imagePath:"https://images.pexels.com/photos/9504246/pexels-photo-9504246.jpeg", sourcePage:"https://www.pexels.com/photo/sea-of-clouds-and-mountain-peaks-9504246"),
        .init(id:"C2", zh:"云间山峰", en:"Sleeping giants", groupZH:"云海天空", groupEN:"Sky", author:"Marek Piwnicki", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1752430038064-250d400e220f", sourcePage:"https://unsplash.com/photos/mountains-emerge-from-a-sea-of-clouds-e4h9aqHbnWo"),
        .init(id:"C3", zh:"澄澈蓝天", en:"Clear sky", groupZH:"云海天空", groupEN:"Sky", author:"Charlie Deets", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1777752612380-e9a457874b59", sourcePage:"https://unsplash.com/photos/white-clouds-drift-across-a-pale-blue-sky-2WGH7krwtDo"),
        .init(id:"C4", zh:"轻云淡蓝", en:"Soft clouds", groupZH:"云海天空", groupEN:"Sky", author:"Artem", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1761166478784-dc565cffb472", sourcePage:"https://unsplash.com/photos/wispy-clouds-float-across-a-pale-blue-sky-8_uRtr9QUS0"),
        .init(id:"S1", zh:"粉紫暮云", en:"Rose dusk", groupZH:"晚霞", groupEN:"Sunset", author:"Vera Silkina", provider:"Pexels", imagePath:"https://images.pexels.com/photos/9303386/pexels-photo-9303386.jpeg", sourcePage:"https://www.pexels.com/photo/pink-sunset-clouds-9303386"),
        .init(id:"S2", zh:"暖橙晚霞", en:"Peach sunset", groupZH:"晚霞", groupEN:"Sunset", author:"Goszton", provider:"Pexels", imagePath:"https://images.pexels.com/photos/28992998/pexels-photo-28992998.jpeg", sourcePage:"https://www.pexels.com/photo/dramatic-sunset-sky-with-pink-clouds-28992998"),
        .init(id:"S3", zh:"暮色紫云", en:"Violet evening", groupZH:"晚霞", groupEN:"Sunset", author:"Sudhir Sangwan", provider:"Pexels", imagePath:"https://images.pexels.com/photos/36893282/pexels-photo-36893282.jpeg", sourcePage:"https://www.pexels.com/photo/serene-sunset-with-pink-and-purple-clouds-36893282"),
        .init(id:"S4", zh:"轻柔霞光", en:"Lilac sky", groupZH:"晚霞", groupEN:"Sunset", author:"scott neil", provider:"Pexels", imagePath:"https://images.pexels.com/photos/14324096/pexels-photo-14324096.jpeg", sourcePage:"https://www.pexels.com/photo/clouds-on-sky-14324096"),
        .init(id:"N1", zh:"月下山影", en:"Moonlit ridge", groupZH:"月夜", groupEN:"Night", author:"Michael Starkie", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1706814505858-eb58559ecf48", sourcePage:"https://unsplash.com/photos/the-moon-is-seen-over-the-mountains-at-night-1niS1_iWdjk"),
        .init(id:"N2", zh:"云间满月", en:"Clouded moon", groupZH:"月夜", groupEN:"Night", author:"insung yoon", provider:"Unsplash", imagePath:"https://images.unsplash.com/photo-1713993001383-5336f0d89585", sourcePage:"https://unsplash.com/photos/a-full-moon-seen-through-the-clouds-in-the-night-sky-ndwrUddyhUs")
    ]

    /// Selected photos are downsampled off-main and encoded as a JPEG before
    /// entering the existing atomic import transaction. No account or key.
    nonisolated func download() async throws -> Data {
        guard let url=url(width:2400) else {throw URLError(.badURL)}
        let (data,response)=try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 30))
        try Task.checkCancellation()
        guard let http=response as? HTTPURLResponse,(200..<300).contains(http.statusCode),
              data.count <= 24*1024*1024,
              let imageSource=CGImageSourceCreateWithData(data as CFData,nil),
              let image=CGImageSourceCreateThumbnailAtIndex(imageSource,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,
                kCGImageSourceCreateThumbnailWithTransform:true,
                kCGImageSourceThumbnailMaxPixelSize:2400,
                kCGImageSourceShouldCacheImmediately:true
              ] as CFDictionary),
              let result=UIImage(cgImage:image).jpegData(compressionQuality:0.88)
        else {throw URLError(.cannotDecodeContentData)}
        return result
    }
}

struct AppearanceScenePicker:View {
    let disabled:Bool
    let pendingID:String?
    var selectedID:String?=nil
    var title:String?=nil
    let selected:(AppearanceScene)->Void
    @State private var expanded=false
    @State private var category:String?
    private var groups:[String] {
        AppearanceScene.all.reduce(into:[String]()) { result,scene in
            if !result.contains(scene.groupZH) {result.append(scene.groupZH)}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Button {
                expanded.toggle()
            } label:{
                HStack {
                    Text(title ?? studioText("实景背景","Real scenery")).font(.headline)
                    Spacer()
                    Image(systemName:expanded ? "chevron.up":"chevron.down").font(.caption)
                }.foregroundStyle(.primary)
            }.buttonStyle(.plain).accessibilityIdentifier("appearance-scenes")
            if expanded {
                let active=category ?? AppearanceScene.all.first(where:{$0.id==selectedID})?.groupZH ?? groups.first
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        ForEach(groups,id:\.self) {group in
                            Button {category=group} label:{
                                Text(AppearanceScene.all.first(where:{$0.groupZH==group})?.group ?? group)
                                    .font(.caption).padding(.horizontal,12).padding(.vertical,8)
                                    .background(Color.secondary.opacity(active==group ? 0.18:0.06),in:Capsule())
                            }.buttonStyle(.plain).accessibilityAddTraits(active==group ? .isSelected:[])
                        }
                    }
                }.scrollIndicators(.hidden)
                let scenes=AppearanceScene.all.filter{$0.groupZH==active}
                ScrollView(.horizontal) {
                    HStack(alignment:.top,spacing:9) {
                        ForEach(scenes) {scene in
                            VStack(alignment:.leading,spacing:3) {
                                Button {selected(scene)} label: {
                                    ZStack {
                                        RoundedRectangle(cornerRadius:8).fill(Color.secondary.opacity(0.12))
                                        AsyncImage(url:scene.url(width:360)) {phase in
                                            switch phase {
                                            case .success(let image):image.resizable().scaledToFill()
                                            case .failure: Image(systemName:"photo").foregroundStyle(.secondary)
                                            default:ProgressView()
                                            }
                                        }
                                        if selectedID == scene.id {
                                            Image(systemName:"checkmark.circle.fill").foregroundStyle(.white,Color.black.opacity(0.65))
                                                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).padding(5).allowsHitTesting(false)
                                        }
                                        if pendingID == scene.id {
                                            Color.black.opacity(0.35)
                                            ProgressView().tint(.white)
                                        }
                                    }
                                    .frame(width:84,height:130).clipped()
                                    .clipShape(RoundedRectangle(cornerRadius:8)).contentShape(Rectangle())
                                    .overlay {RoundedRectangle(cornerRadius:8).strokeBorder(selectedID==scene.id ? Color.accentColor:.clear,lineWidth:2).allowsHitTesting(false)}
                                }.buttonStyle(.plain).disabled(disabled)
                                    .accessibilityAddTraits(selectedID==scene.id ? .isSelected:[])
                                    .accessibilityIdentifier("appearance-scene-"+scene.id)
                                    .accessibilityLabel(scene.id+" "+scene.name)
                                Text(scene.id+" "+scene.name).font(.caption2).lineLimit(1)
                                if let url=URL(string:scene.sourcePage) {
                                    Link(destination:url) {
                                        Text(scene.author).font(.system(size:9)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                            }.frame(width:84)
                        }
                    }.padding(.vertical,2)
                }.scrollIndicators(.hidden)
            }
        }
    }
}


/// The five reference bindings plus additional tonal comparisons. A style
/// sets a cover's color and composition, never its notebook ID or name.
struct CoverStylePreset: Identifiable {
    let id:String
    let zh:String
    let en:String
    let hex:String
    let source:NotebookCoverSource
    var sceneID:String?=nil
    var name:String {studioText(zh,en)}
    static let all:[Self] = [
        .init(id:"forest",zh:"林间",en:"Woodland",hex:"#455746",source:.photo,sceneID:"F3"),
        .init(id:"ivory",zh:"素笺",en:"Ivory",hex:"#EBE0C9",source:.framed,sceneID:"M3"),
        .init(id:"wine",zh:"酒红",en:"Burgundy",hex:"#713733",source:.solid),
        .init(id:"ocean",zh:"深海",en:"Deep sea",hex:"#15364A",source:.photo,sceneID:"O2"),
        .init(id:"moss",zh:"苔绿",en:"Moss",hex:"#314B40",source:.solid),
        .init(id:"oat",zh:"燕麦",en:"Oat",hex:"#E5D7C0",source:.solid),
        .init(id:"terracotta",zh:"陶土",en:"Terracotta",hex:"#A05843",source:.solid),
        .init(id:"mist",zh:"雾蓝",en:"Mist blue",hex:"#CBDDE3",source:.solid),
        .init(id:"plum",zh:"藤灰",en:"Wisteria",hex:"#D5D0DE",source:.solid),
        .init(id:"ink",zh:"墨灰",en:"Ink",hex:"#343536",source:.solid),
        .init(id:"moon",zh:"月下",en:"Moonlight",hex:"#314760",source:.framed,sceneID:"N1"),
        .init(id:"rose",zh:"霞光",en:"Rose dusk",hex:"#E4C8C3",source:.framed,sceneID:"S1")
    ]
    func appearance(from draft:NotebookCoverAppearance)->NotebookCoverAppearance {
        var next=draft
        next.source=source
        next.color=JournalColorPalette.parse(hex) ?? draft.color
        return next
    }
}

@MainActor
struct CoverPresetSwatch:View {
    let preset:CoverStylePreset
    let name:String
    let store:PersonalStore
    var body:some View {
        let scene=AppearanceScene.all.first{$0.id==preset.sceneID}
        NotebookMaterialCover(appearance:preset.appearance(from:NotebookCoverAppearance()),name:name,store:store,previewURL:scene?.url(width:300))
            .frame(width:76,height:103)
    }
}
