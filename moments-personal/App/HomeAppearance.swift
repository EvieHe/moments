import SwiftUI
import PhotosUI

enum HomeBackgroundSource: String, Codable, CaseIterable {
    case original, solid, photo
}

enum HomeCalendarStyle: String, Codable, CaseIterable {
    case original, plain, soft, lines
}

enum HomeDayShape: String, Codable, CaseIterable {
    case circle, rounded, square
    var shape: AnyShape {
        switch self {
        case .circle: return AnyShape(Circle())
        case .rounded: return AnyShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        case .square: return AnyShape(Rectangle())
        }
    }
}

struct HomeAppearance: Codable, Equatable {
    var source: HomeBackgroundSource = .original
    var color = JournalRGB(r: 245/255, g: 241/255, b: 231/255)
    var material: JournalMaterial?
    var photo: PaperBackgroundAsset?
    var sceneID:String?
    var blur: Double = 28
    var calendar: HomeCalendarStyle = .original
    var motion = true
    // Optional for manifests written before the spatial refinement.
    var calendarPanelOpacity: Double?
    var calendarDayOpacity: Double?
    var calendarDayShape: HomeDayShape?
    var panelOpacity: Double { calendarPanelOpacity ?? (calendar == .original ? (source == .original ? 0.28 : 0.48) : 0) }
    var dayOpacity: Double { calendarDayOpacity ?? (calendar == .original ? (source == .original ? 0.12 : 0.40) : calendar == .soft ? 0.21 : 0) }
    var dayShape: HomeDayShape { calendarDayShape ?? .rounded }
    var valid: Bool {
        color.valid && (material?.valid ?? true) && (photo?.valid ?? true) &&
        blur.isFinite && (0...100).contains(blur) && (source != .photo || photo != nil) &&
        [calendarPanelOpacity, calendarDayOpacity].compactMap { $0 }.allSatisfy { $0.isFinite && (0...1).contains($0) }
    }
    var ink: Color {
        source == .solid && HomeAppearancePalette.dark(color) ? .white : Color(red: 27/255, green: 48/255, blue: 55/255)
    }
    var shelfInk: Color { ink }
}

enum NotebookCoverSource: String, Codable, CaseIterable {
    case automatic, solid, photo, framed
}

struct NotebookCoverAppearance: Codable, Equatable {
    var source: NotebookCoverSource = .automatic
    var color = JournalRGB(r: 51/255, g: 86/255, b: 79/255)
    var material: JournalMaterial?
    var photo: PaperBackgroundAsset?
    var valid: Bool {
        color.valid && (material?.valid ?? true) && (photo?.valid ?? true) &&
        ((source != .photo && source != .framed) || photo != nil)
    }
    var ink: Color {
        source == .photo || HomeAppearancePalette.dark(color) ?
            Color(red: 1, green: 0.953, blue: 0.843) : Color(red: 0.263, green: 0.227, blue: 0.192)
    }
}

