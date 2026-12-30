import SwiftUI
import UIKit

enum EditorV3Section: String, Hashable {
    case font = "Font", color = "Color", style = "Style", layout = "Layout"
    case textErase = "Text eraser", textPreset = "Text presets", stickerErase = "Sticker eraser"
    var isErase:Bool {self == .textErase || self == .stickerErase}
    case studio = "Presets"
    case pageStyle = "Page style", pageLayout = "Page layout", pageMotion = "Page motion"
    case outline = "Outline", effect = "Effect", flip = "Flip", material = "Material"
    case shape = "Shape", frame = "Frame", adjust = "Adjust", paper = "Paper", layers = "Layers"
    case decorLibrary = "Decor", decorStyle = "Decoration style", decorStroke = "Stroke", decorSize = "Size"
}

/// Local editor proposals; intentionally independent of durable storage and
/// capture routing. Reset on route changes, never persisted in a notebook.
struct EditorV3Session {
    var editorInspector: EditorV3Section?
    var inspectorProposal: PersonalLayer?
    var inspectorBaseline:PersonalLayer?
    var inspectorDay:String?
    mutating func discardProposal(){inspectorProposal=nil;inspectorBaseline=nil;inspectorDay=nil;inspectorFailed=false}
    var inspectorFailed = false
    var inspectorReveal = UUID()
    var primaryStyleTemplate: PersonalLayer?
    var cropOriginal: PersonalLayer?
    var cropDay:String?
    var cropDraft: PersonalLayer?
    var cropInitialDraft:PersonalLayer?
    var cropKeepsFrame=false
    var cropGestureStart: PersonalLayer?
    var cropDisplayWindow: PhotoCrop?
    var cropGestureWindow: PhotoCrop?
    var cropSaveFailed=false

    mutating func cancelCrop() {
        cropOriginal = nil
        cropDay=nil
        cropDraft = nil
        cropInitialDraft=nil
        cropKeepsFrame=false
        cropGestureStart = nil
        cropDisplayWindow = nil
        cropGestureWindow = nil
        cropSaveFailed=false
    }
    mutating func reset() {
        self = Self()
    }
}

struct EditorV3Surface {
    let theme: PaperTheme
    let finish: PaperFinish
    // The existing reader's ivory + 10% browse tint, flattened to one
    // opaque color. Never derive editor chrome from the user's artwork.
    static let workspace = Color(red:0.997*0.9+155.0/255*0.1,
                                 green:0.991*0.9+149.0/255*0.1,
                                 blue:0.979*0.9+138.0/255*0.1)
    var paper: Color { Self.workspace }
    func chrome(corner: CGFloat) -> some View { EditorV3Chrome(surface:self,corner:corner) }
}

private struct EditorV3Chrome: View {
    let surface: EditorV3Surface
    let corner: CGFloat
    var body: some View {
        // A quiet, opaque drawer one tonal step away from the workbench.
        // No artwork-dependent blur or stacked borders during a gesture.
        RoundedRectangle(cornerRadius:corner,style:.continuous)
            .fill(surface.paper)
            .overlay {
                RoundedRectangle(cornerRadius:corner,style:.continuous)
                    .fill(surface.theme.ink.opacity(0.045))
            }
    }
}

/// Primary and independent note fields retain their storage/focus bindings but
/// use a single typography and selection presentation.
struct EditorV3TextInputStyle: ViewModifier {
    let layer: PersonalLayer
    let unit: CGFloat
    let active: Bool
    let ink: Color
    var showArtwork = false
    var grade:ArtStudioColorGrade?=nil
    func body(content: Content) -> some View {
        content
            .font(layer.noteFont(size:layer.noteSize*layer.displayScale*unit))
            .foregroundStyle(showArtwork ? Color.clear : (grade?.transformedColor(layer.noteColor) ?? layer.noteColor))
            .underline(layer.underlined == true, pattern: .solid)
            .tracking((layer.letterSpacing ?? 0)*layer.displayScale*unit)
            .lineSpacing((layer.lineSpacing ?? 0)*layer.displayScale*unit)
            .multilineTextAlignment(layer.noteTextAlignment)
            .shadow(color:!showArtwork && layer.textEffects.shadow>0 ? .black.opacity(0.28):.clear,
                    radius:layer.textEffects.shadow*unit*layer.displayScale/2,y:layer.textEffects.shadow*unit*layer.displayScale/2)
            .background(showArtwork ? Color.clear : (layer.highlight.map { (grade?.transformedColor($0.color) ?? $0.color).opacity(0.35) } ?? .clear))
            .modifier(JournalTextBackground(layer:layer,unit:unit,showArtwork:showArtwork,grade:grade))

    }
}

