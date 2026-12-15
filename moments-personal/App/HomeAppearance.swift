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
    var panelOpacity: Double { calendarPanelOpacity ?? (calendar == .original ? 0.48 : 0) }
    var dayOpacity: Double { calendarDayOpacity ?? (calendar == .original ? 0.40 : calendar == .soft ? 0.21 : 0) }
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
    // Keep the scenery independent of the scroll observer.
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if appearance.source == .photo, let asset = appearance.photo {
                    PaperBackgroundSurface(asset: asset, store: store, image: nil,
                                           play: play, framing: .initial)
                        .frame(width: geometry.size.width * 1.08, height: geometry.size.height * 1.08)
                        .blur(radius: appearance.blur * 0.105)
                    LinearGradient(colors: [Color.white.opacity(0.48),
                                            Color.white.opacity(0.32),
                                            Color.white.opacity(0.28)],
                                   startPoint: .top, endPoint: .bottom)
                } else if appearance.source == .solid {
                    appearance.color.color
                } else {
                    Color(red: 0.997, green: 0.991, blue: 0.979)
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

/// A single physical binding for automatic, material, photo and framed
/// covers. Front artwork is independent of the book's page block, spine,
/// corner geometry and contact shadow; the flight uses this same surface.
struct NotebookBindingSurface<Front:View>:View {
    let front:(CGSize)->Front
    init(@ViewBuilder front:@escaping (CGSize)->Front) {self.front=front}
    var body:some View {
        GeometryReader { geometry in
            let thickness=min(7,max(3,geometry.size.width*0.035))
            let size=CGSize(width:max(1,geometry.size.width-thickness-2),
                            height:max(1,geometry.size.height-thickness-2))
            let radius=min(15,max(8,size.width*0.075))
            let shell=RoundedRectangle(cornerRadius:radius,style:.continuous)
            ZStack(alignment:.topLeading) {
                // Rounded back board and a slightly recessed cream page
                // block: depth comes from physical edges, not a heavy card.
                shell.fill(Color(red:0.40,green:0.37,blue:0.32).opacity(0.58))
                    .frame(width:size.width,height:size.height)
                    .offset(x:thickness,y:thickness+1)
                shell.fill(LinearGradient(colors:[
                    Color(red:0.98,green:0.96,blue:0.90),
                    Color(red:0.84,green:0.80,blue:0.71),
                    Color(red:0.97,green:0.94,blue:0.86)
                ],startPoint:.top,endPoint:.bottom))
                    .overlay {
                        shell.strokeBorder(Color.black.opacity(0.09),lineWidth:0.6)
                    }
                    .frame(width:size.width-1,height:size.height-1)
                    .offset(x:thickness*0.78,y:thickness*0.70)
                front(size)
                    .frame(width:size.width,height:size.height)
                    .overlay(alignment:.leading) {
                        LinearGradient(colors:[.black.opacity(0.23),.white.opacity(0.12),.clear,.black.opacity(0.12),.clear],
                                       startPoint:.leading,endPoint:.trailing)
                            .frame(width:max(8,size.width*0.10))
                            .allowsHitTesting(false)
                    }
                    .overlay {
                        shell.strokeBorder(LinearGradient(colors:[.white.opacity(0.36),.clear,.black.opacity(0.20)],
                                                          startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8)
                            .allowsHitTesting(false)
                    }
                    .clipShape(shell)
            }
            .frame(width:geometry.size.width,height:geometry.size.height,alignment:.topLeading)
            .shadow(color:.black.opacity(0.18),radius:8,x:2,y:7)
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
                    if appearance.source == .photo {
                        LinearGradient(colors:[.black.opacity(0.43),.clear,.black.opacity(0.24)],startPoint:.top,endPoint:.bottom)
                    }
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
                VStack(spacing:4) {
                    if appearance.source == .solid {Spacer(minLength:0)}
                    Text(name)
                        .font(.system(size:w*(appearance.source == .solid ? 0.13:0.11),weight:.medium,design:.serif))
                        .tracking(w*0.012).lineLimit(1).minimumScaleFactor(0.45)
                        .padding(.horizontal,w*0.11)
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

struct AppearanceColorControls: View {
    @Binding var color: JournalRGB
    var swatches=true
    @State private var hex = ""
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            if swatches {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:6),spacing:4) {
                    ForEach(Array(HomeAppearancePalette.colors.enumerated()),id:\.offset) { _,swatch in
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
    let choose:(PaperBackgroundAsset)->Void
    var body:some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing:10) {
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
struct HomeAppearanceEditor: View {
    @ObservedObject var store: PersonalStore
    @State private var draft: HomeAppearance
    @State private var photoItem: PhotosPickerItem?
    @State private var error: String?
    @State private var importing = false
    @State private var pendingScene: AppearanceScene?
    let library: Bool
    let preview: (HomeAppearance) -> AnyView

    init(store: PersonalStore, library: Bool = false, preview: @escaping (HomeAppearance) -> AnyView) {
        self.store = store
        self.library = library
        self.preview = preview
        _draft = State(initialValue: (library ? store.notebook.libraryAppearance : store.notebook.homeAppearance) ?? HomeAppearance())
    }

    var body: some View {
        Form {
            Section {
                preview(draft)
                    .background { HomeAppearanceSurface(appearance: draft, store: store, play: false) }
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                Picker(studioText("背景", "Background"), selection: $draft.source) {
                    Text(studioText("原始", "Original")).tag(HomeBackgroundSource.original)
                    Text(studioText("纯色", "Color")).tag(HomeBackgroundSource.solid)
                    if draft.photo != nil {
                        Text(studioText("照片", "Photo")).tag(HomeBackgroundSource.photo)
                    }
                }.pickerStyle(.segmented)
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(studioText("选择背景照片", "Choose background photo"), systemImage: "photo")
                }.disabled(importing || pendingScene != nil)
                if importing { ProgressView() }
                if draft.source == .photo {
                    HStack {
                        Text(studioText("柔焦", "Soft focus"))
                        Slider(value: $draft.blur, in: 0...100)
                        Text("\(Int(draft.blur))").monospacedDigit().font(.caption)
                    }
                }
                if draft.source != .original {
                    AppearanceColorMaterialControls(color: $draft.color, material: $draft.material)
                }
            }
            Section(studioText("实景背景 · 22款", "Real scenery · 22 photos")) {
                AppearanceScenePicker(disabled:importing || pendingScene != nil,pendingID:pendingScene?.id) { pendingScene=$0 }
            }
            if !store.reusableAppearancePhotos.isEmpty {
                Section(studioText("我的背景","My backgrounds")) {
                    SavedAppearancePhotoStrip(store:store,selected:draft.source == .photo ? draft.photo:nil,disabled:importing || pendingScene != nil) {asset in
                        draft.photo=asset;draft.sceneID=nil;draft.source = .photo
                    }
                }
            }
            if !library { Section(studioText("日历与动效", "Calendar & motion")) {
                Picker(studioText("日历样式", "Calendar style"), selection: $draft.calendar) {
                    Text(studioText("原始", "Original")).tag(HomeCalendarStyle.original)
                    Text(studioText("无框", "Plain")).tag(HomeCalendarStyle.plain)
                    Text(studioText("柔格", "Soft grid")).tag(HomeCalendarStyle.soft)
                    Text(studioText("细线", "Fine lines")).tag(HomeCalendarStyle.lines)
                }
                .onChange(of: draft.calendar) { _, _ in
                    draft.calendarPanelOpacity = nil; draft.calendarDayOpacity = nil
                }
                Picker(studioText("日期形状", "Day shape"), selection: Binding(get: { draft.dayShape }, set: { draft.calendarDayShape = $0 })) {
                    Text(studioText("圆形", "Circle")).tag(HomeDayShape.circle)
                    Text(studioText("圆角", "Rounded")).tag(HomeDayShape.rounded)
                    Text(studioText("方格", "Square")).tag(HomeDayShape.square)
                }
                LabeledContent(studioText("日历背景", "Calendar background")) {
                    Slider(value: Binding(get: { draft.panelOpacity }, set: { draft.calendarPanelOpacity = $0 }), in: 0...1)
                }
                LabeledContent(studioText("日期背景", "Day background")) {
                    Slider(value: Binding(get: { draft.dayOpacity }, set: { draft.calendarDayOpacity = $0 }), in: 0...1)
                }
                Toggle(studioText("空间动效", "Spatial motion"), isOn: $draft.motion)
            } }
            if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
        }
        .navigationTitle(library ? studioText("贴纸页外观", "Sticker appearance") : studioText("首页外观", "Home appearance"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: draft) {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled else { return }
            save()
        }
        .task(id: photoItem) {
            guard let item = photoItem else { return }
            importing = true
            defer { importing = false }
            do {
                guard let bytes = try await item.loadTransferable(type: Data.self), !Task.isCancelled else { return }
                draft = try store.importHomeAppearancePhoto(bytes, draft: draft, library: library)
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
                draft=try store.importHomeAppearancePhoto(data,draft:draft,library:library,sceneID:scene.id)
                error=nil
            } catch {if !Task.isCancelled {self.error=studioText("背景下载失败，请检查网络后重试。","Could not download background. Try again online.")}}
        }
        .onDisappear { save() }
    }

    private func save() {
        guard draft.valid, draft != ((library ? store.notebook.libraryAppearance : store.notebook.homeAppearance) ?? HomeAppearance()) else { return }
        do { try store.setHomeAppearance(draft, library: library); error = nil }
        catch { self.error = studioText("外观未保存，请重试。", "Appearance could not be saved.") }
    }
}

@MainActor
struct NotebookCoverAppearanceEditor: View {
    @ObservedObject var store: PersonalStore
    let ref: NotebookRef
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NotebookCoverAppearance
    @State private var photoItem: PhotosPickerItem?
    @State private var error: String?
    @State private var importing = false
    @State private var pendingScene: AppearanceScene?
    @State private var pendingCover: CoverStylePreset?

    init(store: PersonalStore, ref: NotebookRef) {
        self.store = store
        self.ref = ref
        _draft = State(initialValue: store.notebook.notebookCoverAppearances?[ref.id] ?? NotebookCoverAppearance())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        if draft.source == .automatic {
                            Text(store.bookName(ref)).font(.system(.title2, design: .serif))
                                .frame(width: 112, height: 150)
                                .background(store.notebook.theme.tint, in: RoundedRectangle(cornerRadius: 9))
                        } else {
                            NotebookMaterialCover(appearance: draft, name: store.bookName(ref), store: store)
                                .frame(width: 112, height: 150)
                        }
                        Spacer()
                    }.padding(.vertical, 8)
                    Picker(studioText("封面", "Cover"), selection: $draft.source) {
                        Text(studioText("原始", "Original")).tag(NotebookCoverSource.automatic)
                        Text(studioText("纯色", "Color")).tag(NotebookCoverSource.solid)
                        if draft.photo != nil {
                            Text(studioText("照片", "Photo")).tag(NotebookCoverSource.photo)
                            Text(studioText("相框", "Framed")).tag(NotebookCoverSource.framed)
                        }
                    }.pickerStyle(.segmented)
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(studioText("选择封面照片", "Choose cover photo"), systemImage: "photo")
                    }.disabled(importing || pendingScene != nil || pendingCover != nil)
                    if importing { ProgressView() }
                    if draft.source != .automatic {
                        AppearanceColorMaterialControls(color: $draft.color, material: $draft.material)
                    }
                }
                Section(studioText("经典封面", "Classic bindings")) {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible()),count:3),spacing:12) {
                        ForEach(CoverStylePreset.all) { preset in
                            Button {
                                if preset.sceneID != nil { pendingCover=preset }
                                else { draft=preset.appearance(from:draft);save() }
                            } label: {
                                VStack(spacing:5) {
                                    CoverPresetSwatch(preset:preset,name:store.bookName(ref),store:store)
                                    Text(preset.name).font(.caption2).lineLimit(1)
                                    if pendingCover?.id==preset.id { ProgressView().controlSize(.small) }
                                }
                            }.buttonStyle(.plain).disabled(importing || pendingScene != nil || pendingCover != nil)
                            .accessibilityIdentifier("cover-preset-"+preset.id)
                        }
                    }
                }
                Section(studioText("实景封面 · 22款", "Photo covers · 22 photos")) {
                    AppearanceScenePicker(disabled:importing || pendingScene != nil || pendingCover != nil,pendingID:pendingScene?.id) { pendingScene=$0 }
                }
                if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle(studioText("手帐封面", "Notebook cover"))
            .navigationBarTitleDisplayMode(.inline)
             .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { save(); dismiss() }.disabled(importing || pendingScene != nil || pendingCover != nil) } }
        }
        .task(id: draft) {
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled else { return }
            save()
        }
        .task(id: photoItem) {
            guard let item = photoItem else { return }
            importing = true
            defer { importing = false }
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

    private func save() {
        guard draft.valid, draft != (store.notebook.notebookCoverAppearances?[ref.id] ?? NotebookCoverAppearance()) else { return }
        do { try store.setNotebookCoverAppearance(draft, for: ref); error = nil }
        catch { self.error = studioText("封面未保存，请重试。", "Cover could not be saved.") }
    }
}