enum HomeAppearancePalette {
    static let colors: [JournalRGB] = [
        "#F5F1E7", "#E5D7C0", "#E4C8C3", "#CBDDE3", "#C9D8CC", "#D5D0DE",
        "#A05843", "#723943", "#624B42", "#33564F", "#314760", "#343536"
    ].compactMap(JournalColorPalette.parse)
    static func dark(_ color: JournalRGB) -> Bool {
        func linear(_ value: Double) -> Double {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126*linear(color.r) + 0.7152*linear(color.g) + 0.0722*linear(color.b) < 0.193
    }
}

/// Uses the existing paper renderer, including its bounded image cache.
struct HomeAppearanceSurface: View {
    let appearance: HomeAppearance
    let store: PersonalStore
    let play: Bool
    var nativeVideoAllowed=false
    var library=false
    // Keep the scenery independent of the scroll observer.
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if appearance.source == .photo, let asset = appearance.photo {
                    if JournalVideoRenderPolicy.nativeAllowed(explicit:nativeVideoAllowed,blur:appearance.blur,hasMaterial:appearance.material?.active==true) {
                        PaperBackgroundSurface(asset:asset,store:store,play:play,framing:.initial,nativePlaybackAllowed:true)
                            .frame(width:geometry.size.width*1.08,height:geometry.size.height*1.08)
                    } else {
                        PaperBackgroundSurface(asset:asset,store:store,play:play,framing:.initial)
                            .frame(width:geometry.size.width*1.08,height:geometry.size.height*1.08)
                            .blur(radius:appearance.blur*0.105)
                    }
                    LinearGradient(colors: [Color.white.opacity(0.48),
                                            Color.white.opacity(0.32),
                                            Color.white.opacity(0.28)],
                                   startPoint: .top, endPoint: .bottom)
                } else if appearance.source == .solid {
                    appearance.color.color
                } else {
                    DecemberMistSurface(library:library)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .journalMaterial(appearance.source == .original ? nil : appearance.material, unit: 1)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Precomposed, local UI artwork. A mild lower wash keeps shelf text
/// readable over both the treetops and the mist as the user scrolls.
struct DecemberMistSurface: View {
    var library = false
    var body: some View {
        GeometryReader { geo in
            Image(decorative:"DecemberMist")
                .resizable().scaledToFill()
                .frame(width:geo.size.width,height:geo.size.height)
                .clipped()
                .overlay {
                    if library { Color.white.opacity(0.67) }
                    else {
                        LinearGradient(stops:[.init(color:.clear,location:0.50),
                            .init(color:.white.opacity(0.19),location:0.71),
                            .init(color:.white.opacity(0.58),location:0.87)],
                            startPoint:.top,endPoint:.bottom)
                    }
                }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Only the front board bends during the shared-element flight.
private struct NotebookCoverBendKey:EnvironmentKey {
    static let defaultValue:Double=0
}
extension EnvironmentValues {
    var notebookCoverBend:Double {
        get {self[NotebookCoverBendKey.self]}
        set {self[NotebookCoverBendKey.self]=newValue}
    }
}

/// Material Lab B: a smooth, thin notebook rather than either a flat
/// photograph card or a heavy simulated book. The 2–4pt page edge and
/// subtle spine describe the object without introducing paper texture.
/// All user-authored cover art is still rendered by the original front.
struct NotebookBindingSurface<Front:View>:View {
    let front:(CGSize)->Front
    @Environment(\.notebookCoverBend) private var bend
    init(@ViewBuilder front:@escaping (CGSize)->Front) {self.front=front}
    var body:some View {
        GeometryReader { geometry in
            let binding=HomeVisualGeometry.notebookBinding(size:geometry.size)
            let size=binding.frontSize
            let edge=binding.edge
            let shell=RoundedRectangle(cornerRadius:binding.radius,style:.continuous)
            ZStack(alignment:.topLeading) {
                // Neutral back board, visible only as a hairline edge.
                shell.fill(Color(red:0.89,green:0.90,blue:0.88))
                    .frame(width:size.width,height:size.height)
                    .offset(x:edge,y:edge)
                    .shadow(color:.black.opacity(0.10),radius:10,x:0,y:5)
                    .allowsHitTesting(false)
                // One restrained page block, no procedural paper texture.
                shell.fill(Color(red:0.985,green:0.988,blue:0.979))
                    .overlay {shell.strokeBorder(Color(red:0.84,green:0.86,blue:0.83),lineWidth:0.5)}
                    .frame(width:size.width,height:size.height)
                    .offset(x:edge*0.62,y:edge*0.62)
                    .allowsHitTesting(false)
                front(size)
                    .frame(width:size.width,height:size.height)
                    .overlay(alignment:.leading) {
                        LinearGradient(colors:[Color(red:0.42,green:0.49,blue:0.41).opacity(0.10),.clear],
                                       startPoint:.leading,endPoint:.trailing)
                            .frame(width:binding.spine)
                            .overlay(alignment:.trailing) {
                                Rectangle().fill(.black.opacity(0.055)).frame(width:0.5)
                            }
                            .allowsHitTesting(false)
                    }
                    .clipShape(shell)
                    .overlay {shell.strokeBorder(.white.opacity(0.62),lineWidth:0.7).allowsHitTesting(false)}
                    .rotation3DEffect(.degrees(bend),axis:(x:0,y:1,z:0),anchor:.leading,perspective:0.4)
            }
            .frame(width:geometry.size.width,height:geometry.size.height,alignment:.topLeading)
        }.aspectRatio(3.0/4.0,contentMode:.fit)
    }
}

struct NotebookMaterialCover: View {
    let appearance: NotebookCoverAppearance
    let name: String
    let store: PersonalStore
    var previewURL: URL? = nil
    var body: some View {
        NotebookBindingSurface { size in
            let w=size.width
            let h=size.height
            ZStack {
                appearance.color.color
                if (appearance.photo != nil || previewURL != nil) && (appearance.source == .photo || appearance.source == .framed) {
                    Group {
                        if let photo=appearance.photo {
                            PaperBackgroundSurface(asset:photo,store:store,image:nil,play:false,framing:.initial)
                        } else if let previewURL {
                            AsyncImage(url:previewURL) { phase in
                                if case .success(let image)=phase {image.resizable().scaledToFill()}
                                else {Color.clear}
                            }
                        }
                    }
                    .frame(width:appearance.source == .framed ? w*0.58:w,
                           height:appearance.source == .framed ? h*0.43:h)
                    .clipped()
                    .overlay {
                        if appearance.source == .framed {Rectangle().strokeBorder(appearance.ink.opacity(0.5),lineWidth:1)}
                    }
                    .offset(y:appearance.source == .framed ? h*0.08:0)
                    // The shelf label now sits outside the photo; no dark
                    // text-legibility overlay should obscure custom artwork.
                }
            }
            .journalMaterial(appearance.material,unit:1)
            .overlay {
                if appearance.source == .solid {
                    RoundedRectangle(cornerRadius:4).strokeBorder(appearance.ink.opacity(0.43),lineWidth:0.7)
                        .padding(w*0.095)
                }
            }
            .overlay {
                if appearance.source == .solid {
                VStack(spacing:4) {
                    Spacer(minLength:0)
                    Spacer(minLength:0)
                    Text(String(Calendar.current.component(.year,from:Date())))
                        .font(.system(size:max(6,w*0.065),weight:.light,design:.serif))
                        .tracking(w*0.012).accessibilityHidden(true)
                }
                .padding(.top,h*0.12).padding(.bottom,h*0.075)
                .foregroundStyle(appearance.ink)
                }
            }
        }
    }
}

struct AppearanceColorControls: View {
    @Binding var color: JournalRGB
    var swatches=true
    var palette:[JournalRGB]=HomeAppearancePalette.colors
    @State private var hex = ""
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if swatches {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:6),spacing:4) {
                    ForEach(Array(palette.enumerated()),id:\.offset) { _,swatch in
                        Button {color=swatch} label:{
                            Circle().fill(swatch.color).frame(width:30,height:30)
                                .padding(5).overlay {Circle().strokeBorder(Color.primary.opacity(swatch==color ? 0.85:0.10),lineWidth:swatch==color ? 2:1)}
                                .frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityLabel(JournalColorPalette.hex(swatch))
                            .accessibilityAddTraits(swatch==color ? .isSelected:[])
                    }
                }
            }
            HStack(spacing:12) {
                TextField("#RRGGBB",text:$hex)
                    .font(.system(.body,design:.monospaced))
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .foregroundStyle(JournalColorPalette.parse(hex)==nil ? Color.red:Color.primary)
                    .accessibilityLabel("HEX")
                    .onChange(of:hex) {_,value in
                        if let rgb=JournalColorPalette.parse(value),rgb != color {color=rgb}
                    }
                ColorPicker(studioText("自定义颜色","Custom color"),selection:Binding(
                    get:{color.color},set:{if let rgb=JournalRGB(color:$0){color=rgb}}
                ),supportsOpacity:false).labelsHidden()
            }.padding(10).background(Color.secondary.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
        }
        .onAppear {hex=JournalColorPalette.hex(color)}
        .onChange(of:color) {_,value in
            if JournalColorPalette.parse(hex) != value {hex=JournalColorPalette.hex(value)}
        }
    }
}

struct AppearanceMaterialControls:View {
    @Binding var material:JournalMaterial?
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            JournalMaterialPresets(value:material,ink:.primary) {preset in
                material=preset.map{JournalMaterial(preset:$0,strength:material?.strength ?? 0.48)}
            }
            if let value=material {
                HStack {
                    Text(studioText("质感强度","Texture strength"))
                    Slider(value:Binding(get:{material?.strength ?? value.strength},set:{material=JournalMaterial(preset:value.preset,strength:$0)}),in:0...1)
                    Text("\(Int(value.strength*100))").monospacedDigit().font(.caption)
                }
            }
        }
    }
}

struct AppearanceColorMaterialControls:View {
    @Binding var color:JournalRGB
    @Binding var material:JournalMaterial?
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            AppearanceColorControls(color:$color)
            AppearanceMaterialControls(material:$material)
        }
    }
}