struct EditorV3DockGlyph: View {
    let icon: String
    let title: String
    let active: Bool
    let ink: Color
    var body: some View {
        VStack(spacing: 3) {
            MomentIcon(icon, size: 22)
                .frame(height: 24)
            Text(MomentL10n.text(title)).font(.system(size: 10, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(ink)
        .frame(minWidth: 44, minHeight: 49)
        .background(active ? ink.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 13))
        .contentShape(Rectangle())
    }
}

struct EditorV3Panel<Content: View>: View {
    let title: String
    let surface: EditorV3Surface
    let close: () -> Void
    var compactContent:Bool=false
    // Only drawers with intrinsically sized content opt in. Legacy fixed
    // text/style workspaces keep their existing heights and touch targets.
    var compactContentLimit:CGFloat?=nil
    var advance: (() -> Void)? = nil
    var textInspector:Bool=false
    var fixedTextTabs:Bool=false
    var textWorkspaceHeight:CGFloat?=nil
    var confirmClose:Bool=false
    var cancel:(()->Void)?=nil
    var cancelImmediately=false
    @ViewBuilder let content: () -> Content
    @State private var confirmDiscard=false
    @State private var compactMeasuredHeight:CGFloat=0
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var panelHeight:CGFloat {
        if textInspector {
            let preferred:CGFloat=typeSize.isAccessibilitySize ? 340:300
            guard let height=textWorkspaceHeight,height>100 else{return preferred}
            return min(preferred,max(150,height*0.43))
        }
        return typeSize.isAccessibilitySize ? 224:192
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if compactContent {
                // Do not attach an identifier to the container: SwiftUI
                // propagates it to descendant controls, shadowing Apply/Cancel.
                // The 44pt category and footer rows leave enough room for a full
                // channel row and slider; keep one fixed height across categories.
                if let limit=compactContentLimit {
                    ScrollView {
                        VStack(alignment:.leading,spacing:3) {content()}
                            .frame(maxWidth:.infinity,alignment:.leading)
                            .fixedSize(horizontal:false,vertical:true)
                            .onGeometryChange(for:CGFloat.self) {proxy in
                                ceil(proxy.size.height)
                            } action:{height in
                                guard height.isFinite,height>0,abs(height-compactMeasuredHeight)>=1 else{return}
                                compactMeasuredHeight=height
                            }
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .frame(height:min(limit,max(44,compactMeasuredHeight>0 ? compactMeasuredHeight:120)))
                    .animation(JournalMotion.panel(reduced:reduceMotion),value:compactMeasuredHeight)
                } else {
                    content().frame(height:panelHeight)
                }
            } else {
            HStack {
                if cancel != nil {
                    Button {if cancelImmediately {cancel?()} else {confirmDiscard=true}} label: {
                        Image(systemName:"xmark").font(.system(size:11,weight:.semibold)).frame(width:44,height:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text(cancelImmediately ? "Cancel":"Discard text edits"))
                        .accessibilityIdentifier(cancelImmediately ? "editor-eraser-cancel":"editor-text-discard")
                }
                Text(MomentL10n.text(title)).font(.system(size: 13, weight: .semibold))
                    .accessibilityIdentifier("editor-inspector-" + title)
                Spacer()
                if let advance {
                    Button(StudioTool.style.title+"  ›",action:advance)
                        .font(.subheadline.weight(.medium)).frame(minHeight:44)
                        .accessibilityIdentifier("studio-next")
                }
                Button(action: close) {
                    Image(systemName: confirmClose ? "checkmark":"xmark").font(.system(size: 11, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel((confirmClose ? "Done ":"Close ") + title)
            }
            // Keep the text category strip fixed; only the parameter area
            // scrolls. This is particularly important on small devices.
            if fixedTextTabs {
                VStack(alignment:.leading,spacing:3) {content()}
                    .frame(maxWidth:.infinity,alignment:.leading)
                    .frame(height:max(80,panelHeight-47),alignment:.top)
            } else {
            ScrollView {
                    VStack(alignment: .leading, spacing: 3) { content() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(height: max(80,panelHeight-47))
            }
            }
        }
        .padding(.horizontal, 12).padding(.bottom, 8)
        .foregroundStyle(surface.theme.ink)
        .background { surface.chrome(corner: 20).allowsHitTesting(false) }
        .confirmationDialog(MomentL10n.text("Discard text edits?"),isPresented:$confirmDiscard,titleVisibility:.visible) {
            Button(MomentL10n.text("Discard"),role:.destructive){cancel?()}
            Button(MomentL10n.text("Keep editing"),role:.cancel){}
        }
    }
}

struct JournalPaperColorSource {
    let still:UIImage
    var motion:(@MainActor (Double) async throws -> UIImage)?=nil
    var motionDuration:(@MainActor () async throws -> Double)?=nil
}

@MainActor
struct EditorV3Inspector: View {
    let section: EditorV3Section
    let layer: PersonalLayer
    let store: PersonalStore
    let ink: Color
    let change: (PersonalLayer) -> Bool
    let preview: (PersonalLayer) -> Void
    let finish: () -> Bool
    let discard: () -> Void
    var comparePhoto:(Bool)->Void={_ in}
    var componentText:Binding<String>?=nil
    var openTextErase:()->Void={}
    var colorPaper:(() throws -> JournalPaperColorSource)?=nil
    private struct PaperColorRequest:Identifiable {
        let id=UUID()
        let source:JournalPaperColorSource
        let baseline:PersonalLayer
        let mutate:(inout PersonalLayer,JournalRGB)->Void
    }
    @State private var paperColorRequest:PaperColorRequest?
    @State private var paperColorError=false
    @GestureState private var comparingPhoto=false
    @AppStorage("moments.photo.filter-recent.v1") private var recentFilters=""
    @State private var showRecentFilters=false
    @State private var subtab = 0
    @State private var materialEffectTab=false
    @AppStorage("moments.editor.text-style-tab.v2") private var textStyleTab = 0
    @Environment(\.accessibilityReduceMotion) private var textReduceMotion
    @State private var photoGradeChannel:JournalGradeChannel = .brightness
    @AppStorage("moments.photo.filter-favorites.v1") private var favoriteFilters = ""
    @State private var showFavoriteFilters=false
    @State private var fontSearch = ""
    @State private var textFontShelf="Curated"
    @State private var fontFilter = "Curated"
    @State private var fontShelf:JournalDeviceFonts.Shelf = .everyday
    @State private var showDeviceFonts = false
    @AppStorage("moments.editor.recent-fonts") private var recentFontData = Data()
    @AppStorage("moments.editor.favorite-fonts") private var favoriteFontData = Data()
    @State private var activeSlider: String?
    @State private var sliderTouches: Set<String> = []
    @State private var sliderCommitTask:Task<Void,Never>?
    @State private var sliderCommitToken:UUID?
    @State private var pendingShape: JournalPhotoShape?
    @State private var customContourOpen=false
    @State private var contourCommitted=false
    @State private var customColor: Color = .white
    @State private var customColorMutation: ((inout PersonalLayer, JournalRGB) -> Void)?
    @State private var customColorBaseline: PersonalLayer?
    @State private var customColorApplied = false
    @State private var customHex = ""
    @State private var customColorTitle = "Custom color"
    @State private var customColorOpen = false
    @AppStorage("moments.editor.recent-colors") private var recentColorData = Data()
    private var paletteColors: [JournalRGB] { JournalColorPalette.colors(recentColorData) }
    private func remember(_ color: JournalRGB) {
        recentColorData=JournalColorPalette.remember(color,in:recentColorData)
    }

    /// SwiftUI sliders can deliver a final value after the tracking-ended
    /// callback, and accessibility adjustments may not start tracking at all.
    /// Stage every value and finalize once after the final callback, never
    /// create an undo record per tick.
    @discardableResult private func flushSlider()->Bool {
        sliderCommitTask?.cancel();sliderCommitTask=nil;sliderCommitToken=nil
        activeSlider=nil
        return finish()
    }
    private func scheduleSliderCommit(_ key:String) {
        sliderCommitTask?.cancel()
        let token=UUID();sliderCommitToken=token
        sliderCommitTask=Task { @MainActor in
            try? await Task.sleep(nanoseconds:120_000_000)
            guard !Task.isCancelled,sliderCommitToken==token,activeSlider==key,
                  !sliderTouches.contains(key) else{return}
            _ = flushSlider()
        }
    }
    private func set(_ update: (inout PersonalLayer) -> Void) {
        guard activeSlider==nil || flushSlider() else{return}
        var next = layer; update(&next); _ = change(next)
    }
    private func knob(_ title: String, value: Double, range: ClosedRange<Double>, step: Double = 0.01,
                      setValue: @escaping (inout PersonalLayer, Double) -> Void) -> some View {
        let category=section == .style && layer.isText ? textStyleTab : subtab
        let key="\(category)/\(title)"
        return HStack(spacing: 8) {
            Text(MomentL10n.text(title)).font(.caption).frame(minWidth: 55, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { v in
                if let previous=activeSlider,previous != key {
                    guard !sliderTouches.contains(previous),flushSlider() else{return}
                }
                // A setter without a touch begin is an accessibility/keyboard
                // adjustment. It uses the same transient draft.
                activeSlider=key
                var next=layer;setValue(&next,v);preview(next)
                if !sliderTouches.contains(key) {scheduleSliderCommit(key)}
            }), in: range, step: step, onEditingChanged: { active in
                if active {
                    if let previous=activeSlider,previous != key {
                        guard !sliderTouches.contains(previous),flushSlider() else{return}
                    }
                    sliderCommitTask?.cancel();sliderCommitTask=nil;sliderCommitToken=nil
                    sliderTouches.insert(key);activeSlider=key
                } else {
                    sliderTouches.remove(key)
                    if activeSlider==key {scheduleSliderCommit(key)}
                }
            })
            .tint(ink).accessibilityLabel(MomentL10n.text(title))
            if title == studioText("强度","Strength") && (section == .material || section == .effect && materialEffectTab) {
                Text("\(Int(value.rounded()))%").font(.caption.monospacedDigit()).frame(width:42,alignment:.trailing)
                    .foregroundStyle(.secondary)
            } else if layer.isText {
                Text(title == "Opacity" ? "\(Int((value*100).rounded()))%":title == "Angle" ? "\(Int(value.rounded()))°":String(format:step>=1 ? "%.0f":"%.1f",value))
                    .font(.caption.monospacedDigit()).frame(width:42,alignment:.trailing)
                    .foregroundStyle(.secondary)
            }
        }.frame(minHeight: 38)
            .onDisappear {
                sliderTouches.remove(key)
                if activeSlider==key {_ = flushSlider()}
            }
    }
    @ViewBuilder private var materialControls:some View {
        JournalMaterialPresets(value:layer.material,ink:ink) { preset in
            set {$0.material=preset.map{JournalMaterial(preset:$0,strength:layer.material?.strength ?? 0.6)}}
        }
        if let value=layer.material {
            knob(studioText("强度","Strength"),value:value.strength*100,range:0...100,step:1) {
                $0.material=JournalMaterial(preset:value.preset,strength:$1/100)
            }
        }
    }
    private func chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(MomentL10n.text(label)).font(.system(size: 12, weight: selected ? .semibold : .regular))
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? ink.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
    private func swatches(selected: JournalRGB?, allowNone: Bool = false,
                          update: @escaping (inout PersonalLayer,JournalRGB?) -> Void) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing:0) {
                if allowNone {
                    Button { set { value in update(&value,nil) } } label: { Image(systemName:"nosign").frame(width:44,height:44).background(selected == nil ? ink.opacity(0.12):.clear,in:Circle()) }
                        .buttonStyle(.plain).accessibilityLabel("None").accessibilityAddTraits(selected == nil ? .isSelected:[])
                }
                // Text color tools stay reachable without scrolling past recent colors.
                if layer.isText {swatchTools(selected:selected,update:update)}
                ForEach(paletteColors.indices,id:\.self) { index in
                    let color=paletteColors[index]
                    Button {
                        guard activeSlider==nil || flushSlider() else{return}
                        var next = layer
                        update(&next, color)
                        if next == layer || change(next) { remember(color) }
                    } label: {
                        Circle().fill(color.color).frame(width:25,height:25)
                            .overlay { Circle().strokeBorder(ink.opacity(0.24),lineWidth:0.8) }
                            .overlay { if selected == color { Circle().strokeBorder(ink,lineWidth:2).padding(-3) } }
                            .frame(width:44,height:44)
                    }.buttonStyle(.plain).accessibilityLabel("Color \(index+1)")
                        .accessibilityAddTraits(selected == color ? .isSelected : [])
                }
                if !layer.isText {swatchTools(selected:selected,update:update)}
            }
        }.scrollIndicators(.hidden)
            .accessibilityIdentifier(layer.isText ? "text-paper-color-swatches":"editor-color-swatches")
    }
    @ViewBuilder private func swatchTools(selected:JournalRGB?,
                                          update:@escaping (inout PersonalLayer,JournalRGB?) -> Void) -> some View {
        editorColorButton("Custom color",selected:selected ?? JournalRGB(color:ink) ?? JournalRGB(r:0.18,g:0.17,b:0.16)) { value,rgb in
            update(&value,rgb)
        }
        if let colorPaper,layer.isText {
            Button {
                guard flushSlider() else{return}
                do {
                    let source=try colorPaper()
                    paperColorRequest=PaperColorRequest(source:source,baseline:layer,mutate:{value,rgb in update(&value,rgb)})
                } catch {paperColorError=true}
            } label: {
                Image(systemName:"eyedropper").font(.system(size:20)).frame(width:44,height:44)
            }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text("Pick color from paper"))
                .accessibilityIdentifier("text-paper-color-picker")
        }
    }
    private func editorColorButton(_ title:String,selected:JournalRGB,
                                   update:@escaping (inout PersonalLayer,JournalRGB) -> Void) -> some View {
        Button {
            guard finish() else { return }
            customColorBaseline=layer
            customColorMutation=update
            customColorApplied=false
            customColor=selected.color
            customHex=hex(selected)
            customColorTitle=title
            customColorOpen=true
        } label: {
            Circle().strokeBorder(AngularGradient(colors:[.red,.orange,.yellow,.green,.cyan,.blue,.purple,.red],center:.center),lineWidth:3)
                .frame(width:28,height:28)
                .overlay { Circle().fill(selected.color).padding(6) }
                .frame(width:44,height:44)
        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text(title))
    }
    private func stageColor(_ color:JournalRGB) {
        guard var next=customColorBaseline,let mutate=customColorMutation else { return }
        mutate(&next,color)
        preview(next)
    }
    private func hex(_ value:JournalRGB)->String { JournalColorPalette.hex(value) }
    private func parseHex(_ value:String)->JournalRGB? { JournalColorPalette.parse(value) }
    private func sample(_ value: PersonalLayer, label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                if value.isEmptyPhotoFrame {
                    PaperObjectArt(layer:value,image:nil,unit:0.25).frame(width:44,height:36)
                } else {
                JournalThumbnail(store: store, key: value.sticker, tier: .small, showProgress: false) { image in
                    let size = value.logicalSize(aspect: image.size.width/max(1,image.size.height))
                    let unit = min(38/max(1,size.width), 34/max(1,size.height))
                    PaperObjectArt(layer: value, image: image, unit: unit)
                        .frame(width:size.width*unit,height:size.height*unit)
                        .frame(width:44,height:36)
                }.frame(width:44,height:36)
                }
                Text(MomentL10n.text(label)).font(.system(size:9)).lineLimit(1)
            }
            .padding(2)
            .frame(minWidth:48,minHeight:44)
            .background(selected ? ink.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text(label)).accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("editor-sample-" + label)
    }

    var body: some View {
        VStack(spacing: 3) {
            switch section {
            case .textErase,.stickerErase: EmptyView()
            case .textPreset: textPresetStrip
            case .font: textFontControls
            case .color:
                if let decor=layer.decoration, decor.kitComponentSpec?.family == .palette, let colors=decor.kitColors {
                    HStack {
                        ForEach(colors.indices,id:\.self) { index in
                            Button { subtab=index } label: {
                                Circle().fill(colors[index].color).frame(width:25,height:25)
                                    .overlay { if min(subtab,2) == index { Circle().strokeBorder(.white,lineWidth:2).padding(2) } }
                                    .frame(width:44,height:44)
                            }.buttonStyle(.plain).accessibilityLabel("Palette color \(index+1)")
                        }
                    }
                    swatches(selected:colors[min(subtab,2)]) { value,color in
                        if let color, var palette=value.decoration?.kitColors, palette.count==3 {
                            palette[min(subtab,2)]=color
                            value.decoration?.kitColors=palette
                        }
                    }
                } else if let decor=layer.decoration, decor.kitComponentSpec?.colorEditable == true {
                    HStack {
                        chip("Foreground",selected:subtab != 1) { subtab=0 }
                        chip("Background",selected:subtab == 1) { subtab=1 }
                    }
                    if subtab == 1 {
                        swatches(selected:decor.kitBackground,allowNone:true) { value,color in value.decoration?.kitBackground=color }
                    } else {
                        swatches(selected:decor.color) { value,color in if let color { value.decoration?.color=color } }
                    }
                } else if layer.decoration?.isKitComponentFixedColor == true {
                    EmptyView()
                } else if layer.decoration?.isKitVector == true {
                    if layer.decoration?.canTintKit == true {
                        swatches(selected:layer.decoration?.kitTint,allowNone:true) { value,color in value.decoration?.kitTint=color }
                    }
                } else if layer.isDecoration {
                    swatches(selected:layer.decoration?.color) { value,color in if let color { value.decoration?.color=color } }
                } else {
                swatches(selected:layer.customInk ?? JournalRGB(color:layer.noteColor)) { value,color in value.customInk=color }
                }
            case .style:
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                    HStack(spacing:4) {
                        ForEach(Array(["Text","Outline","Shadow","Glow","Background","Align","Eraser"].enumerated()),id:\.offset) { index,title in
                            Button { if finish() { if index == 6 {openTextErase()} else {textStyleTab=index} } } label: {
                                VStack(spacing:3) {
                                    Image(systemName:["textformat","circle.dashed","square.on.square","sun.max","rectangle.fill","text.alignleft","eraser"][index])
                                        .font(.system(size:16))
                                    Text(MomentL10n.text(index == 1 ? "Text outline":title)).font(.system(size:11,weight:textStyleTab == index ? .semibold:.regular)).lineLimit(1)
                                }.padding(.horizontal,7).frame(minWidth:44,minHeight:44)
                                    .background(textStyleTab == index ? ink.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:9))
                                    .animation(JournalMotion.local(reduced:textReduceMotion),value:textStyleTab == index)
                            }.buttonStyle(.plain).accessibilityAddTraits(textStyleTab == index ? .isSelected:[])
                                .accessibilityIdentifier("text-style-tab-"+title).id(index)
                        }
                    }
                    }.scrollIndicators(.visible).accessibilityIdentifier("editor-text-style-tabs")
                    .onAppear {proxy.scrollTo(min(5,max(0,textStyleTab)),anchor:.center)}
                    .onChange(of:textStyleTab) {_,value in
                        withAnimation(JournalMotion.local(reduced:textReduceMotion)) {
                            proxy.scrollTo(min(5,max(0,value)),anchor:.center)
                        }
                    }
                }
                ScrollView {
                  VStack(spacing:3) {
                  switch min(5,max(0,textStyleTab)) {
                case 1:
                    swatches(selected:layer.textEffects.hasStroke ? layer.textEffects.strokeColor ?? JournalRGB(r:1,g:1,b:1) : nil,allowNone:true) { v,c in
                        v.changeTextEffects { e in e.strokeEnabled=c != nil; if let c { if e.strokeColor == nil && e.stroke == 0 { e.stroke=0.75 }; e.strokeColor=c } }
                    }
                    let enabled=layer.textEffects.hasStroke
                    Group {
                        knob("Width",value:layer.textEffects.stroke,range:0...3,step:0.25){v,x in v.changeTextEffects{$0.stroke=x}}
                        knob("Opacity",value:layer.textEffects.strokeOpacity ?? 1,range:0...1,step:0.05){v,x in v.changeTextEffects{$0.strokeOpacity=x}}
                    }.disabled(!enabled).opacity(enabled ? 1:0.45)
                    if !enabled {Text(MomentL10n.text("Choose a color")).font(.caption).foregroundStyle(.secondary)}
                case 2:
                    swatches(selected:layer.textEffects.hasShadow ? layer.textEffects.shadowColor ?? JournalRGB(r:0,g:0,b:0) : nil,allowNone:true) { v,c in
                        v.changeTextEffects { e in e.shadowEnabled=c != nil; if let c { if e.shadowColor == nil && e.shadow == 0 { e.shadow=4 }; e.shadowColor=c } }
                    }
                    Group {
                        knob("Opacity",value:layer.textEffects.shadowOpacity ?? 0.28,range:0...1,step:0.05){v,x in v.changeTextEffects{$0.shadowOpacity=x}}
                        knob("Blur",value:layer.textEffects.shadow,range:0...8,step:0.5){v,x in v.changeTextEffects{$0.shadow=x}}
                        knob("Angle",value:layer.textEffects.shadowAngle ?? 90,range:0...360,step:1){v,x in v.changeTextEffects{$0.shadowAngle=x}}
                        knob("Distance",value:layer.textEffects.shadowDistance ?? layer.textEffects.shadow/2,range:0...16,step:0.5){v,x in v.changeTextEffects{$0.shadowDistance=x}}
                    }.disabled(!layer.textEffects.hasShadow).opacity(layer.textEffects.hasShadow ? 1:0.45)
                    if !layer.textEffects.hasShadow {Text(MomentL10n.text("Choose a color")).font(.caption).foregroundStyle(.secondary)}
                case 3:
                    swatches(selected:layer.textEffects.glowEnabled == true ? layer.textEffects.glowColor ?? JournalRGB(r:1,g:1,b:1) : nil,allowNone:true) { v,c in
                        v.changeTextEffects { e in e.glowEnabled=c != nil; if let c { e.glowColor=c; if e.glowWidth == nil { e.glowWidth=2 }; if e.glowBlur == nil { e.glowBlur=3 } } }
                    }
                    Group {
                        knob("Opacity",value:layer.textEffects.glowOpacity ?? 0.6,range:0...1,step:0.05){v,x in v.changeTextEffects{$0.glowOpacity=x}}
                        knob("Width",value:layer.textEffects.glowWidth ?? 2,range:0...8,step:0.5){v,x in v.changeTextEffects{$0.glowWidth=x}}
                        knob("Blur",value:layer.textEffects.glowBlur ?? 3,range:0...8,step:0.5){v,x in v.changeTextEffects{$0.glowBlur=x}}
                    }.disabled(layer.textEffects.glowEnabled != true).opacity(layer.textEffects.glowEnabled == true ? 1:0.45)
                    if layer.textEffects.glowEnabled != true {Text(MomentL10n.text("Choose a color")).font(.caption).foregroundStyle(.secondary)}
                case 4:
                    swatches(selected:layer.textEffects.backgroundEnabled == false ? nil:layer.textBackground,allowNone:true) { v,c in
                        let first=v.textBackground == nil
                        let size=v.noteSize
                        if let c { v.textBackground=c }
                        v.changeTextEffects { e in
                            e.backgroundEnabled=c != nil
                            if c != nil && first { e.padding=min(8,size*0.2);e.corner=min(10,size*0.28) }
                        }
                    }
                    let enabled=layer.textBackground != nil && layer.textEffects.backgroundEnabled != false
                    Group {
                        knob("Opacity",value:layer.textEffects.opacity,range:0...1,step:0.05){v,x in v.changeTextEffects{$0.opacity=x}}
                        knob("Corners",value:layer.textEffects.corner,range:0...24,step:1){v,x in v.changeTextEffects{$0.corner=x}}
                        knob("Padding",value:layer.textEffects.padding,range:0...16,step:1){v,x in v.changeTextEffects{$0.padding=x}}
                    }.disabled(!enabled).opacity(enabled ? 1:0.45)
                    if !enabled {Text(MomentL10n.text("Choose a color")).font(.caption).foregroundStyle(.secondary)}
                case 5: textAlignmentControls
                default:
                    swatches(selected:layer.customInk ?? JournalRGB(color:layer.noteColor)) { v,c in v.customInk=c }
                    HStack {
                        chip("Bold",selected:layer.bold == true) { set { $0.bold = !($0.bold ?? false) } }
                        chip("Italic",selected:layer.italic == true) { set { $0.italic = !($0.italic ?? false) } }
                        chip("Underline",selected:layer.underlined == true) { set { $0.underlined = !($0.underlined ?? false) } }
                        chip("Strike",selected:layer.struckThrough == true) { set { $0.struckThrough = !($0.struckThrough ?? false) } }
                    }
                    knob("Opacity",value:layer.textEffects.glyphOpacity ?? 1,range:0...1,step:0.05){v,x in v.changeTextEffects{$0.glyphOpacity=x}}
                    knob("Size",value:layer.noteSize,range:layer.noteSizeRange,step:1){v,x in v.resizeTextFont(x)}
                  }
                  }.frame(maxWidth:.infinity,alignment:.topLeading)
                }.scrollIndicators(.visible).accessibilityIdentifier("editor-text-style-controls").id(textStyleTab)
            case .layout: textAlignmentControls
            case .outline:
                ScrollView(.horizontal) {
                    HStack(spacing:4) {
                        ForEach(StickerEdge.allCases) { edge in
                            let candidate = { var v=layer; v.edge=edge; v.whiteEdge=edge != .original; v.customEdge=nil; v.outlinePattern=nil; v.outlineGap=nil; return v }()
                            sample(candidate,label:edge.rawValue,selected:layer.outlinePattern == nil && layer.displayEdge == edge) { _ = change(candidate) }
                        }
                    }
                }.scrollIndicators(.hidden)
                HStack(spacing:3) {
                    ForEach(JournalStrokePattern.allCases,id:\.self) { pattern in
                        chip(pattern.rawValue,selected:layer.outlinePattern == pattern) { set { $0.outlinePattern=pattern; if $0.customEdge == nil { $0.customEdge=JournalRGB(r:1,g:1,b:1) } } }
                    }
                }
                if layer.outlinePattern != nil && layer.outlinePattern != JournalStrokePattern.none {
                    knob("Gap",value:layer.outlineGap ?? 0,range:0...12,step:0.5) { $0.outlineGap=$1 }
                }
                HStack {
                    knob("Width",value:layer.displayEdgeWidth,range:1...6,step:0.25) { $0.edgeWidth = $1 }
                    editorColorButton("Edge color", selected:layer.customEdge ?? JournalRGB(r:1,g:1,b:1)) { value,rgb in
                        value.customEdge=rgb
                        if value.outlinePattern == nil { value.edge = .white }
                    }
                }
            case .material:
                materialControls
            case .effect:
                Picker(studioText("效果","Effect"),selection:$materialEffectTab) {
                    Text(studioText("效果","Effect")).tag(false)
                    Text(studioText("材质","Material")).tag(true)
                }.pickerStyle(.segmented).accessibilityIdentifier("sticker-effect-tab")
                if materialEffectTab {
                    materialControls
                } else {
                HStack {
                    chip("None",selected:!layer.displayShadow) { set { $0.shadow=false; $0.raisedShadow=false } }
                    chip("Soft",selected:layer.displayShadow && layer.raisedShadow != true) { set { $0.shadow=true; $0.raisedShadow=false } }
                    chip("Raised",selected:layer.displayShadow && layer.raisedShadow == true) { set { $0.shadow=true; $0.raisedShadow=true } }
                }
                HStack {
                    knob("Opacity",value:layer.displayOpacity,range:0.15...1) { $0.objectOpacity = $1 }
                    editorColorButton("Paper backing", selected:layer.backing ?? JournalRGB(r:1,g:1,b:1)) { value,rgb in value.backing=rgb }
                    Button { set { $0.backing=nil } } label: { Image(systemName:"nosign").frame(width:44,height:44) }.buttonStyle(.plain).accessibilityLabel("Remove backing")
                }
                }
            case .flip:
                HStack {
                    chip("Horizontal",selected:layer.flippedX == true) { set { $0.flippedX = !($0.flippedX ?? false) } }
                    chip("Vertical",selected:layer.flippedY == true) { set { $0.flippedY = !($0.flippedY ?? false) } }
                }
            case .shape:
                ScrollView(.horizontal) {
                    HStack(spacing:3) {
                        ForEach(JournalPhotoShape.allCases,id: \.self) { shape in
                            let candidate = { var v=layer; v.photoShape=shape;v.photoContour=nil; if !shape.isRectangular && v.photoFrame?.requiresRectangle == true { v.photoFrame = .white }; return v }()
                            sample(candidate,label:shape.rawValue,selected:layer.displayPhotoShape == shape && layer.photoContour==nil) {
                                if !shape.isRectangular && layer.photoFrame?.requiresRectangle == true { pendingShape=shape }
                                else { _ = change(candidate) }
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
                HStack {
                    ForEach([JournalPhotoContour.Kind.flower,.ellipse,.rounded],id:\.self){kind in
                        chip(kind.rawValue.capitalized,selected:layer.photoContour?.kind==kind){set{$0.photoContour=JournalPhotoContour(kind:kind);$0.photoShape = .original;if kind != .rounded && $0.photoFrame?.requiresRectangle==true {$0.photoFrame = .white}}}
                    }
                    chip("Custom",selected:layer.photoContour?.kind == .custom){customContourOpen=true}
                }
                if layer.displayPhotoShape.isRectangular {
                    knob("Corners",value:layer.cornerFraction ?? (layer.photoFrame == .rounded ? 0.08 : 0),range:0...0.5) { $0.cornerFraction = $1 }
                }
                chip(layer.photoRatioLocked == false ? "Free ratio":"Lock ratio",selected:layer.photoRatioLocked != false) {
                    set {$0.photoRatioLocked = layer.photoRatioLocked != false ? false:nil}
                }
                knob("Width",value:min(680,max(12,layer.photoContentWidth)),range:12...680,step:1) { $0=$0.resizingPhotoFrame(width:$1) }
                knob("Height",value:min(680,max(12,layer.photoContentHeight)),range:12...680,step:1) { $0=$0.resizingPhotoFrame(height:$1) }
                chip("Reset size",selected:!layer.explicitPhotoFrame) {
                    set { $0.photoFrameWidth=nil;$0.photoFrameHeight=nil;$0.photoRatioLocked=nil }
                }
            case .frame:
                ScrollView(.horizontal) {
                    HStack(spacing:5) {
                        ForEach(PhotoFrameStyle.selectable,id: \.self) { frame in
                            let candidate = { var v=layer; v.photoFrame=frame; return v }()
                            sample(candidate,label:frame.rawValue,selected:(layer.photoFrame ?? .original) == frame) { _ = change(candidate) }
                                .disabled(frame.requiresRectangle && (!layer.displayPhotoShape.isRectangular || (layer.photoContour != nil && layer.photoContour?.kind != .rounded)))
                        }
                    }
                }.scrollIndicators(.hidden)
                HStack(spacing: 4) {
                    knob("Border",value:layer.photoBorderWidth ?? 0,range:0...12,step:0.5) { $0.photoBorderWidth = $1 }
                    editorColorButton("Border color", selected:layer.photoBorderColor ?? JournalRGB(r:1,g:1,b:1)) { value,rgb in
                        value.photoBorderColor=rgb
                        if (value.photoBorderWidth ?? 0) == 0 { value.photoBorderWidth=2 }
                    }
                }
            case .adjust:
                HStack {
                    chip("Light",selected:subtab == 0) { subtab=0 }
                    chip("Color",selected:subtab == 1) { subtab=1 }
                    chip("Opacity",selected:subtab == 2) { subtab=2 }
                    chip("Filter",selected:subtab == 3) { subtab=3 }
                    chip("Shadow",selected:layer.shadow == true) { set { $0.shadow = !($0.shadow ?? false) } }
                }
                if subtab == 0 { knob("Light",value:layer.photoBrightness ?? 0,range:-0.25...0.25) { $0.photoBrightness=$1 } }
                else if subtab == 1 {
                    ScrollView(.horizontal) {
                        HStack {ForEach(JournalGradeChannel.allCases) {channel in
                            chip(channel.rawValue,selected:photoGradeChannel==channel){photoGradeChannel=channel}
                        }}
                    }.scrollIndicators(.hidden)
                    let grade=layer.photoGrade ?? .init()
                    knob(photoGradeChannel.rawValue,value:Double(grade[keyPath:photoGradeChannel.key]),range:photoGradeChannel.range,step:1) {
                        $0.photoGrade=($0.photoGrade ?? .init()).adjusting(photoGradeChannel,$1).nonNeutral
                    }
                    HStack {
                        chip("Reset",selected:grade[keyPath:photoGradeChannel.key]==0){set{$0.photoGrade=($0.photoGrade ?? .init()).adjusting(photoGradeChannel,0).nonNeutral}}
                        chip("Reset all",selected:grade.isNeutral){set{$0.photoGrade=nil}}
                    }
                    knob("Color",value:layer.photoSaturation ?? 1,range:0...2) { $0.photoSaturation=$1 }
                }
                else if subtab == 2 { knob("Opacity",value:layer.displayOpacity,range:0.15...1) { $0.objectOpacity=$1 } }
                else {
                    let active=layer.photoFilter ?? .init()
                    let favorites=Set(favoriteFilters.split(separator:"|").map(String.init))
                    HStack {
                        chip("All",selected:!showFavoriteFilters && !showRecentFilters){showFavoriteFilters=false;showRecentFilters=false}
                        chip("Recent",selected:showRecentFilters){showRecentFilters=true;showFavoriteFilters=false}
                        chip("Favorites",selected:showFavoriteFilters){showFavoriteFilters=true;showRecentFilters=false}
                        chip(favorites.contains(active.preset.rawValue) ? "Unfavorite":"Favorite",selected:favorites.contains(active.preset.rawValue)){
                            var next=favorites
                            if next.contains(active.preset.rawValue){next.remove(active.preset.rawValue)}else{next.insert(active.preset.rawValue)}
                            favoriteFilters=next.sorted().joined(separator:"|")
                        }
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing:4) {
                            ForEach(showRecentFilters ? recentFilters.split(separator:"|").compactMap{JournalPhotoFilter.Preset(rawValue:String($0))} : JournalPhotoFilter.Preset.allCases.filter{!showFavoriteFilters || favorites.contains($0.rawValue)}) {preset in
                                let candidate = { var next=layer; next.photoFilter=JournalPhotoFilter(preset:preset,intensity:active.intensity); return next }()
                                sample(candidate,label:preset.rawValue,selected:active.preset==preset) {
                                    if change(candidate) {recentFilters=([preset.rawValue]+recentFilters.split(separator:"|").map(String.init).filter{$0 != preset.rawValue}).prefix(12).joined(separator:"|")}
                                }
                            }
                        }
                    }.scrollIndicators(.hidden)
                    knob("Intensity",value:Double(active.intensity),range:0...100,step:1){
                        var filter=$0.photoFilter ?? .init();filter.intensity=Int($1.rounded());$0.photoFilter=filter
                    }
                }
                if subtab==0 || subtab==1 || subtab==3 {
                    Text("Compare").font(.caption).frame(maxWidth:.infinity,minHeight:44)
                        .background(ink.opacity(comparingPhoto ? 0.15:0.04),in:Capsule())
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:0).updating($comparingPhoto){_,state,_ in state=true})
                        .accessibilityIdentifier("editor-photo-compare")
                }
            case .decorStyle:
                if let motion=layer.decorationMotion,motion.isSystemPreset {
                    if motion.systemPreset?.isCoffeeMotion == true {
                        if motion.systemPreset?.supportsPerspective == true && motion.letterStyle != .floating {
                            knob(studioText("透视","Perspective"),value:motion.resolvedPerspective,range:0.12...0.85){$0.decorationMotion?.perspective=$1}
                        }
                        knob(studioText("亮度","Brightness"),value:motion.resolvedBrightness,range:0.5...1.5){$0.decorationMotion?.brightness=$1}
                        if motion.systemPreset?.supportsText == true {
                            TextField(motion.letterStyle == .floating ? studioText("浮动文字","Floating text") : studioText("环绕文字","Ring text"),text:Binding(get:{motion.ringText ?? "HAVE A NICE DAY"},set:{ value in
                                let key="motion/ringText"
                                if let previous=activeSlider,previous != key {
                                    guard !sliderTouches.contains(previous),flushSlider() else{return}
                                }
                                activeSlider=key
                                var next=layer
                                next.decorationMotion?.ringText=JournalDecorationMotion.boundedRingText(value)
                                preview(next)
                                scheduleSliderCommit(key)
                            })).font(.caption).textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("system-motion-ring-text")
                        }
                    }
                    knob("Opacity",value:layer.displayOpacity,range:0.15...1) {$0.objectOpacity=$1}
                    knob("Speed",value:motion.speed,range:0.5...2,step:0.1){$0.decorationMotion?.speed=$1}
                    chip(motion.paused ? "Play":"Pause",selected:motion.paused){set{$0.decorationMotion?.paused.toggle()}}
                } else if let decor=layer.decoration {
                    if let spec=decor.kitComponentSpec {
                        if let data=decor.kitData, spec.multiFields != nil {
                            KitMultiFieldEditor(spec:spec,data:data) { next in
                                guard next.valid(for:spec) else { return }
                                set { $0.decoration?.kitData=next }
                            }
                        } else if spec.textKind == "date" {
                            DatePicker("Date",selection:Binding(get:{PersonalDay.date(decor.kitText ?? "") ?? .now},set:{ date in
                                set { $0.decoration?.kitText=PersonalDay.key(date) }
                            }),displayedComponents:.date)
                            .accessibilityIdentifier("kit-component-date")
                        } else if spec.textKind == "number" {
                            Stepper(value:Binding(get:{Int(decor.kitText ?? "") ?? 0},set:{ n in
                                set { $0.decoration?.kitText=String(format:"%02d",n) }
                            }),in:0...9999) { Text(decor.kitText ?? "00") }
                            .accessibilityIdentifier("kit-component-number")
                        } else if spec.textKind == "text" {
                            TextField("Text",text:componentText ?? Binding(get:{decor.kitText ?? ""},set:{ v in set { $0.decoration?.kitText=String(v.prefix(60)) } }))
                                .textFieldStyle(.roundedBorder).accessibilityIdentifier("kit-component-text")
                        }
                    } else if decor.kind == .rectangle {
                        knob("Corners",value:decor.corner,range:0...40,step:1) { $0.decoration?.corner=$1 }
                    } else if decor.kind == .curve {
                        knob("Bend",value:decor.bend,range:-1...1) { $0.decoration?.bend=$1 }
                    } else if decor.kind == .stamp {
                        TextField("Stamp text",text:Binding(get:{decor.caption},set:{ v in set { $0.decoration?.caption=String(v.prefix(60)) } }))
                            .textFieldStyle(.roundedBorder)
                        TextField("Date",text:Binding(get:{decor.date},set:{ v in set { $0.decoration?.date=String(v.prefix(40)) } }))
                            .textFieldStyle(.roundedBorder)
                    }
                    if decor.kind != .curve && decor.kind != .stamp && !decor.isKitArtwork {
                        HStack {
                            chip("Outline",selected:!decor.filled) { set { $0.decoration?.filled=false } }
                            chip("Filled",selected:decor.filled) { set { $0.decoration?.filled=true } }
                        }
                    }
                    knob("Opacity",value:layer.displayOpacity,range:0.15...1) { $0.objectOpacity=$1 }
                    ScrollView(.horizontal) {
                        HStack {
                            chip("Still",selected:layer.decorationMotion==nil){set{$0.decorationMotion=nil}}
                            ForEach(JournalDecorationMotion.Effect.allCases,id:\.self){effect in
                                chip(effect.rawValue,selected:layer.decorationMotion?.effect==effect){set{var motion=$0.decorationMotion ?? .init();motion.effect=effect;$0.decorationMotion=motion}}
                            }
                        }
                    }.scrollIndicators(.hidden)
                    if let motion=layer.decorationMotion {
                        knob("Speed",value:motion.speed,range:0.5...2,step:0.1){$0.decorationMotion?.speed=$1}
                        chip(motion.paused ? "Play":"Pause",selected:motion.paused){set{$0.decorationMotion?.paused.toggle()}}
                    }
                }
            case .decorStroke:
                if let decor=layer.decoration {
                    HStack {
                        ForEach(JournalStrokePattern.allCases.filter{$0 != .none},id:\.self) { pattern in
                            chip(pattern.rawValue,selected:decor.pattern == pattern) { set { $0.decoration?.pattern=pattern } }
                        }
                    }
                    knob("Width",value:decor.stroke,range:0.5...12,step:0.5) { $0.decoration?.stroke=$1 }
                    if decor.pattern != .solid {
                        knob("Spacing",value:decor.spacing,range:0.5...3,step:0.1) { $0.decoration?.spacing=$1 }
                    }
                }
            case .decorSize:
                if let decor=layer.decoration {
                    if layer.supportsDecorationRatio {
                        chip(layer.freeDecorationRatio ? "Free ratio":"Lock ratio",selected:!layer.freeDecorationRatio){set{$0.decorationFreeRatio = !layer.freeDecorationRatio}}
                        knob("Width",value:min(680,max(12,decor.width)),range:12...680,step:1){$0=$0.resizingDecoration(width:$1)}
                        knob("Height",value:min(680,max(12,decor.height)),range:12...680,step:1){$0=$0.resizingDecoration(height:$1)}
                        if layer.freeDecorationRatio {
                            chip("Equal sides",selected:abs(decor.width-decor.height)<1) {
                                set { $0=$0.resizingDecoration(height:decor.width) }
                            }
                        }
                    } else {
                        knob("Scale",value:layer.displayScale,range:0.25...2.5,step:0.05) { $0.scale=$1 }
                    }
                }
            case .studio, .paper, .layers, .decorLibrary, .pageStyle, .pageLayout, .pageMotion: EmptyView()
            }
        }
        .onChange(of:comparingPhoto){_,active in comparePhoto(active)}
        .onDisappear{
            comparePhoto(false)
            sliderCommitTask?.cancel();sliderCommitTask=nil;sliderCommitToken=nil
        }
        .sheet(isPresented:$customContourOpen,onDismiss:{if !contourCommitted{discard()};contourCommitted=false}){
            JournalContourEditor(image:store.image(layer.sticker),initial:layer.photoContour,frameAspect:layer.logicalAspect,crop:layer.effectivePhotoCrop){contour in
                var next=layer;next.photoContour=contour;next.photoShape = .original
                if next.photoFrame?.requiresRectangle == true {next.photoFrame = .white}
                let saved=change(next);contourCommitted=saved;return saved
            }
        }
        .sheet(isPresented:$showDeviceFonts) { deviceFontPicker }
        .sheet(isPresented:$customColorOpen,onDismiss:{
            if !customColorApplied { discard() }
            customColorBaseline=nil; customColorMutation=nil
        }) {
            VStack(spacing:12) {
                HStack {
                    Button("Cancel") { customColorOpen=false }
                    Spacer()
                    Text(MomentL10n.text(customColorTitle)).font(.system(size:14,weight:.semibold))
                    Spacer()
                    Button("Apply") {
                        guard let rgb = parseHex(customHex) else { return }
                        stageColor(rgb)
                        if finish() {
                            remember(rgb); customColorApplied=true; customColorOpen=false
                        }
                    }.fontWeight(.semibold).disabled(parseHex(customHex) == nil)
                }.frame(minHeight:44)
                ColorPicker("Color",selection:$customColor,supportsOpacity:false)
                    .frame(minHeight:44)
                    .onChange(of:customColor) { _,color in
                        if let rgb=JournalRGB(color:color) {
                            stageColor(rgb); customHex=hex(rgb)
                        }
                    }
                HStack {
                    Text("HEX").font(.caption)
                    TextField("#RRGGBB",text:$customHex)
                        .accessibilityIdentifier("editor-custom-color-hex")
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(.system(.body,design:.monospaced))
                        .onSubmit { if let rgb=parseHex(customHex) { customColor=rgb.color; stageColor(rgb) } }
                    Button("Set") { if let rgb=parseHex(customHex) { customColor=rgb.color; stageColor(rgb) } }
                        .disabled(parseHex(customHex) == nil)
                }.frame(minHeight:44)
                RoundedRectangle(cornerRadius:10).fill(parseHex(customHex)?.color ?? customColor).frame(height:42)
            }.padding(20)
                .presentationDetents([.height(270),.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item:$paperColorRequest) { request in
            JournalPaperColorSampler(source:request.source,ink:ink) { rgb in
                var next=request.baseline;request.mutate(&next,rgb)
                if change(next) {remember(rgb);paperColorRequest=nil}
            } cancel:{paperColorRequest=nil}
        }
        .alert(MomentL10n.text("Unable to prepare paper colors"),isPresented:$paperColorError) {
            Button("OK",role:.cancel){}
        }
        .confirmationDialog("Use a white frame with this shape?",isPresented:Binding(get:{pendingShape != nil},set:{if !$0 { pendingShape=nil }})) {
            Button("Use white frame") { if let shape=pendingShape { set { $0.photoShape=shape; $0.photoContour=nil; $0.photoFrame = .white } }; pendingShape=nil }
            Button("Cancel",role:.cancel) { pendingShape=nil }
        } message: { Text("This frame needs a rectangular photo.") }
    }
    private var textFontControls: some View {
        VStack(spacing: 3) {
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(["Curated","Chinese","English","Favorites","Recent"],id:\.self) { name in
                        Button { textFontShelf=name } label: {
                            Text(MomentL10n.text(name)).font(.caption).padding(.horizontal,10).frame(minHeight:44)
                                .background(textFontShelf == name ? ink.opacity(0.12):.clear,in:RoundedRectangle(cornerRadius:8))
                        }.buttonStyle(.plain).accessibilityAddTraits(textFontShelf == name ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden)
            HStack(spacing:4) {
                ScrollView(.horizontal) {
                    HStack(spacing:4) {
                        ForEach(textFontShelf == "Curated" ? Array(textShelfFonts.prefix(24)):textShelfFonts,id:\.self) { name in
                            Button { _ = chooseDeviceFont(name) } label: {
                                VStack(spacing:1) {
                                    Text(fontSample).font(fontPreview(name,size:22)).lineLimit(1).minimumScaleFactor(0.45)
                                    Text(fontTitle(name).components(separatedBy:"-").first ?? fontTitle(name)).font(.system(size:10)).lineLimit(1)
                                    if missingFont(name) {
                                        Text(MomentL10n.text("Substitute")).font(.system(size:9)).foregroundStyle(.secondary)
                                    }
                                }.frame(width:64).frame(minHeight:44)
                                    .background(selectedFontIdentity == name ? ink.opacity(0.12) : .clear,in:RoundedRectangle(cornerRadius:9))
                            }.buttonStyle(.plain).accessibilityLabel(fontTitle(name))
                                .accessibilityIdentifier("text-font-" + name)
                                .accessibilityAddTraits(selectedFontIdentity == name ? .isSelected : [])
                            .contextMenu {Button(favoriteFonts.contains(name) ? "Unfavorite":"Favorite") {toggleFavoriteFont(name)}}
                        }
                        if textShelfFonts.isEmpty && textFontShelf != "Curated" {
                            Text(textFontShelf == "Favorites" ? MomentL10n.text("Favorite") : MomentL10n.text("Recent")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.scrollIndicators(.hidden)
                Button { showDeviceFonts=true } label: {
                    VStack(spacing:2) {
                        Image(systemName:"textformat")
                        Text(MomentL10n.text("All fonts")).font(.system(size:10)).lineLimit(1)
                    }.frame(width:54).frame(minHeight:44)
                }.buttonStyle(.plain).accessibilityIdentifier("editor-device-fonts")
            }
            Group {
                let name=selectedFontIdentity
                HStack(spacing:6) {
                    Text(fontTitle(name)).font(.caption).lineLimit(1)
                    Spacer(minLength:4)
                    Button {toggleFavoriteFont(name)} label:{
                        Label(MomentL10n.text(favoriteFonts.contains(name) ? "Unfavorite":"Favorite"),
                              systemImage:favoriteFonts.contains(name) ? "star.fill":"star")
                            .font(.caption).lineLimit(1).frame(minHeight:44)
                    }.buttonStyle(.plain)
                }
                if let status = fontStatus(name) {
                    Text(MomentL10n.text(status)).font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }
    private var builtinFontIDs:[String] {NoteTypeface.allCases.map{"builtin:"+$0.rawValue}}
    private func builtinTypeface(_ name:String)->NoteTypeface? {
        guard name.hasPrefix("builtin:") else{return nil}
        return NoteTypeface(rawValue:String(name.dropFirst("builtin:".count)))
    }
    private var selectedFontIdentity: String {
        if let name = layer.fontPostScriptName { return JournalFontCatalog.requestedFont(name)?.id ?? name }
        return "builtin:" + (layer.typeface ?? .system).rawValue
    }
    private var textShelfFonts:[String] {
        switch textFontShelf {
        case "Chinese":return JournalDeviceFonts.preferredChinese
        case "English":return builtinFontIDs+Array(NSOrderedSet(array:JournalDeviceFonts.Shelf.allCases.flatMap{JournalDeviceFonts.curated($0)}.filter{JournalDeviceFonts.covers("Little moments",font:$0) && !JournalDeviceFonts.chinese.contains($0)}).array.compactMap{$0 as? String})
        case "Favorites":return favoriteFonts
        case "Recent":return recentFonts
        default:return builtinFontIDs+Array(NSOrderedSet(array:JournalDeviceFonts.Shelf.allCases.flatMap{JournalDeviceFonts.curated($0)}+JournalDeviceFonts.preferredChinese).array.compactMap{$0 as? String})
        }
    }

    private var textPresetStrip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 6) {
                ForEach(JournalTextPreset.allCases, id: \.self) { preset in
                    let candidate = preset.apply(to: layer)
                    let sample = preset.preview(of: layer, sample: fontSample)
                    let bounds = sample.logicalSize()
                    let unit = min(1, 80 / max(1, bounds.width), 32 / max(1, bounds.height))
                    Button { if candidate != layer { _ = change(candidate) } } label: {
                        VStack(spacing: 3) {
                            PaperObjectArt(layer: sample, image: nil, unit: unit)
                                .frame(width: 84, height: 36)
                                .background(preset == .photoTitle ? Color.gray : .clear, in: RoundedRectangle(cornerRadius: 5))
                                .clipped()
                                .accessibilityHidden(true)
                            Text(MomentL10n.text(preset.rawValue)).font(.caption2).lineLimit(1)
                        }
                        .frame(width: 92, height: 60)
                        .background(ink.opacity(candidate == layer ? 0.16 : 0.06), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(MomentL10n.text(preset.rawValue))
                    .accessibilityAddTraits(candidate == layer ? .isSelected : [])
                }
            }
            .frame(height: 60)
        }
        .scrollIndicators(.hidden)
    }

    private var textAlignmentControls:some View {
        VStack(spacing:4) {
            if layer.explicitTextLines == true {
                knob("Letters",value:min(100,max(-100,(layer.letterSpacing ?? 0)/layer.letterSpacingLimit*100)),range:-100...100,step:1) { v,x in v.letterSpacing=x*v.letterSpacingLimit/100 }
                knob("Lines",value:min(100,max(-100,(layer.lineSpacing ?? 0)/layer.lineSpacingLimit*100)),range:-100...100,step:1) { v,x in v.lineSpacing=x*v.lineSpacingLimit/100 }
            } else {
                knob("Letters",value:layer.letterSpacing ?? 0,range:-5...5,step:0.25) { $0.letterSpacing = $1 }
                knob("Lines",value:layer.lineSpacing ?? 0,range:-36...36,step:1) { $0.lineSpacing = $1 }
            }
            // Separate horizontal and vertical alignment. A row of six
            // competing labels is ambiguous and too narrow on small phones.
            VStack(alignment:.leading,spacing:2) {
                Text(MomentL10n.text("Horizontal text")).font(.caption2).foregroundStyle(.secondary)
                HStack(spacing:4) {
                    ForEach(NoteAlignment.allCases,id:\.self) { align in
                        chip(align.rawValue,selected:layer.verticalText != true && (layer.alignment ?? .leading)==align) {
                            set {$0.alignment=align;$0.verticalText=false}
                        }
                    }
                }
                if layer.compositionTextCurve == nil && layer.templateCompactText != true {
                    Text(MomentL10n.text("Vertical text")).font(.caption2).foregroundStyle(.secondary)
                    HStack(spacing:4) {
                        ForEach(NoteAlignment.allCases,id:\.self) { align in
                            chip(align == .leading ? "Top":align == .center ? "Middle":"Bottom",
                                 selected:layer.verticalText == true && (layer.alignment ?? .leading)==align) {
                                set {$0.explicitTextLines=true;$0.verticalText=true;$0.alignment=align}
                            }
                        }
                    }
                }
            }
            if layer.verticalText == true {
                HStack {
                    chip("Right to left",selected:layer.reverseTextColumns != true){set{$0.reverseTextColumns=false}}
                    chip("Left to right",selected:layer.reverseTextColumns == true){set{$0.reverseTextColumns=true}}
                }
            }
        }
    }

    private func fontPreview(_ name:String,size:CGFloat)->Font {
        Font(JournalTextMetrics.font(size:size,typeface:builtinTypeface(name) ?? JournalFontCatalog.fallbackTypeface(for:name) ?? .system,
            bold:false,postScriptName:builtinTypeface(name) == nil ? name:nil))
    }
    private func fontTitle(_ name:String)->String {
        if let face=builtinTypeface(name) {return MomentL10n.text(face.rawValue)}
        return JournalFontCatalog.requestedFont(name)?.displayName ?? name
    }
    private func missingFont(_ name: String) -> Bool {
        builtinTypeface(name) == nil && !JournalFontCatalog.isInstalled(name)
    }
    private func fontStatus(_ name: String) -> String? {
        if missingFont(name) { return "Temporary system substitute · exact font not installed" }
        if builtinTypeface(name) == nil && !JournalDeviceFonts.covers(fontSample, font: name) {
            return "Some characters use fallback"
        }
        return nil
    }
    @discardableResult private func chooseDeviceFont(_ name:String) -> Bool {
        var next=layer
        if let face=builtinTypeface(name) {next.typeface=face;next.fontPostScriptName=nil}
        else {next.fontPostScriptName=name}
        guard next == layer || change(next) else { return false }
        let recent=Array(([name]+recentFonts.filter{$0 != name}).prefix(16))
        recentFontData=(try? JSONEncoder().encode(recent)) ?? Data()
        return true
    }
    private func savedFontIDs(_ data: Data) -> [String] {
        let names = (try? JSONDecoder().decode([String].self, from: data)) ?? []
        var seen = Set<String>()
        return names.map { JournalFontCatalog.requestedFont($0)?.id ?? $0 }.filter { seen.insert($0).inserted }
    }
    private var favoriteFonts: [String] { savedFontIDs(favoriteFontData) }
    private func toggleFavoriteFont(_ name:String) {
        let next=favoriteFonts.contains(name) ? favoriteFonts.filter{$0 != name} : [name]+favoriteFonts
        favoriteFontData=(try? JSONEncoder().encode(Array(next.prefix(64)))) ?? Data()
    }
    private var recentFonts: [String] { savedFontIDs(recentFontData) }
    private var fontSample:String {
        let sample=(layer.content ?? "").components(separatedBy:.newlines).first(where:{!$0.trimmingCharacters(in:.whitespaces).isEmpty}) ?? ""
        return sample.isEmpty ? "Little moments Aa":String(sample.prefix(50))
    }
    private var deviceFontPicker: some View {
        NavigationStack {
            VStack(spacing:8) {
                Picker("Fonts", selection:$fontFilter) {
                    ForEach(["Curated","Moments","Chinese","English","All","Recent","Favorites"],id:\.self) { Text(MomentL10n.text($0)).tag($0) }
                }.pickerStyle(.menu).padding(.horizontal)
                if fontFilter == "Curated" {
                    Picker("Style",selection:$fontShelf) {ForEach(JournalDeviceFonts.Shelf.allCases,id:\.self){Text(MomentL10n.text($0.rawValue)).tag($0)}}.pickerStyle(.segmented).padding(.horizontal)
                    Text(MomentL10n.text("Device fonts and requested title faces")).font(.caption2).foregroundStyle(.secondary)
                }
                let names = fontFilter == "Moments" ? JournalFontCatalog.requested.map(\.id) : fontFilter == "Curated" ? JournalDeviceFonts.curated(fontShelf) : fontFilter == "Favorites" ? favoriteFonts : fontFilter == "Recent" ? recentFonts :
                    JournalDeviceFonts.names.filter { fontFilter == "Chinese" ? JournalDeviceFonts.chinese.contains($0) : fontFilter == "English" ? JournalDeviceFonts.covers("Little moments Aa",font:$0):true }
                let filtered = names.filter { fontSearch.isEmpty || fontTitle($0).localizedCaseInsensitiveContains(fontSearch) }
                List(filtered,id:\.self) { name in
                    Button {
                        if chooseDeviceFont(name) { showDeviceFonts = false }
                    } label: {
                        HStack {
                            VStack(alignment:.leading,spacing:3) {
                                Text(fontSample).font(fontPreview(name,size:23)).lineLimit(2)
                                if let status = fontStatus(name) {
                                    Text(MomentL10n.text(status)).font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(fontTitle(name)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if name == selectedFontIdentity { Image(systemName:"checkmark") }
                        }.frame(minHeight:44)
                    }.buttonStyle(.plain)
                    .swipeActions(edge:.trailing,allowsFullSwipe:false) {
                        Button {toggleFavoriteFont(name)} label:{Label(favoriteFonts.contains(name) ? "Unfavorite":"Favorite",systemImage:favoriteFonts.contains(name) ? "star.slash":"star")}.tint(.orange)
                    }
                    .contextMenu {Button(favoriteFonts.contains(name) ? "Unfavorite":"Favorite"){toggleFavoriteFont(name)}}
                }.listStyle(.plain)
            }
            .searchable(text:$fontSearch,prompt:"Find font")
            .navigationTitle("Fonts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Done") { showDeviceFonts = false } } }
        }.presentationDetents([.large])
    }

}

/// Secondary tool choices. The parent owns the selection and its persistence.
/// Re-tapping a choice is intentional (for example, to replay an effect).
struct EditorInkTabs<Value: Hashable>: View {
    let values: [Value]
    let selection: Value
    let ink: Color
    let title: (Value) -> String
    let choose: (Value) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                MomentGlassSelectionGroup(nativeGlass:!reduceTransparency) { namespace in
                    HStack(spacing: 4) {
                        ForEach(values, id: \.self) { value in
                            let active = selection == value
                            Button {
                                choose(value)
                            } label: {
                                Text(title(value))
                                    .font(.subheadline)
                                    .fontWeight(active ? .semibold : .regular)
                                    .fixedSize()
                                    .padding(.horizontal, 10)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                                    .background {
                                        if active {
                                            MomentGlassSelectionIndicator(tint:ink,namespace:namespace,nativeGlass:!reduceTransparency)
                                        }
                                    }
                            }
                            .id(value)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }
                    .foregroundStyle(MomentGlassChrome.ink)
                    .animation(JournalMotion.local(reduced: reduceMotion), value: selection)
                }
            }
            .onAppear { reader.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, next in
                withAnimation(JournalMotion.local(reduced: reduceMotion)) {
                    reader.scrollTo(next, anchor: .center)
                }
            }
        }
    }
}


/// A transient, clean snapshot of the real paper. No editing controls or
/// screen/system UI can be sampled, and cancel never changes the layer.
@MainActor
private struct JournalPaperColorSampler:View {
    let source:JournalPaperColorSource
    let ink:Color
    let apply:(JournalRGB)->Void
    let cancel:()->Void
    @State private var point:CGPoint?
    @State private var selected:JournalRGB?
    @State private var motionFrame:UIImage?
    @State private var time:Double=0
    @State private var motionEnabled=false
    @State private var renderedTime:Double?
    @State private var motionFailed=false
    @State private var duration:Double?
    private var lastTime:Double {max(0.001,(duration ?? 0.001)-1.0/600)}

    private var image:UIImage {motionEnabled ? (motionFrame ?? source.still):source.still}
    private var ready:Bool {!motionEnabled || (renderedTime == time && !motionFailed)}

    private func sample(_ location:CGPoint,size:CGSize) {
        guard ready,let cg=image.cgImage,size.width>0,size.height>0 else{return}
        let x=min(1,max(0,location.x/size.width)),y=min(1,max(0,location.y/size.height))
        point=CGPoint(x:x,y:y)
        let px=min(cg.width-1,Int(x*CGFloat(cg.width)))
        let py=min(cg.height-1,Int(y*CGFloat(cg.height)))
        guard let pixel=cg.cropping(to:CGRect(x:px,y:py,width:1,height:1)) else{selected=nil;return}
        var bytes=[UInt8](repeating:0,count:4)
        let ok=bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context=CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return false}
            context.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1))
            return true
        }
        guard ok,bytes[3]>0 else{selected=nil;return}
        let alpha=Double(bytes[3])
        selected=JournalRGB(r:min(1,Double(bytes[0])/alpha),g:min(1,Double(bytes[1])/alpha),b:min(1,Double(bytes[2])/alpha))
    }

    var body:some View {
        VStack(spacing:12) {
            HStack {
                Button(MomentL10n.text("Cancel"),action:cancel).frame(minHeight:44)
                Spacer()
                Text(MomentL10n.text("Pick color from paper")).font(.headline)
                Spacer()
                Button(MomentL10n.text("Done")){if ready,let selected {apply(selected)}}
                    .disabled(selected==nil || !ready).frame(minHeight:44)
                    .accessibilityIdentifier("text-paper-color-apply")
            }
            Text(MomentL10n.text("Touch or drag on the paper to choose a color")).font(.caption).foregroundStyle(.secondary)
            GeometryReader { proxy in
                let ratio=min(proxy.size.width/max(1,image.size.width),proxy.size.height/max(1,image.size.height))
                let size=CGSize(width:image.size.width*ratio,height:image.size.height*ratio)
                Image(uiImage:image).resizable().frame(width:size.width,height:size.height)
                    .overlay {
                        if let point {
                            Circle().strokeBorder(.white,lineWidth:2)
                                .background(Circle().strokeBorder(.black,lineWidth:3))
                                .frame(width:26,height:26)
                                .position(x:point.x*size.width,y:point.y*size.height)
                                .allowsHitTesting(false)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0)
                        .onChanged{sample($0.location,size:size)}
                        .onEnded{sample($0.location,size:size)})
                    .accessibilityElement(children:.ignore)
                    .accessibilityLabel(MomentL10n.text("Paper color sampling area"))
                    .accessibilityIdentifier("text-paper-color-sampling-area")
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            if source.motion != nil {
                HStack(spacing:12) {
                    Button {
                        motionEnabled.toggle()
                        point=nil;selected=nil;renderedTime=nil;motionFailed=false
                    } label: {
                        Image(systemName:motionEnabled ? "photo":"play.rectangle")
                            .frame(width:44,height:44)
                    }
                    .accessibilityLabel(MomentL10n.text(motionEnabled ? "Still image":"Motion preview"))
                    Slider(value:Binding(get:{time},set:{value in
                        time=value;point=nil;selected=nil;renderedTime=nil;motionFailed=false
                    }),in:0...lastTime,step:min(lastTime,1.0/24))
                    .disabled(!motionEnabled || duration==nil)
                    .accessibilityLabel(MomentL10n.text("Motion preview"))
                    if motionEnabled && !ready {
                        if motionFailed {
                            Button {renderedTime=nil;motionFailed=false;motionEnabled=false} label:{
                                Image(systemName:"exclamationmark.circle").frame(width:44,height:44)
                            }.accessibilityLabel(MomentL10n.text("Unable to prepare paper colors"))
                        } else {ProgressView().frame(width:44,height:44)}
                    } else {Text(String(format:"%.1fs",time)).font(.caption.monospacedDigit()).frame(width:44)}
                }.frame(height:44)
            }
            // Reserve the preview row before the first touch. Otherwise
            // sampling inserts a footer, resizes the paper under the finger,
            // and immediately changes the sampled pixel.
            HStack(spacing:8) {
                Circle().fill(selected?.color ?? .clear).frame(width:30,height:30)
                    .overlay{Circle().strokeBorder(ink.opacity(0.3))}
                if let selected {
                    Text(JournalColorPalette.hex(selected)).font(.system(.body,design:.monospaced))
                } else {
                    Text(MomentL10n.text("Touch or drag on the paper to choose a color"))
                        .font(.caption).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(.secondary)
                }
            }.frame(height:44)
                .accessibilityElement(children:.combine)
        }.padding(16).tint(ink)
            .task(id:motionEnabled) {
                guard motionEnabled,duration==nil,let length=source.motionDuration else{return}
                do {
                    let value=try await length()
                    try Task.checkCancellation()
                    guard motionEnabled else{return}
                    duration=value
                    time=min(time,lastTime)
                } catch {
                    guard !Task.isCancelled,motionEnabled else{return}
                    motionFailed=true
                }
            }
            .task(id:motionEnabled && duration != nil ? time : -1) {
                guard motionEnabled,duration != nil,let motion=source.motion else{return}
                let requested=time
                do {
                    try await Task.sleep(nanoseconds:120_000_000)
                    let next=try await motion(requested)
                    try Task.checkCancellation()
                    guard motionEnabled,time==requested else{return}
                    motionFrame=next;renderedTime=requested;motionFailed=false
                } catch {
                    guard !Task.isCancelled,motionEnabled,time==requested else{return}
                    motionFailed=true
                }
            }
    }
}
