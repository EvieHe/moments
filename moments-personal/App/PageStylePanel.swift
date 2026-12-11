import SwiftUI

enum PageStyleCategory:String,CaseIterable,Identifiable {
    case look="Look",stickers="Stickers",text="Text",photos="Photos",paper="Paper",decor="Decor",adjust="Adjust"
    var id:String {rawValue}
    func accepts(_ layer:PersonalLayer)->Bool {
        switch self {
        case .look:return true
        case .stickers:return layer.isSticker
        case .text:return layer.isText
        case .photos:return layer.isPhoto
        case .decor:return layer.isDecoration
        case .paper,.adjust:return false
        }
    }
}

enum PageTextPreset:String,CaseIterable {
    case title="Title",body="Body",caption="Caption",handwritten="Handwritten"
    var size:Double {switch self {case .title:28;case .body:16;case .caption:12;case .handwritten:20}}
    var typeface:NoteTypeface {switch self {case .title:.serif;case .body,.caption:.system;case .handwritten:.handwritten}}
}

/// Value-only transaction. A scope is captured once and never silently
/// widened. Each control edits only the explicit properties it owns.
struct PageStyleDraft {
    let source:PersonalPage
    let selected:Set<UUID>
    private(set) var page:PersonalPage
    private(set) var art:CanvasStickerArtDraft?
    var hasChanges:Bool {page != source || art != nil}
    var previewPage:PersonalPage {art?.preview(on:page) ?? page}
    /// Compare is a rendering-only projection: never alter the draft,
    /// global grade, geometry, locked layers, or unselected objects.
    var photoComparisonPage:PersonalPage {
        var visible=previewPage
        let ids=Set(targets(.photos).map(\.id))
        for index in visible.items.indices where ids.contains(visible.items[index].id) {
            visible.items[index].photoGrade=nil
            visible.items[index].photoFilter=nil
            visible.items[index].photoBrightness=nil
            visible.items[index].photoSaturation=nil
        }
        return visible
    }
    mutating func resetPhotoGradeChannel(_ channel:JournalGradeChannel) {
        edit(.photos){$0.photoGrade=($0.photoGrade ?? .init()).adjusting(channel,0).nonNeutral}
    }
    init(source:PersonalPage,selected:Set<UUID>) {self.source=source;self.selected=selected;page=source}
    func targets(_ category:PageStyleCategory)->[PersonalLayer] {
        page.items.filter { $0.locked != true && (selected.isEmpty || selected.contains($0.id)) && category.accepts($0) }
    }
    func mixed<T:Equatable>(_ category:PageStyleCategory,_ read:(PersonalLayer)->T)->Bool {
        let layers=targets(category)
        guard let first=layers.first else {return false}
        let value=read(first)
        return layers.dropFirst().contains{read($0) != value}
    }
    mutating func edit(_ category:PageStyleCategory,_ change:(inout PersonalLayer)->Void) {
        let ids=Set(targets(category).map(\.id))
        for i in page.items.indices where ids.contains(page.items[i].id) {
            let before=page.items[i];change(&page.items[i])
            if before.isText,let baseline=source.items.first(where:{$0.id==before.id}) {page.items[i]=baseline.anchoredLayout(page.items[i])}
        }
    }
    mutating func textPreset(_ preset:PageTextPreset) {
        let text=targets(.text)
        guard let minimum=text.map(\.noteSize).min(),let maximum=text.map(\.noteSize).max() else {return}
        // Uniform bounded delta retains title/body/caption differences;
        // unlike assigning a single font size, no text hierarchy collapses.
        let delta=min(36-maximum,max(11-minimum,preset.size-maximum))
        edit(.text) {
            $0.typeface=preset.typeface;$0.fontPostScriptName=nil
            $0.fontSize=$0.noteSize+delta
            if text.count==1 {$0.bold=preset == .title;$0.italic=false}
        }
    }
    mutating func background(_ value:JournalRGB?) {
        guard selected.isEmpty else{return}
        page.paperBackground=nil;page.backgroundFraming=nil
        if page.paperRatio != nil {page.compositionPaper=nil;page.paperColor=value;return}
        if var style=page.compositionPaper,let value {
            style.background = .color;style.color=value;page.compositionPaper=style;page.paperColor=nil
        } else {page.paperColor=value}
    }
    mutating func paperArtwork(_ value:CompositionPaperStyle.Background) {
        guard selected.isEmpty,page.paperRatio == .portrait else {return}
        var style=CompositionPaperStyle()
        style.background=value;style.ratio = CompositionPaperStyle.Ratio(rawValue:page.paperRatio?.rawValue ?? "3:4") ?? .portrait;style.sectionTops=[0];style.grain=0
        style.color=CompositionPaperStyle.rgb(value == .ocean ? 0x216A92:0x4C5830)
        page.compositionPaper=style;page.paperColor=nil;page.paperBackground=nil;page.backgroundFraming=nil
    }
    mutating func customPaper(_ asset:PaperBackgroundAsset) {
        guard selected.isEmpty,asset.valid else {return}
        if page.paperBackground != asset {page.backgroundFraming=nil}
        page.paperBackground=asset;page.paperColor=nil;page.compositionPaper=nil
    }
    mutating func frameBackground(_ value:PaperBackgroundFraming) {
        guard selected.isEmpty,page.paperBackground != nil,value.valid else{return}
        page.backgroundFraming=value == .initial ? nil:value
    }
    mutating func finish(_ value:PaperFinish) {
        guard selected.isEmpty else{return}
        page.finish=value
        if var style=page.compositionPaper,style.background == .color {
            switch value {case .fine:style.grain=2;case .rough:style.grain=5;case .frosted:style.grain=0.7}
            page.compositionPaper=style
        }
    }
    mutating func grade(_ value:ArtStudioColorGrade?) {
        guard selected.isEmpty,value?.journalValid ?? true else{return}
        page.pageGrade=value?.nonNeutral
    }
    mutating func reset() {page=source;art=nil}
    mutating func setArt(_ value:CanvasStickerArtDraft) {
        guard !value.selected.isEmpty,value.selected.isSubset(of:Set(targets(.stickers).map(\.id))) else {return}
        art=value
    }
    mutating func look(_ preset:Int) {
        guard preset != 0 else {reset();return}
        let ink = preset==1 ? JournalRGB(r:0.18,g:0.18,b:0.18) : preset==2 ? JournalRGB(r:0.35,g:0.25,b:0.20) : JournalRGB(r:0.24,g:0.32,b:0.27)
        background(preset==1 ? JournalRGB(r:1,g:1,b:1) : preset==2 ? JournalRGB(r:0.97,g:0.94,b:0.89) : JournalRGB(r:0.92,g:0.94,b:0.90))
        edit(.stickers) {$0.outlinePattern = .solid;$0.customEdge=JournalRGB(r:1,g:1,b:1);$0.edgeWidth=2;$0.shadow=preset != 1;$0.raisedShadow=false}
        edit(.text) {$0.customInk=ink}
        edit(.photos) {$0.photoSaturation=preset==1 ? 1:0.83;$0.shadow=preset != 1}
    }
}