/// The actual image never owns the touch target. A concrete tile owns
/// selection even when its thumbnail is loading or noninteractive.
@MainActor
struct SavedAppearancePhotoStrip:View {
    let store:PersonalStore
    let selected:PaperBackgroundAsset?
    let disabled:Bool
    var upload:Binding<PhotosPickerItem?>?=nil
    let choose:(PaperBackgroundAsset)->Void
    var body:some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing:10) {
                if let upload {
                    PhotosPicker(selection:upload,matching:.images) {
                        Image(systemName:"plus").font(.title2.weight(.light))
                            .frame(width:70,height:88)
                            .background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
                    }.buttonStyle(.plain).disabled(disabled)
                        .accessibilityLabel(studioText("选择照片","Choose photo"))
                        .accessibilityIdentifier("appearance-upload")
                }
                ForEach(store.reusableAppearancePhotos) {asset in
                    Button {choose(asset)} label:{
                        ZStack(alignment:.topTrailing) {
                            RoundedRectangle(cornerRadius:9).fill(Color.secondary.opacity(0.10))
                            JournalThumbnail(store:store,key:asset.still,tier:.small,showProgress:false) {image in
                                Image(uiImage:image).resizable().scaledToFill()
                                    .frame(width:70,height:88).clipped()
                            }.allowsHitTesting(false)
                            if selected==asset {
                                Image(systemName:"checkmark.circle.fill").font(.system(size:19,weight:.medium))
                                    .foregroundStyle(.white,Color.black.opacity(0.65)).padding(5)
                                    .allowsHitTesting(false)
                            }
                        }
                        .frame(width:70,height:88).clipShape(RoundedRectangle(cornerRadius:9))
                        .overlay {RoundedRectangle(cornerRadius:9).strokeBorder(selected==asset ? Color.accentColor:.clear,lineWidth:2).allowsHitTesting(false)}
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(disabled)
                    .accessibilityIdentifier("appearance-saved-"+asset.id)
                    .accessibilityLabel(studioText("已保存背景","Saved background"))
                    .accessibilityAddTraits(selected==asset ? .isSelected:[])
                }
            }.padding(.vertical,2)
        }.scrollIndicators(.hidden)
    }
}

