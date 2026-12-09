import SwiftUI
import UIKit

enum JournalCompositionTab:String,CaseIterable,Identifiable {
    case layouts="Layout", templates="Templates", paper="Paper"
    var id:String{rawValue}
}

/// One composition panel, with real-source thumbnails and a reversible draft.
/// Existing legacy layout choices and art-preview accessibility IDs remain.
@MainActor
struct JournalLayoutReview:View {
    typealias Preset=CompositionV3Planner.Preset
    typealias Style=CompositionV3Planner.Style
    let request:JournalLayoutRequest
    @ObservedObject var store:PersonalStore
    let theme:PaperTheme
    let apply:(PersonalPage)throws->Void
    let applyArt:(PersonalPage,Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void
    let applyComposition:(PersonalPage,Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab:JournalCompositionTab
    @State private var legacy:JournalLayoutTemplate?
    @State private var style:Style?
    @State private var preset:Preset?
    @State private var forest=false
    @State private var paperDraft:CompositionPaperStyle?
    @State private var decorations=true
    @State private var variant=0
    @State private var density=0.5
    @State private var metrics:[UUID:JournalCompositionV3.Metrics]?
    @State private var thumbnails:[String:PersonalPage]=[:]
    @State private var proposed:PersonalPage?
    @State private var generation=0
    @State private var scanAttempt=0
    @State private var readyGeneration:Int?
    private var previewReady:Bool {readyGeneration == generation && proposed != nil && error == nil}
    private var hasChoice:Bool {legacy != nil || style != nil || preset != nil || paperDraft != nil || artDraft != nil}
    @State private var error:String?
    @State private var artRequest:CanvasStickerArtRequest?
    @State private var artDraft:CanvasStickerArtDraft?
    @State private var saving=false
    @State private var progress=0
    @State private var renderTotal=0
    @State private var saveTask:Task<Void,Never>?
    init(request:JournalLayoutRequest,store:PersonalStore,theme:PaperTheme,
         apply:@escaping(PersonalPage)throws->Void,applyArt:@escaping(PersonalPage,Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void,
         applyComposition:@escaping(PersonalPage,Set<UUID>,StickerArtRecipe?,[String:URL])throws->Void) {
        self.request=request;self.store=store;self.theme=theme;self.apply=apply;self.applyArt=applyArt;self.applyComposition=applyComposition
        _tab=State(initialValue:request.initialTab)
        _proposed=State(initialValue:request.source)
        _legacy=State(initialValue:request.initialTab == .layouts ? .everyday:nil)
        _paperDraft=State(initialValue:request.initialTab == .paper ? request.source.compositionPaper ?? CompositionPaperStyle():nil)
    }
    private struct Choice:Identifiable {
        let id:String
        let title:String
        var legacy:JournalLayoutTemplate?=nil
        var style:Style?=nil
        var preset:Preset?=nil
        var forest=false
    }
    private var layouts:[Choice] {
        JournalLayoutTemplate.allCases.map{Choice(id:"layout-template-"+$0.rawValue,title:$0.rawValue,legacy:$0.compositionStyle==nil ? $0:nil,style:$0.compositionStyle)}
    }
    private var templates:[Choice] {
        [Choice(id:"compose-little-things",title:"Little Things",preset:.littleThings),
         Choice(id:"compose-food-diary",title:"Food Diary",preset:.foodDiary),
         Choice(id:"compose-slow-days",title:"Slow Days",preset:.slowDays),
         Choice(id:"compose-object-story",title:"Object Story",preset:.objectStory),
         Choice(id:"compose-moodboard",title:"Moodboard",preset:.moodboard),
         Choice(id:"compose-day-by-day",title:"Day by Day",preset:.dayByDay),
         Choice(id:"compose-paper-journey-ocean",title:"Paper Voyage",preset:.paperJourney),
         Choice(id:"compose-paper-journey-forest",title:"Forest Path",preset:.paperJourney,forest:true)]
    }
    private var isLegacy:Bool{legacy != nil && paperDraft==nil && preset==nil}
    private var temporal:Bool{preset == .dayByDay || preset == .paperJourney}
    private var hasMedia:Bool{request.source.items.contains{$0.hasMedia && $0.locked != true}}
    var body:some View {
        VStack(spacing:10) {
            HStack {
                Button("Cancel"){if saving{saveTask?.cancel()}else{dismiss()}}.frame(minHeight:44)
                Spacer();Text(MomentL10n.text("Compose")).font(.headline);Spacer()
                Button("Apply",action:confirm).frame(minHeight:44).disabled(!previewReady || !hasChoice || saving)
                    .accessibilityIdentifier("apply-auto-layout")
            }.padding(.horizontal,20)
            if let proposed {
                let shown=artDraft?.preview(on:proposed) ?? proposed
                ScrollView {
                    let extent=shown.compositionExtent()
                    let board=PaperBoardGeometry(extent:extent,unit:290/max(1,extent.width))
                    JournalStaticCanvas(page:shown,board:board,visibleHeight:board.size.height,images:artDraft?.images ?? [:],store:store)
                        .background{if let color=shown.paperColor {color.color} else {PersonalPaper(theme:theme,finish:shown.finish)}}
                        .frame(maxWidth:.infinity)
                        .padding(.vertical,6)
                }.scrollIndicators(.hidden).accessibilityIdentifier("auto-layout-preview")
                .overlay(alignment:.topTrailing) {
                    if !previewReady && error == nil {
                        HStack(spacing:6) {ProgressView().controlSize(.small);Text(MomentL10n.text("Preparing layout…")).font(.caption2)}
                            .padding(8).background(.regularMaterial,in:Capsule()).padding(8)
                            .allowsHitTesting(false).accessibilityIdentifier("compose-preview-updating")
                    }
                }
            } else if error==nil {
                Spacer();ProgressView(MomentL10n.text("Preparing layout…"));Spacer()
            } else {Spacer()}
            HStack(spacing:12) {
                if (legacy != nil || style != nil || preset != nil) && !temporal {
                    Button {variant=(variant+1)%6;invalidate()} label:{Label(MomentL10n.text("Try another layout"),systemImage:"shuffle").font(.caption)}
                        .frame(minHeight:44).accessibilityIdentifier(isLegacy ? "layout-rearrange":"compose-shuffle")
                }
                Spacer()
                if preset != nil {
                    Toggle(MomentL10n.text("Decor"),isOn:Binding(get:{decorations},set:{decorations=$0;invalidate()}))
                        .labelsHidden().accessibilityLabel("Template decorations").accessibilityIdentifier("compose-decorations")
                    Text(MomentL10n.text("Decor")).font(.caption)
                }
                if let proposed,proposed.items.contains(where:{$0.isSticker && $0.locked != true}) {
                    Button {
                        let ids=Set(proposed.items.filter{$0.isSticker && $0.locked != true}.map(\.id))
                        artRequest=CanvasStickerArtRequest(day:request.day,source:proposed,initial:artDraft?.selected ?? ids,allowed:ids,
                            initialRecipe:artDraft == nil ? .init():artDraft?.recipe)
                    } label:{Label(MomentL10n.text("Art"),systemImage:"paintbrush.pointed").frame(minHeight:44)}
                        .buttonStyle(.plain).accessibilityIdentifier("layout-art-open")
                }
            }.padding(.horizontal,20).disabled(saving || !previewReady)
            Picker("Compose mode",selection:$tab){ForEach(JournalCompositionTab.allCases){Text(MomentL10n.text($0.rawValue)).tag($0)}}
                .pickerStyle(.segmented).padding(.horizontal,20).accessibilityIdentifier("compose-mode").disabled(saving)
            if tab == .paper {
                paperControls.padding(.horizontal,20).disabled(saving)
            } else {
                choiceStrip(tab == .templates ? templates:layouts).disabled(saving)
                if (style != nil || preset != nil) && !temporal {
                    HStack {Text(MomentL10n.text("Spacing")).font(.caption);Slider(value:Binding(get:{density},set:{density=$0;invalidate()}),in:0...1)
                            .accessibilityIdentifier("compose-density")}.padding(.horizontal,20)
                }
                if temporal && tab == .layouts {Text(MomentL10n.text("Choose a layout to leave the time template.")).font(.caption2).foregroundStyle(.secondary)}
            }
            if saving {HStack{ProgressView();Text("\(progress) / \(renderTotal)").monospacedDigit()}.font(.caption).accessibilityIdentifier("layout-art-saving")}
            if let error {HStack {Text(error).font(.caption).foregroundStyle(.secondary);Button("Retry"){if metrics==nil {error=nil;scanAttempt &+= 1}else{invalidate()}}.font(.caption).disabled(saving)}.padding(.horizontal)}
            if request.source.items.contains(where:{$0.locked==true}) {Text(MomentL10n.text("Locked objects stay in place.")).font(.caption2).foregroundStyle(.secondary)}
        }
        .foregroundStyle(theme.ink).padding(.vertical,10)
        .background {Color(red:0.997,green:0.991,blue:0.979).ignoresSafeArea()}
        .sheet(item:$artRequest){art in CanvasStickerArtReview(request:art,store:store,theme:theme,configure:{artDraft=$0}){_,_,_ in throw PersonalStorageError.invalid}}
        .interactiveDismissDisabled(saving).onDisappear{saveTask?.cancel()}
        .task(id:scanAttempt) {
            do {
                let result=try await JournalCompositionV3.prepare(request.source,store:store)
                try Task.checkCancellation();metrics=result;invalidate()
                // Actual source thumbnails, not icon stand-ins or unrelated images.
                for choice in layouts+templates {
                    try Task.checkCancellation()
                    // Let the selected full-size preview settle before computing
                    // the next thumbnail; avoid queueing multiple main-thread layouts.
                    try await Task.sleep(for:.milliseconds(35))
                    if let p=try? await thumbnail(choice,metrics:result){try Task.checkCancellation();thumbnails[choice.id]=p}
                    await Task.yield()
                }
            } catch is CancellationError {} catch {self.error=error.localizedDescription}
        }
        .task(id:generation){
            guard let metrics else{return}
            let revision=generation
            do {
                // Coalesce rapid slider/selection changes. Keep the last
                // completed preview visible, but never allow stale Apply.
                try await Task.sleep(for:.milliseconds(75))
                try Task.checkCancellation()
                let result=try await makeProposal(metrics)
                try Task.checkCancellation()
                guard revision==generation else{return}
                withAnimation(JournalMotion.local(reduced:reduceMotion)) {
                    proposed=result;readyGeneration=revision;error=nil
                }
            } catch is CancellationError {} catch {
                guard revision==generation else{return}
                readyGeneration=nil;self.error=error.localizedDescription
            }
        }
    }
    private func invalidate(){readyGeneration=nil;error=nil;generation &+= 1}
    private func choiceTitle(_ c:Choice)->String {
        guard c.style != nil else{return MomentL10n.text(c.title)}
        let key="Composition layout "+c.title
        let translated=MomentL10n.text(key)
        return translated==key ? c.title:translated
    }
    private func selected(_ c:Choice)->Bool {
        if let p=c.preset{return preset==p && (p != .paperJourney || forest==c.forest)}
        if let l=c.legacy{return legacy==l}
        return c.style != nil && (style ?? preset?.style)==c.style && legacy==nil
    }
    private func choose(_ c:Choice) {
        if let p=c.preset {
            preset=p;forest=c.forest;legacy=nil;style=nil;paperDraft=CompositionPaperStyle.preset(p,forest:c.forest);decorations=true;variant=0;density=0.5
        } else if let l=c.legacy {
            // The historical layout tools still work exactly as before. While
            // styling a preset, use their closest modern composition instead.
            if preset != nil || paperDraft != nil {style=l == .photos ? .focus:l == .collage ? .collage:.collection;legacy=nil}
            else {legacy=l;style=nil}
        } else if let next=c.style {
            if temporal {preset=nil;paperDraft=nil;decorations=true}
            legacy=nil;style=next
        }
        invalidate()
    }
    private func choiceStrip(_ choices:[Choice])->some View {
        ScrollView(.horizontal){
            LazyHStack(spacing:10){ForEach(choices){choice in
                Button{choose(choice)}label:{
                    VStack(spacing:4){
                        if let p=thumbnails[choice.id] {
                            let extent=p.compositionExtent()
                            let unit=66/max(1,extent.width)
                            let board=PaperBoardGeometry(extent:extent,unit:unit)
                            JournalStaticCanvas(page:p,board:board,visibleHeight:min(88,board.size.height),store:store)
                                .frame(width:66,height:88,alignment:.top).clipped()
                                .background{PersonalPaper(theme:theme,finish:p.finish)}.allowsHitTesting(false)
                        } else {ProgressView().frame(width:66,height:88)}
                        Text(choiceTitle(choice)).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                    }.frame(width:88).frame(minHeight:111).padding(.vertical,3)
                        .background(theme.tint.opacity(selected(choice) ? 0.85:0.13),in:RoundedRectangle(cornerRadius:10))
                }.buttonStyle(.plain).accessibilityIdentifier(choice.id).accessibilityAddTraits(selected(choice) ? .isSelected:[])
                    .disabled(choice.preset != nil && !hasMedia)
            }}.padding(.horizontal,20)
        }.scrollIndicators(.hidden)
    }
    private func thumbnail(_ choice:Choice,metrics:[UUID:JournalCompositionV3.Metrics])async throws->PersonalPage {
        if let l=choice.legacy{return try JournalAutoLayout.preview(request.source,template:l)}
        return try await JournalCompositionV3.previewProposal(source:request.source,day:request.day,metrics:metrics,style:choice.style,preset:choice.preset,
            paper:choice.preset.map{CompositionPaperStyle.preset($0,forest:choice.forest)})
    }
    private func makeProposal(_ metrics:[UUID:JournalCompositionV3.Metrics])async throws->PersonalPage {
        if let legacy,isLegacy{return try JournalAutoLayout.preview(request.source,template:legacy,variant:variant)}
        return try await JournalCompositionV3.previewProposal(source:request.source,day:request.day,metrics:metrics,style:style,preset:preset,paper:paperDraft,
            decorations:decorations,density:density,variant:variant)
    }
    private var currentPaper:CompositionPaperStyle {paperDraft ?? proposed?.compositionPaper ?? request.source.compositionPaper ?? CompositionPaperStyle()}
    private func editPaper(_ edit:(inout CompositionPaperStyle)->Void) {
        var p=currentPaper;edit(&p)
        if p.background != .color {p.ratio = .portrait}
        if style==nil && preset==nil {
            let extent=request.source.compositionExtent()
            let count=max(1,min(740,Int(ceil(max(340,extent.maxY)/p.ratio.height))))
            p.sectionTops=(0..<count).map{Double($0)*Double(p.ratio.height+16)}
        } else {p.sectionTops=[0]}
        if let old=legacy{style=old == .photos ? .focus:old == .collage ? .collage:.collection;legacy=nil}
        paperDraft=p;invalidate()
    }
    private var paperControls:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:8){
                HStack {
                    Text(MomentL10n.text("Background")).font(.caption)
                    Spacer()
                    Picker("Background",selection:Binding(get:{currentPaper.background},set:{v in editPaper{$0.background=v;if v == .ocean{$0.color=CompositionPaperStyle.rgb(0x216A92)}else if v == .forest{$0.color=CompositionPaperStyle.rgb(0x4C5830)}}})){
                        ForEach(CompositionPaperStyle.Background.allCases){Text(MomentL10n.text($0.rawValue)).tag($0)}
                    }.pickerStyle(.menu).accessibilityIdentifier("compose-background")
                }
                if currentPaper.background == .color {
                    HStack {
                        ForEach([UInt32(0xFFFFFF),0xF7F3E8,0xF1E8D8,0xE1E7D8,0xDCE5E9,0x49372F],id:\.self){hex in
                            let color=CompositionPaperStyle.rgb(hex)
                            Button{editPaper{$0.color=color}}label:{Circle().fill(color.color).frame(width:25,height:25).overlay{Circle().strokeBorder(theme.ink.opacity(currentPaper.color==color ? 0.9:0.18),lineWidth:currentPaper.color==color ? 2:1)}}.buttonStyle(.plain)
                        }
                        Spacer();ColorPicker("Paper color",selection:Binding(get:{currentPaper.color.color},set:{v in let c=UIColor(v);var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;if c.getRed(&r,green:&g,blue:&b,alpha:&a){editPaper{$0.color=JournalRGB(r:r,g:g,b:b)}}}),supportsOpacity:false).labelsHidden()
                    }
                    HStack{Text(MomentL10n.text("Texture")).font(.caption);Slider(value:Binding(get:{currentPaper.grain},set:{v in editPaper{$0.grain=v}}),in:0...8).accessibilityIdentifier("compose-paper-grain")}
                }
                HStack{Text(MomentL10n.text("Ratio")).font(.caption);Spacer();Picker("Ratio",selection:Binding(get:{currentPaper.ratio},set:{v in editPaper{$0.ratio=v}})){
                    ForEach(CompositionPaperStyle.Ratio.allCases){Text(MomentL10n.text($0.rawValue)).tag($0)}
                }.pickerStyle(.menu).disabled(currentPaper.background != .color).accessibilityIdentifier("compose-ratio")}
                HStack{Text(MomentL10n.text("Border")).font(.caption);Spacer();Picker("Border",selection:Binding(get:{currentPaper.border},set:{v in editPaper{$0.border=v}})){
                    ForEach(CompositionPaperStyle.Border.allCases){Text(MomentL10n.text($0.rawValue)).tag($0)}
                }.pickerStyle(.menu).accessibilityIdentifier("compose-border")}
                if currentPaper.border != .none {
                    HStack{Text(MomentL10n.text("Width")).font(.caption);Slider(value:Binding(get:{currentPaper.borderWidth},set:{v in editPaper{$0.borderWidth=v}}),in:0.5...4)}
                    HStack{Text(MomentL10n.text("Inset")).font(.caption);Slider(value:Binding(get:{currentPaper.borderInset},set:{v in editPaper{$0.borderInset=v}}),in:0.02...0.16)}
                    ColorPicker("Border color",selection:Binding(get:{currentPaper.borderColor.color},set:{v in let c=UIColor(v);var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;if c.getRed(&r,green:&g,blue:&b,alpha:&a){editPaper{$0.borderColor=JournalRGB(r:r,g:g,b:b)}}}),supportsOpacity:false).font(.caption)
                }
            }
        }.frame(maxHeight:180).scrollIndicators(.hidden)
    }
    private func confirm(){
        guard let proposed,previewReady,hasChoice,!saving else{return}
        if let artDraft {
            saving=true;error=nil;progress=0
            renderTotal=artDraft.recipe==nil ? 0:Set(proposed.items.filter{artDraft.selected.contains($0.id)}.map{$0.artInput(for:artDraft.recipe)}).count
            saveTask=Task {
                do {
                    try await commitCanvasStickerArt(store:store,source:proposed,selected:artDraft.selected,recipe:artDraft.recipe,
                        apply:{files in
                            if isLegacy{try applyArt(proposed,artDraft.selected,artDraft.recipe,files)}
                            else{try applyComposition(proposed,artDraft.selected,artDraft.recipe,files)}
                        },progress:{progress=$0})
                    saving=false;dismiss()
                } catch {saving=false;if !Task.isCancelled{self.error=error.localizedDescription}}
            }
        } else {
            do {if isLegacy{try apply(proposed)}else{try applyComposition(proposed,[],nil,[:])};dismiss()}
            catch {self.error=error.localizedDescription}
        }
    }
}