@MainActor
struct PageStylePanel: View {
    let draft:PageStyleDraft
    let ink:Color
    let update:(PageStyleDraft)->Void
    let art:()->Void
    let apply:()->Void
    let cancel:()->Void
    var saving:Bool=false
    var progress:String?=nil
    var backgroundStore:PersonalStore?=nil
    var importBackground:()->Void={}
    var compareGrade:(Bool)->Void={_ in}
    var comparePhotos:(Bool)->Void={_ in}
    var failure:String?=nil
    var discard:()->Void={}
    var paperOnly=false
    @State private var framingStart:PaperBackgroundFraming?
    @GestureState private var comparingGrade=false
    @GestureState private var comparingPhotos=false
    @State private var category:PageStyleCategory = .stickers
    @State private var adjusting=false
    @State private var pageGradeChannel:JournalGradeChannel = .brightness
    @State private var photoGradeChannel:JournalGradeChannel = .brightness
    @AppStorage("moments.photo.filter-recent.v1") private var recentFilters=""
    @AppStorage("moments.photo.filter-favorites.v1") private var favoriteFilters=""
    private enum FilterShelf:String,CaseIterable {case all="All",recent="Recent",favorites="Favorites"}
    @State private var filterShelf:FilterShelf = .all
    private var filterFavorites:Set<String> {Set(favoriteFilters.split(separator:"|").map(String.init))}
    private var shelfPresets:[JournalPhotoFilter.Preset] {
        switch filterShelf {
        case .all:return JournalPhotoFilter.Preset.allCases
        case .recent:return recentFilters.split(separator:"|").compactMap{JournalPhotoFilter.Preset(rawValue:String($0))}
        case .favorites:return JournalPhotoFilter.Preset.allCases.filter{filterFavorites.contains($0.rawValue)}
        }
    }
    private func chooseFilter(_ preset:JournalPhotoFilter.Preset) {
        edit(.photos){$0.photoFilter=JournalPhotoFilter(preset:preset,intensity:$0.photoFilter?.intensity ?? 100)}
        recentFilters=([preset.rawValue]+recentFilters.split(separator:"|").map(String.init).filter{$0 != preset.rawValue}).prefix(12).joined(separator:"|")
    }
    private func favoriteFilter(_ preset:JournalPhotoFilter.Preset) {
        var next=filterFavorites
        if next.contains(preset.rawValue){next.remove(preset.rawValue)}else{next.insert(preset.rawValue)}
        favoriteFilters=next.sorted().joined(separator:"|")
    }
    @ViewBuilder private func batchFilterSample(_ preset:JournalPhotoFilter.Preset,representative:PersonalLayer?) -> some View {
        let selected = !draft.mixed(.photos){$0.photoFilter?.preset ?? .original} &&
            (representative?.photoFilter?.preset ?? .original)==preset
        Button {chooseFilter(preset)} label:{
            VStack(spacing:3) {
                if let store=backgroundStore,var candidate=representative,!candidate.isEmptyPhotoFrame {
                    let value = {var photo=candidate;photo.photoFilter=JournalPhotoFilter(preset:preset,intensity:candidate.photoFilter?.intensity ?? 100);return photo}()
                    JournalThumbnail(store:store,key:value.sticker,tier:.small,showProgress:false){image in
                        let size=value.logicalSize()
                        let unit=min(52/max(1,size.width),40/max(1,size.height))
                        PaperObjectArt(layer:value,image:image,unit:unit)
                            .frame(width:size.width*unit,height:size.height*unit)
                            .frame(width:56,height:44)
                    }.frame(width:56,height:44)
                } else {
                    Image(systemName:"photo").frame(width:56,height:44)
                }
                Text(MomentL10n.text(preset.rawValue)).font(.caption2).lineLimit(1)
            }.padding(3).background(ink.opacity(selected ? 0.14:0.04),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).accessibilityIdentifier("batch-filter-"+preset.rawValue)
            .accessibilityLabel(MomentL10n.text(preset.rawValue))
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
    private enum PaperSection:String,CaseIterable,Identifiable {
        case all="All",finish="Paper",colors="Color",patterns="Pattern",photos="Photos",live="Live"
        var id:String {rawValue}
    }
    @State private var paperSection:PaperSection = .all
    @State private var paperHex=""
    @State private var paperColorOpen=false
    @State private var paperColorDraft:Color = .white
    @State private var paperColorBaseline:PersonalPage?
    @State private var removeBackground:PaperBackgroundAsset?
    @State private var backgroundRemovalError:String?
    @AppStorage("moments.editor.recent-colors") private var recentColorData=Data()
    private func includesPaper(_ section:PaperSection)->Bool {paperSection == .all || paperSection == section}
    private func choosePaperColor(_ color:JournalRGB) {
        var next=draft;next.background(color);publish(next)
        recentColorData=JournalColorPalette.remember(color,in:recentColorData)
    }

    private var categories:[PageStyleCategory] {
        if paperOnly {return [.paper]}
        return PageStyleCategory.allCases.filter { c in
            c != .look && c != .paper && ((c == .adjust && draft.selected.isEmpty) || !draft.targets(c).isEmpty)
        }
    }
    private var activeCategory:PageStyleCategory {categories.contains(category) ? category : (categories.first ?? .stickers)}
    private func publish(_ next:PageStyleDraft) {
        update(next)
        if !adjusting {apply()}
    }
    private func edit(_ c:PageStyleCategory,_ action:(inout PersonalLayer)->Void) {
        var next=draft;next.edit(c,action);publish(next)
    }
    private func choice(_ title:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            Text(MomentL10n.text(title)).font(.caption2).lineLimit(1).padding(.horizontal,9)
                .frame(minWidth:44,minHeight:44)
                .background(ink.opacity(0.065),in:Capsule()).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func knob(_ title:String,value:Double,range:ClosedRange<Double>,mixed:Bool=false,action:@escaping(Double)->Void)->some View {
        HStack {
            VStack(alignment:.leading,spacing:1) {
                Text(MomentL10n.text(title)).font(.caption2)
                if mixed {Text(MomentL10n.text("Mixed")).font(.caption2).foregroundStyle(.secondary)}
            }.frame(minWidth:52,alignment:.leading)
            Slider(value:Binding(get:{value},set:action),in:range,onEditingChanged:{active in
                adjusting=active
                if !active {apply()}
            }).tint(ink)
                .accessibilityLabel(MomentL10n.text(title))
                .accessibilityValue(mixed ? MomentL10n.text("Mixed"):String(format:"%.2f",value))
        }.frame(minHeight:44)
    }
    private func backgroundFramingControls(_ asset:PaperBackgroundAsset,store:PersonalStore)->some View {
        let value=draft.page.backgroundFraming ?? .initial
        let aspect=340/(draft.page.paperRatio?.height ?? 453.333)
        return HStack(alignment:.center,spacing:12) {
            GeometryReader {geo in
                PaperBackgroundSurface(asset:asset,store:store,framing:value)
                    .overlay {Rectangle().strokeBorder(ink.opacity(0.3),lineWidth:1)}
                    .contentShape(Rectangle()).allowsHitTesting(true)
                    .gesture(DragGesture(minimumDistance:2).simultaneously(with:MagnifyGesture())
                        .onChanged {gesture in
                            if framingStart==nil {framingStart=value;adjusting=true}
                            guard let start=framingStart else{return}
                            let nextValue=start.adjusted(in:geo.size,delta:gesture.first?.translation ?? .zero,
                                magnification:Double(gesture.second?.magnification ?? 1),anchor:gesture.second?.startAnchor ?? .center)
                            var next=draft;next.frameBackground(nextValue);publish(next)
                        }
                        .onEnded {_ in framingStart=nil;adjusting=false;apply()})
                    .accessibilityLabel("Background framing preview")
            }.aspectRatio(aspect,contentMode:.fit).frame(height:92)
            VStack(alignment:.leading,spacing:3) {
                knob("Zoom",value:value.zoom,range:1...4){z in
                    var v=value;v.zoom=z
                    var next=draft;next.frameBackground(v);publish(next)
                }
                choice("Reset framing"){var next=draft;next.frameBackground(.initial);publish(next)}
            }
        }
    }

    private func colors(_ title:String,current:JournalRGB?,mixed:Bool=false,apply:@escaping(JournalRGB?)->Void)->some View {
        ScrollView(.horizontal) {
        HStack(spacing:4) {
            VStack(alignment:.leading,spacing:1) {
                Text(MomentL10n.text(title)).font(.caption2)
                if mixed {Text(MomentL10n.text("Mixed")).font(.caption2).foregroundStyle(.secondary)}
            }
            ForEach(Array([JournalRGB(r:1,g:1,b:1),JournalRGB(r:0.18,g:0.18,b:0.18),JournalRGB(r:0.96,g:0.91,b:0.84),JournalRGB(r:0.74,g:0.82,b:0.74),JournalRGB(r:0.67,g:0.47,b:0.37)].enumerated()),id:\.offset) {_,color in
                Button {apply(color)} label:{
                    Circle().fill(color.color).overlay {Circle().strokeBorder(ink.opacity(!mixed && current==color ? 0.8:0.15),lineWidth:!mixed && current==color ? 2:1)}
                        .frame(width:22,height:22).frame(minWidth:44,minHeight:44).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            choice("None"){apply(nil)}
        }
        }.scrollIndicators(.hidden)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            if !paperOnly {
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(categories) {c in
                        Button {category=c} label:{
                            Text(MomentL10n.text(c.rawValue)).font(.caption.weight(activeCategory==c ? .semibold:.regular))
                                .padding(.horizontal,8).frame(minWidth:44,minHeight:44)
                                .background(ink.opacity(activeCategory==c ? 0.14:0.03),in:Capsule()).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityIdentifier("page-style-"+c.rawValue)
                            .accessibilityAddTraits(activeCategory==c ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden).disabled(saving)
            }
            ScrollViewReader {proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:4) {
                        Color.clear.frame(height:0).id("style-controls-start")
                        if !draft.previewPage.fitsPaper {
                            Text(MomentL10n.text("The stickers need more space"))
                                .font(.caption2).foregroundStyle(.secondary)
                        }
                        controls.disabled(saving || failure != nil)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }.scrollIndicators(.hidden)
                    .onChange(of:category) {_,_ in proxy.scrollTo("style-controls-start",anchor:.top)}
            }.frame(maxHeight:.infinity)
            HStack {
                Text(paperOnly ? MomentL10n.text("Paper") : draft.selected.isEmpty ? MomentL10n.text("All") : MomentL10n.format("%lld selected",Int64(draft.selected.count)))
                    .font(.caption2).accessibilityIdentifier("editor-inspector-Style")
                Spacer()
                if saving {ProgressView().controlSize(.small);Text(progress ?? "…").monospacedDigit().font(.caption2)}
                if failure != nil {
                    Button("Retry",action:apply).font(.caption).frame(minHeight:44)
                    Button("Discard",action:discard).font(.caption).frame(minHeight:44)
                }
                Button(action:cancel){Image(systemName:"xmark").frame(width:44,height:44)}.buttonStyle(.plain).accessibilityLabel(paperOnly ? "Close Paper":"Close Style")
            }.frame(minHeight:44)

        }
        .onChange(of:comparingGrade){_,active in compareGrade(active)}
        .onChange(of:comparingPhotos){_,active in comparePhotos(active)}
        .onChange(of:activeCategory){_,_ in compareGrade(false);comparePhotos(false)}
        .onDisappear{compareGrade(false);comparePhotos(false)}
        .confirmationDialog("Remove background from library?",isPresented:Binding(get:{removeBackground != nil},set:{if !$0 {removeBackground=nil}})) {
            Button("Remove",role:.destructive) {
                guard let asset=removeBackground,let store=backgroundStore else{return}
                defer{removeBackground=nil}
                do {try store.removePaperBackground(asset)}
                catch {backgroundRemovalError=error.localizedDescription}
            }
            Button("Cancel",role:.cancel){removeBackground=nil}
        } message:{Text("Only unused backgrounds can be removed. Existing journal pages and undo history are protected.")}
        .alert("Could not remove background",isPresented:Binding(get:{backgroundRemovalError != nil},set:{if !$0 {backgroundRemovalError=nil}})) {
            Button("OK"){backgroundRemovalError=nil}
        } message:{Text(backgroundRemovalError ?? "")}
        .sheet(isPresented:$paperColorOpen,onDismiss:{paperColorBaseline=nil}) {
            VStack(spacing:12) {
                HStack {
                    Button("Cancel"){paperColorOpen=false}
                    Spacer()
                    Text(MomentL10n.text("Paper color")).font(.headline)
                    Spacer()
                    Button("Done"){
                        guard draft.selected.isEmpty,draft.source==paperColorBaseline,
                              let rgb=JournalRGB(color:paperColorDraft) else {paperColorOpen=false;return}
                        choosePaperColor(rgb);paperHex=JournalColorPalette.hex(rgb);paperColorOpen=false
                    }.fontWeight(.semibold)
                }.frame(minHeight:44)
                ColorPicker("Color",selection:$paperColorDraft,supportsOpacity:false).frame(minHeight:44)
                RoundedRectangle(cornerRadius:10).fill(paperColorDraft).frame(height:44)
            }.padding(20).presentationDetents([.height(220),.medium]).presentationDragIndicator(.visible)
        }
    }
    @ViewBuilder private var controls:some View {
        let layer=draft.targets(activeCategory).first
        switch activeCategory {
        case .look:
            HStack {
                ForEach(Array(["Original","Clean","Soft","Studio"].enumerated()),id:\.offset) {i,name in
                    choice(name) {var next=draft;next.look(i);publish(next)}
                }
            }
        case .stickers:
            HStack {
                choice("Art",action:art).accessibilityIdentifier("page-style-art")
                ForEach(JournalStrokePattern.allCases,id:\.self) {p in choice(p.rawValue){edit(.stickers){$0.outlinePattern=p}}}
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(StickerEdge.allCases,id:\.self) {edge in
                        choice(edge.rawValue){edit(.stickers){$0.edge=edge;$0.outlinePattern=nil;$0.customEdge=nil}}
                    }
                }
            }.scrollIndicators(.hidden)
            HStack {
                ForEach(Array(["None","Soft","Raised"].enumerated()),id:\.offset) {i,name in
                    choice(name){edit(.stickers){$0.shadow=i>0;$0.raisedShadow=i==2}}
                }
            }
            colors("Edge color",current:layer?.customEdge,mixed:draft.mixed(.stickers){$0.customEdge}){v in edit(.stickers){$0.customEdge=v}}
            knob("Width",value:layer?.displayEdgeWidth ?? 3,range:1...6,mixed:draft.mixed(.stickers){$0.displayEdgeWidth}){v in edit(.stickers){$0.edgeWidth=v}}
            knob("Gap",value:layer?.outlineGap ?? 0,range:0...12,mixed:draft.mixed(.stickers){$0.outlineGap ?? 0}){v in edit(.stickers){$0.outlineGap=v}}
            knob("Opacity",value:layer?.displayOpacity ?? 1,range:0.15...1,mixed:draft.mixed(activeCategory){$0.displayOpacity}){v in edit(.stickers){$0.objectOpacity=v}}
            colors("Paper backing",current:layer?.backing,mixed:draft.mixed(.stickers){$0.backing}){v in edit(.stickers){$0.backing=v}}
        case .text:
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(PageTextPreset.allCases,id:\.self) {preset in
                        choice(preset.rawValue) {var next=draft;next.textPreset(preset);publish(next)}
                    }
                }
            }.scrollIndicators(.hidden)
            ScrollView(.horizontal) {
                HStack {ForEach(NoteTypeface.allCases,id:\.self){face in choice(face.rawValue){edit(.text){$0.typeface=face;$0.fontPostScriptName=nil}}}}
            }.scrollIndicators(.hidden)
            HStack {
                choice("Bold"){let value = !draft.targets(.text).allSatisfy{$0.bold==true};edit(.text){$0.bold=value}}
                choice("Italic"){let value = !draft.targets(.text).allSatisfy{$0.italic==true};edit(.text){$0.italic=value}}
                choice("Underline"){let value = !draft.targets(.text).allSatisfy{$0.underlined==true};edit(.text){$0.underlined=value}}
                choice("Original"){edit(.text){$0.bold=false;$0.italic=false;$0.underlined=false}}
                choice("+"){edit(.text){$0.fontSize=min(36,$0.noteSize+1)}}
                choice("−"){edit(.text){$0.fontSize=max(11,$0.noteSize-1)}}
            }
            colors("Color",current:layer?.customInk,mixed:draft.mixed(.text){$0.customInk}){v in edit(.text){$0.customInk=v}}
            colors("Background",current:layer?.textBackground,mixed:draft.mixed(.text){$0.textBackground}){v in edit(.text){$0.textBackground=v}}
            colors("Highlight",current:layer?.highlight,mixed:draft.mixed(.text){$0.highlight}){v in edit(.text){$0.highlight=v}}
            colors("Outline",current:layer?.textEffects.strokeColor,mixed:draft.mixed(.text){$0.textEffects.strokeColor}){v in edit(.text){$0.changeTextEffects{$0.strokeColor=v}}}
            knob("Text outline",value:layer?.textEffects.stroke ?? 0,range:0...3,mixed:draft.mixed(.text){$0.textEffects.stroke}){v in edit(.text){$0.changeTextEffects{$0.stroke=v}}}
            knob("Text shadow",value:layer?.textEffects.shadow ?? 0,range:0...8,mixed:draft.mixed(.text){$0.textEffects.shadow}){v in edit(.text){$0.changeTextEffects{$0.shadow=v}}}
            knob("Background padding",value:layer?.textEffects.padding ?? 0,range:0...16,mixed:draft.mixed(.text){$0.textEffects.padding}){v in edit(.text){$0.changeTextEffects{$0.padding=v}}}
            knob("Background corners",value:layer?.textEffects.corner ?? 0,range:0...24,mixed:draft.mixed(.text){$0.textEffects.corner}){v in edit(.text){$0.changeTextEffects{$0.corner=v}}}
            knob("Background opacity",value:layer?.textEffects.opacity ?? 1,range:0...1,mixed:draft.mixed(.text){$0.textEffects.opacity}){v in edit(.text){$0.changeTextEffects{$0.opacity=v}}}
            choice("Reset effects"){edit(.text){$0.textAppearance=nil}}
            HStack {ForEach(NoteAlignment.allCases,id:\.self){a in choice(a.rawValue){edit(.text){$0.alignment=a}}}}
            knob("Letters",value:layer?.letterSpacing ?? 0,range:0...5,mixed:draft.mixed(.text){$0.letterSpacing ?? 0}){v in edit(.text){$0.letterSpacing=v}}
            knob("Lines",value:layer?.lineSpacing ?? 0,range:0...12,mixed:draft.mixed(.text){$0.lineSpacing ?? 0}){v in edit(.text){$0.lineSpacing=v}}
        case .photos:
            ScrollView(.horizontal) {
                HStack {ForEach(JournalPhotoShape.allCases,id:\.self){shape in choice(shape.rawValue){edit(.photos){$0.photoShape=shape;$0.photoContour=nil;if !shape.isRectangular && $0.photoFrame?.requiresRectangle==true {$0.photoFrame = .white}}}}}
            }.scrollIndicators(.hidden)
            ScrollView(.horizontal) {
                HStack {ForEach(PhotoFrameStyle.selectable,id:\.self){frame in choice(frame.rawValue){edit(.photos){if !frame.requiresRectangle || ($0.displayPhotoShape.isRectangular && ($0.photoContour==nil || $0.photoContour?.kind == .rounded)) {$0.photoFrame=frame}}}}}
            }.scrollIndicators(.hidden)
            knob("Corners",value:layer?.cornerFraction ?? 0,range:0...0.5,mixed:draft.mixed(.photos){$0.cornerFraction ?? 0}){v in edit(.photos){if $0.displayPhotoShape.isRectangular {$0.cornerFraction=v}}}
            knob("Light",value:layer?.photoBrightness ?? 0,range:-0.25...0.25,mixed:draft.mixed(.photos){$0.photoBrightness ?? 0}){v in edit(.photos){$0.photoBrightness=v}}
            knob("Color",value:layer?.photoSaturation ?? 1,range:0...2,mixed:draft.mixed(.photos){$0.photoSaturation ?? 1}){v in edit(.photos){$0.photoSaturation=v}}
            ScrollView(.horizontal) {
                HStack {ForEach(JournalGradeChannel.allCases) {channel in choice(channel.rawValue){photoGradeChannel=channel}}}
            }.scrollIndicators(.hidden)
            knob(photoGradeChannel.rawValue,value:Double((layer?.photoGrade ?? .init())[keyPath:photoGradeChannel.key]),range:photoGradeChannel.range,mixed:draft.mixed(.photos){($0.photoGrade ?? .init())[keyPath:photoGradeChannel.key]}){v in edit(.photos){$0.photoGrade=($0.photoGrade ?? .init()).adjusting(photoGradeChannel,v).nonNeutral}}
            knob("Border",value:layer?.photoBorderWidth ?? 0,range:0...12,mixed:draft.mixed(.photos){$0.photoBorderWidth ?? 0}){v in edit(.photos){$0.photoBorderWidth=v}}
            colors("Border color",current:layer?.photoBorderColor,mixed:draft.mixed(.photos){$0.photoBorderColor}){v in edit(.photos){$0.photoBorderColor=v}}
            knob("Opacity",value:layer?.displayOpacity ?? 1,range:0.15...1,mixed:draft.mixed(activeCategory){$0.displayOpacity}){v in edit(.photos){$0.objectOpacity=v}}
            ScrollView(.horizontal) {
                HStack {
                    ForEach(FilterShelf.allCases,id:\.self){shelf in
                        Button {filterShelf=shelf} label:{
                            Text(MomentL10n.text(shelf.rawValue)).font(.caption2)
                                .padding(.horizontal,9).frame(minHeight:44)
                                .background(ink.opacity(filterShelf==shelf ? 0.14:0.04),in:Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(filterShelf==shelf ? .isSelected:[])
                    }
                    if let layer {
                        let active=layer.photoFilter?.preset ?? .original
                        choice(filterFavorites.contains(active.rawValue) ? "Unfavorite":"Favorite"){favoriteFilter(active)}
                    }
                }
            }.scrollIndicators(.hidden)
            if shelfPresets.isEmpty {Text(MomentL10n.text("No filters found")).font(.caption2)}
            else {
                ScrollView(.horizontal) {
                    HStack(spacing:5){ForEach(shelfPresets){preset in batchFilterSample(preset,representative:layer)}}
                }.scrollIndicators(.hidden)
            }
            knob("Intensity",value:Double(layer?.photoFilter?.intensity ?? 100),range:0...100,mixed:draft.mixed(.photos){$0.photoFilter?.intensity ?? 100}){v in edit(.photos){var filter=$0.photoFilter ?? .init();filter.intensity=Int(v.rounded());$0.photoFilter=filter}}
            ScrollView(.horizontal) {
                HStack {
                    choice("Shadow"){edit(.photos){$0.shadow=true}}
                    choice("None"){edit(.photos){$0.shadow=false}}
                    choice("Reset channel"){var next=draft;next.resetPhotoGradeChannel(photoGradeChannel);publish(next)}
                        .accessibilityIdentifier("batch-photo-reset-channel")
                    choice("Reset"){edit(.photos){$0.photoGrade=nil;$0.photoFilter=nil;$0.photoBrightness=nil;$0.photoSaturation=nil}}
                    Text(MomentL10n.text("Compare")).font(.caption2).padding(10)
                        .frame(minHeight:44).contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance:0).updating($comparingPhotos){_,state,_ in state=true})
                        .accessibilityIdentifier("batch-photo-grade-compare")
                }
            }.scrollIndicators(.hidden).onDisappear{comparePhotos(false)}
        case .adjust:
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(JournalGradeChannel.allCases,id:\.self){channel in
                        Button {pageGradeChannel=channel} label:{
                            Text(MomentL10n.text(channel.rawValue)).font(.caption2)
                                .padding(.horizontal,9).frame(minHeight:44)
                                .background(ink.opacity(pageGradeChannel==channel ? 0.14:0.03),in:Capsule())
                        }.buttonStyle(.plain).accessibilityIdentifier("page-grade-"+channel.rawValue)
                    }
                }
            }.scrollIndicators(.hidden)
            let grade=draft.page.pageGrade ?? ArtStudioColorGrade()
            knob(pageGradeChannel.rawValue,value:Double(grade[keyPath:pageGradeChannel.key]),range:pageGradeChannel.range){v in
                var next=draft;next.grade(grade.adjusting(pageGradeChannel,v));publish(next)
            }
            HStack {
                choice("Reset"){var next=draft;next.grade(grade.adjusting(pageGradeChannel,0));publish(next)}
                choice("Reset all"){var next=draft;next.grade(nil);publish(next)}
                Text(MomentL10n.text("Compare")).font(.caption2).padding(10)
                    .frame(minHeight:44).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance:0).updating($comparingGrade){_,state,_ in state=true})
                    .accessibilityIdentifier("page-grade-compare")
            }.onDisappear{compareGrade(false)}
        case .paper:
            ScrollView(.horizontal) {
                HStack(spacing:4) {
                    ForEach(PaperSection.allCases.filter { section in
                        switch section {
                        case .patterns:return draft.page.paperRatio == .portrait
                        case .photos,.live:return backgroundStore != nil
                        default:return true
                        }
                    }) {section in
                        Button {paperSection=section} label:{
                            Text(MomentL10n.text(section.rawValue)).font(.caption2)
                                .padding(.horizontal,9).frame(minWidth:44,minHeight:44)
                                .background(ink.opacity(paperSection==section ? 0.14:0.04),in:Capsule())
                        }.buttonStyle(.plain).accessibilityIdentifier("paper-section-"+section.rawValue)
                            .accessibilityAddTraits(paperSection==section ? .isSelected:[])
                    }
                }
            }.scrollIndicators(.hidden)
            if includesPaper(.finish) {
            HStack {
                ForEach(PaperFinish.allCases,id:\.self) {finish in
                    choice(finish.rawValue){var next=draft;next.finish(finish);publish(next)}
                        .accessibilityIdentifier("paper-"+finish.rawValue)
                        .accessibilityAddTraits(draft.page.finish==finish ? .isSelected:[])
                }
            }
            }
            if includesPaper(.colors) {
            ScrollView(.horizontal) {
                HStack(spacing:8) {
                    ForEach([UInt32(0xFFFFFF),0xF7F3E8,0xE5D9CE,0xDCE5D8,0xDCE5E9,0xC9B9C7,0x9D8173,0x47584C,0x363B46,0x2547C7],id:\.self){hex in
                        let color=CompositionPaperStyle.rgb(hex)
                        Button {choosePaperColor(color)} label:{
                            Circle().fill(color.color).frame(width:29,height:29)
                                .overlay{Circle().strokeBorder(ink.opacity(draft.page.paperColor==color ? 0.85:0.15),lineWidth:draft.page.paperColor==color ? 2:1)}
                                .frame(width:44,height:44)
                        }.buttonStyle(.plain).accessibilityLabel(MomentL10n.text("Paper color")+" "+String(hex,radix:16))
                    }
                }
            }.scrollIndicators(.hidden)
            if paperSection == .colors {
                ScrollView(.horizontal) {
                    HStack(spacing:4) {
                        ForEach(Array(JournalColorPalette.colors(recentColorData).enumerated()),id:\.offset) {_,color in
                            Button {choosePaperColor(color)} label:{
                                Circle().fill(color.color).frame(width:25,height:25)
                                    .overlay {Circle().strokeBorder(ink.opacity(draft.page.paperColor==color ? 0.85:0.15),lineWidth:draft.page.paperColor==color ? 2:1)}
                                    .frame(width:44,height:44)
                            }.buttonStyle(.plain).accessibilityLabel(JournalColorPalette.hex(color))
                                .accessibilityAddTraits(draft.page.paperColor==color ? .isSelected:[])
                        }
                    }
                }.scrollIndicators(.hidden)
                HStack {
                    Button {
                        paperColorBaseline=draft.source
                        paperColorDraft=(draft.page.paperColor ?? draft.page.compositionPaper?.color ?? JournalRGB(r:1,g:1,b:1)).color
                        paperColorOpen=true
                    } label:{
                        Circle().strokeBorder(AngularGradient(colors:[.red,.orange,.yellow,.green,.cyan,.blue,.purple,.red],center:.center),lineWidth:3)
                            .frame(width:28,height:28).frame(width:44,height:44)
                    }.buttonStyle(.plain).accessibilityLabel("Custom paper color")
                    Text("HEX").font(.caption2)
                    TextField("#RRGGBB",text:$paperHex)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(.system(.caption,design:.monospaced))
                        .accessibilityIdentifier("paper-custom-hex")
                        .onSubmit {if let color=JournalColorPalette.parse(paperHex) {choosePaperColor(color)}}
                    choice("Set"){if let color=JournalColorPalette.parse(paperHex){choosePaperColor(color)}}
                        .disabled(JournalColorPalette.parse(paperHex)==nil)
                        .accessibilityIdentifier("paper-custom-hex-set")
                }.frame(minHeight:44)
            }
            }
            if includesPaper(.patterns),draft.page.paperRatio == .portrait {
                HStack {
                    ForEach([CompositionPaperStyle.Background.ocean,.forest]) {background in
                        Button {var next=draft;next.paperArtwork(background);publish(next)} label:{
                            VStack(spacing:3) {
                                if let asset=background.asset {Image(asset).resizable().scaledToFill().frame(width:58,height:54).clipped().clipShape(RoundedRectangle(cornerRadius:5))}
                                Text(MomentL10n.text(background.rawValue)).font(.caption2)
                            }
                        }.buttonStyle(.plain).accessibilityIdentifier("paper-background-"+background.rawValue)
                            .accessibilityAddTraits(draft.page.compositionPaper?.background == background ? .isSelected : [])
                    }
                }
            }
            if let store=backgroundStore,includesPaper(.photos) || includesPaper(.live) {
                ScrollView(.horizontal) {
                    HStack(spacing:8) {
                        Button(action:importBackground) {
                            VStack(spacing:4) {Image(systemName:"plus").frame(width:58,height:54).background(ink.opacity(0.08),in:RoundedRectangle(cornerRadius:5));Text("Import").font(.caption2)}
                        }.buttonStyle(.plain).accessibilityIdentifier("paper-import-background")
                        ForEach(store.paperBackgroundAssets.filter {asset in
                            paperSection == .all || (paperSection == .live ? asset.movie != nil : asset.movie == nil)
                        }) {asset in
                            Button {var next=draft;next.customPaper(asset);publish(next)} label:{
                                VStack(spacing:4) {
                                    PaperBackgroundSurface(asset:asset,store:store)
                                        .frame(width:58,height:54).clipShape(RoundedRectangle(cornerRadius:5))
                                        .overlay {RoundedRectangle(cornerRadius:5).strokeBorder(draft.page.paperBackground==asset ? ink:Color.clear,lineWidth:2)}
                                    Text(asset.movie==nil ? "Photo":"Live").font(.caption2)
                                }.frame(width:64).frame(minHeight:76).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("paper-asset-"+asset.id)
                                .accessibilityAddTraits(draft.page.paperBackground==asset ? .isSelected:[])
                                .contextMenu {
                                    Button(role:.destructive) {removeBackground=asset} label:{Label("Remove from library",systemImage:"trash")}
                                        .disabled(!store.canRemovePaperBackground(asset) || draft.page.paperBackground==asset)
                                }
                        }
                    }
                }.scrollIndicators(.hidden)
                if let asset=draft.page.paperBackground {backgroundFramingControls(asset,store:store)}
                if draft.page.paperBackground?.movie != nil {Text("Hold the paper to preview motion").font(.caption2).foregroundStyle(.secondary)}
            }
            choice("Original") {var next=draft;next.background(nil);publish(next)}
        case .decor:
            colors("Color",current:layer?.decoration?.color){v in edit(.decor){
                if $0.decoration?.canTintKit==true {$0.decoration?.kitTint=v}
                else if $0.decoration?.isKitVector != true && $0.decoration?.isKitComponentFixedColor != true,let v {$0.decoration?.color=v}
            }}
            knob("Opacity",value:layer?.displayOpacity ?? 1,range:0.15...1,mixed:draft.mixed(activeCategory){$0.displayOpacity}){v in edit(.decor){$0.objectOpacity=v}}
            HStack {ForEach(JournalStrokePattern.allCases.filter{$0 != .none},id:\.self){p in choice(p.rawValue){edit(.decor){if $0.decoration?.isKitArtwork != true {$0.decoration?.pattern=p}}}}}
        }
    }
}