/// Preview and navigation are independent of the scrollable parameter area.
struct FixedAppearancePanel<Preview:View,Controls:View,Tools:View>:View {
    @ViewBuilder let preview:()->Preview
    @ViewBuilder let tools:()->Tools
    @ViewBuilder let controls:()->Controls
    var body:some View {
        GeometryReader {geo in
            VStack(spacing:8) {
                preview().frame(height:min(280,max(100,geo.size.height*0.43)))
                    .frame(maxWidth:.infinity).clipped()
                    .accessibilityIdentifier("appearance-fixed-preview")
                tools().padding(.horizontal,16)
                Divider()
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {controls()}
                        .padding(.horizontal,18).padding(.vertical,12)
                        .frame(maxWidth:.infinity,alignment:.leading)
                }.scrollIndicators(.hidden)
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        }
    }
}

@MainActor
struct NotebookCoverAppearanceEditor: View {
    @ObservedObject var store: PersonalStore
    let ref: NotebookRef
    var automaticPreview:(()->AnyView)?=nil
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NotebookCoverAppearance
    @State private var photoItem: PhotosPickerItem?
    @State private var error: String?
    @State private var importing = false
    @State private var pendingScene: AppearanceScene?
    @State private var pendingCover: CoverStylePreset?
    @State private var pane:Pane = .background
    private enum Pane:String {case background,material,classic}
    private var busy:Bool {importing || pendingScene != nil || pendingCover != nil}

    init(store: PersonalStore, ref: NotebookRef,automaticPreview:(()->AnyView)?=nil) {
        self.store = store
        self.ref = ref
        self.automaticPreview=automaticPreview
        _draft = State(initialValue: store.notebook.notebookCoverAppearances?[ref.id] ?? NotebookCoverAppearance())
    }

    var body: some View {
        NavigationStack {
            FixedAppearancePanel(preview:{
                GeometryReader {geo in
                    let height=max(1,min(geo.size.height-8,220))
                    Group {
                        if draft.source == .automatic {
                            if let automaticPreview {automaticPreview()}
                            else {
                                Text(store.bookName(ref)).font(.system(.title2,design:.serif))
                                    .frame(maxWidth:.infinity,maxHeight:.infinity)
                                    .background(store.notebook.theme.tint,in:RoundedRectangle(cornerRadius:9))
                            }
                        } else {
                            NotebookMaterialCover(appearance:draft,name:store.bookName(ref),store:store)
                        }
                    }.frame(width:height*0.72,height:height)
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }.accessibilityHidden(true).allowsHitTesting(false)
            },tools:{
                Picker("Cover",selection:$pane) {
                    Text(studioText("封面","Cover")).tag(Pane.background)
                    Text(studioText("材质","Material")).tag(Pane.material)
                    Text(studioText("经典","Classic")).tag(Pane.classic)
                }.pickerStyle(.segmented).disabled(busy)
            },controls:{
                switch pane {
                case .background:backgroundControls
                case .material:
                    if draft.source == .automatic {
                        Button(studioText("选择封面","Choose cover")) {pane = .background}
                    } else {
                        AppearanceMaterialControls(material:$draft.material).disabled(busy)
                    }
                case .classic:classicControls
                }
                if let error {Text(error).font(.caption).foregroundStyle(.red)}
            })
            .navigationTitle(studioText("手帐封面","Notebook cover"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) {
                    Button("Done") {save();if error==nil {dismiss()}}.disabled(busy)
                }
            }
        }
        .task(id: draft) {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled else { return }
            save()
        }
        .task(id: photoItem) {
            guard let item = photoItem else { return }
            importing = true
            defer { importing = false;photoItem=nil }
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self), !Task.isCancelled else { return }
                draft = try store.importNotebookCoverPhoto(bytes, draft: draft, for: ref)
                error = nil
            } catch { if !Task.isCancelled { self.error = studioText("无法读取照片，请换一张。", "Unable to use this photo. Choose another.") } }
        }
        .task(id:pendingScene?.id) {
            guard let scene=pendingScene else{return}
            defer {if pendingScene?.id==scene.id {pendingScene=nil}}
            do {
                let data=try await scene.download()
                try Task.checkCancellation()
                guard pendingScene?.id==scene.id else{return}
                var next=draft
                next.source=draft.source == .framed ? .framed:.photo
                draft=try store.importNotebookCoverPhoto(data,draft:next,for:ref)
                error=nil
            } catch {if !Task.isCancelled {self.error=studioText("封面下载失败，请检查网络后重试。","Could not download cover. Try again online.")}}
        }
        .task(id:pendingCover?.id) {
            guard let preset=pendingCover,let scene=AppearanceScene.all.first(where:{$0.id==preset.sceneID}) else{return}
            defer {if pendingCover?.id==preset.id {pendingCover=nil}}
            do {
                let data=try await scene.download()
                try Task.checkCancellation()
                guard pendingCover?.id==preset.id else{return}
                draft=try store.importNotebookCoverPhoto(data,draft:preset.appearance(from:draft),for:ref)
                error=nil
            } catch {if !Task.isCancelled {self.error=studioText("封面下载失败，请检查网络后重试。","Could not download cover. Try again online.")}}
        }
        .onDisappear { save() }
    }

    private var backgroundControls:some View {
        VStack(alignment:.leading,spacing:14) {
            Picker(studioText("封面","Cover"),selection:$draft.source) {
                Text(studioText("原始","Original")).tag(NotebookCoverSource.automatic)
                Text(studioText("纯色","Color")).tag(NotebookCoverSource.solid)
                if draft.photo != nil {
                    Text(studioText("照片","Photo")).tag(NotebookCoverSource.photo)
                    Text(studioText("相框","Framed")).tag(NotebookCoverSource.framed)
                }
            }.pickerStyle(.segmented)
            if draft.source == .solid || draft.source == .framed {AppearanceColorControls(color:$draft.color)}
            Text(studioText("我的背景","My backgrounds")).font(.headline)
            SavedAppearancePhotoStrip(store:store,selected:draft.source == .photo || draft.source == .framed ? draft.photo:nil,disabled:busy,upload:$photoItem) {asset in
                draft.photo=asset
                draft.source=draft.source == .framed ? .framed:.photo
            }
            if importing {ProgressView()}
            AppearanceScenePicker(disabled:busy,pendingID:pendingScene?.id,title:studioText("实景封面","Photo covers")) {pendingScene=$0}
        }.disabled(busy)
    }
    private var classicControls:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3),spacing:12) {
            ForEach(CoverStylePreset.all) {preset in
                Button {
                    if preset.sceneID != nil {pendingCover=preset}
                    else {draft=preset.appearance(from:draft);save()}
                } label:{
                    VStack(spacing:5) {
                        CoverPresetSwatch(preset:preset,name:store.bookName(ref),store:store)
                        Text(preset.name).font(.caption2).lineLimit(1)
                        if pendingCover?.id==preset.id {ProgressView().controlSize(.small)}
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(busy)
                    .accessibilityIdentifier("cover-preset-"+preset.id)
            }
        }
    }

    private func save() {
        guard draft.valid, draft != (store.notebook.notebookCoverAppearances?[ref.id] ?? NotebookCoverAppearance()) else { return }
        do { try store.setNotebookCoverAppearance(draft, for: ref); error = nil }
        catch { self.error = studioText("封面未保存，请重试。", "Cover could not be saved.") }
    }
}


struct NotebookShelfCaption: View {
    let name: String
    let count: Int
    let ink: Color
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment:.leading,spacing:3))
            : AnyLayout(HStackLayout(alignment:.firstTextBaseline,spacing:4))
        layout {
            Text(name).font(MomentSpaceTypography.item)
                .lineLimit(size.isAccessibilitySize ? 2:1)
                .frame(maxWidth:.infinity,alignment:.leading)
            Text(MomentL10n.format(count == 1 ? "%lld page":"%lld pages",Int64(count)))
                .font(MomentSpaceTypography.metadata).opacity(0.84).lineLimit(1).minimumScaleFactor(0.78)
                .layoutPriority(1)
        }.padding(.horizontal,3).foregroundStyle(ink)
    }
}

struct HomeDayNumber: View {
    let number: String
    let today: Bool
    let ink: Color
    let marked: Bool
    var body: some View {
        Text(number)
            .font(.system(size:marked ? 10:13, weight:today ? .semibold:.regular))
            .monospacedDigit()
            .foregroundStyle(today ? Color.white:ink.opacity(marked ? 0.94:0.86))
            .frame(minWidth:today ? (marked ? 18:25):nil,
                   minHeight:today ? (marked ? 18:25):nil)
            .background { if today { Circle().fill(MomentGlassChrome.ink) } }
            .padding(.leading,marked ? (today ? 1:4):0)
            .padding(.top,marked ? (today ? 1:4):0)
    }
}

// Shared space typography and control vocabulary. The paper artwork and
// editor font choices remain independent of the app's chrome.
enum MomentSpaceTypography {
    static let title=Font.largeTitle.weight(.semibold)
    static let section=Font.title3.weight(.semibold)
    static let item=Font.subheadline.weight(.medium)
    static let metadata=Font.caption.monospacedDigit()
}

/// Glass is an interactive background, never a tint/opacity on the label
/// or sticker artwork. A light local backing makes the dark ink independent
/// of pastel themes and arbitrary photographic backgrounds.
enum MomentGlassChrome {
    private static func color(_ value:MomentGlassTone.RGB)->Color {
        Color(red:value.r,green:value.g,blue:value.b)
    }
    static let ink=color(MomentGlassTone.ink)
    static let backing=Color.white
    // Keep one explicit foreground/background contrast contract.
    static let deep=color(MomentGlassTone.deep)
    static let light=color(MomentGlassTone.light)
    static func darkSurface(_ appearance:HomeAppearance)->Bool {
        appearance.source == .solid && HomeAppearancePalette.dark(appearance.color)
    }
    static func foreground(selected:Bool,darkSurface:Bool)->Color {
        color(MomentGlassTone.foreground(selected:selected,darkSurface:darkSurface))
    }
    static func selection(darkSurface:Bool,reduced:Bool=false)->Color {
        color(MomentGlassTone.background(selected:true,darkSurface:darkSurface)).opacity(reduced ? 1:MomentGlassTone.selectedOpacity)
    }
    static func surface(darkSurface:Bool,reduced:Bool)->Color {
        color(MomentGlassTone.background(selected:false,darkSurface:darkSurface)).opacity(reduced ? 1:MomentGlassTone.inactiveOpacity)
    }
    static func edge(darkSurface:Bool)->Color {
        Color.white.opacity(darkSurface ? 0.48:0.60)
    }
}

struct MomentGlassCapsule:View {
    let active:Bool
    let tint:Color
    let control:Color
    let reducedTransparency:Bool
    var darkSurface=false
    var body:some View {
        Capsule()
            .fill(active ? MomentGlassChrome.selection(darkSurface:darkSurface,reduced:reducedTransparency):
                MomentGlassChrome.surface(darkSurface:darkSurface,reduced:reducedTransparency))
            // The list already shares the scene backdrop. Do not create
            // a separate live blur layer for every scrollable category.
            .overlay {Capsule().strokeBorder(MomentGlassChrome.edge(darkSurface:darkSurface),lineWidth:0.65)}
            .allowsHitTesting(false)
    }
}

// Native glass selection for custom navigation that cannot be replaced by a
// segmented Picker (variable-width collection labels and drag destinations).
// A namespace is owned by each mounted group; only one indicator is active.
// Standard bounded choices should continue to use Picker(.segmented).
struct MomentGlassSelectionGroup<Content:View>:View {
    let nativeGlass:Bool
    let content:(Namespace.ID)->Content
    @Namespace private var selection
    init(nativeGlass:Bool,@ViewBuilder content:@escaping (Namespace.ID)->Content) {
        self.nativeGlass=nativeGlass;self.content=content
    }
    @ViewBuilder var body:some View {
        if #available(iOS 26.0,*),nativeGlass {
            GlassEffectContainer(spacing:8) {content(selection)}
                .environment(\.colorScheme,.light)
        } else {
            content(selection)
        }
    }
}

struct MomentGlassSelectionIndicator:View {
    let tint:Color
    let namespace:Namespace.ID
    let nativeGlass:Bool
    var darkSurface=false
    @Environment(\.accessibilityReduceTransparency) private var reducedTransparency
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @ViewBuilder var body:some View {
        if #available(iOS 26.0, *), nativeGlass, !reducedTransparency {
            Capsule().fill(.clear)
                .glassEffect(.regular.tint(tint.opacity(0.16)), in: .capsule)
                .glassEffectID("moment-selection", in: namespace)
                .transaction { if reducedMotion { $0.animation = nil } }
                .allowsHitTesting(false)
        } else {
            Capsule().fill(MomentGlassChrome.selection(darkSurface:darkSurface,reduced:reducedTransparency))
                .overlay {Capsule().strokeBorder(Color.white.opacity(0.8),lineWidth:0.7)}
                .shadow(color:.black.opacity(reducedTransparency ? 0:0.045),radius:3,y:1)
                .matchedGeometryEffect(id:"moment-selection",in:namespace)
                .transaction {if reducedMotion {$0.animation=nil}}
                .transition(.identity)
                .allowsHitTesting(false)
        }
    }
}

/// Automatic covers are editorial compositions of real saved media, not
/// another collage of four equally prominent stickers. The palette and layout
/// are stable across launches and are shared by shelf and opening flight.
struct NotebookEditorialCover:View {
    let identity:String
    let items:[PersonalLayer]
    let note:String?
    let store:PersonalStore
    private var paletteIndex:Int {
        identity.utf8.reduce(0) { ($0*31+Int($1))%6 }
    }
    var body:some View {
        let palette: [Color] = [
            Color(red:0.85,green:0.89,blue:0.91), Color(red:0.91,green:0.85,blue:0.74),
            Color(red:0.84,green:0.88,blue:0.80), Color(red:0.89,green:0.81,blue:0.77),
            Color(red:0.84,green:0.82,blue:0.85), Color(red:0.78,green:0.85,blue:0.82)
        ]
        let color=palette[paletteIndex]
        let ink=Color(red:0.20,green:0.25,blue:0.24)
        NotebookBindingSurface { size in
            let w=size.width,h=size.height
            ZStack {
                color
                LinearGradient(colors:[.white.opacity(0.20),.clear,.black.opacity(0.035)],
                               startPoint:.topLeading,endPoint:.bottomTrailing)
                if let hero=items.first {
                    if hero.isPhoto {
                        JournalThumbnail(store:store,key:hero.sticker,tier:.medium,showProgress:false) { image in
                            Image(uiImage:image).resizable().scaledToFill()
                        }
                        .frame(width:w,height:h)
                        .clipped()
                    } else {
                        JournalStickerStrip(items:[hero],store:store,contactShadow:false)
                            .frame(width:w*0.72,height:h*0.55)
                            .offset(x:w*0.025,y:-h*0.02)
                    }
                } else if let note,!note.isEmpty {
                    Text(note).font(.system(size:max(8,w*0.075),weight:.regular,design:.serif))
                        .lineLimit(4).multilineTextAlignment(.center)
                        .foregroundStyle(ink.opacity(0.78))
                        .frame(width:w*0.67)
                }
            }
            // No mock embossing or printed decoration; real media leads.
        }
        .accessibilityHidden(true)
    }
}
