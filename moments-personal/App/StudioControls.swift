import SwiftUI
import UniformTypeIdentifiers

enum StudioTool: Int, CaseIterable {
    case template, media, background, layout, style, text, motion
    var title: String {
        studioText(["模板","素材","背景","排版","样式","文字","动效"][rawValue],
                   ["Presets","Media","Paper","Layout","Style","Text","Motion"][rawValue])
    }
    var icon: String {
        ["rectangle.3.group","photo.on.rectangle","square.2.layers.3d","rectangle.split.2x2","slider.horizontal.3","textformat","waveform"][rawValue]
    }
    var identifier: String {
        ["editor-template-menu","editor-content-drawer","editor-paper-style","editor-layout-menu","editor-page-style","editor-add-text","editor-tool-Page motion"][rawValue]
    }
}
struct StudioBookmarks: View {
    let active: StudioTool?
    let theme: PaperTheme
    var offPaperCount=0
    var decorActive=false
    var decor: (() -> Void)? = nil
    let choose: (StudioTool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var marker
    var body: some View {
        HStack(spacing:0) {
            ForEach(decor == nil ? StudioTool.allCases:[.media,.layout,.text,.template,.background,.style,.motion],id:\.self) { tool in
                let selected = active == tool
                Button {
                    if active != tool {UISelectionFeedbackGenerator().selectionChanged()}
                    choose(tool)
                } label: {
                    VStack(spacing:3) {
                        Image(systemName:tool.icon).font(.system(size:17)).frame(height:21)
                            .overlay(alignment:.topTrailing) {
                                if tool == .media && offPaperCount>0 {
                                    Text(String(offPaperCount)).font(.system(size:9,weight:.medium)).monospacedDigit()
                                        .padding(.horizontal,4).padding(.vertical,2)
                                        .background(theme.ink.opacity(0.13),in:Capsule())
                                        .offset(x:12,y:-5).allowsHitTesting(false).accessibilityHidden(true)
                                }
                            }
                        Text(verbatim:tool.title).font(.caption2).lineLimit(1).minimumScaleFactor(0.78)
                    }
                    .padding(.horizontal,2)
                    .frame(minWidth:44,minHeight:54)
                    .contentShape(Rectangle())
                    .background {
                        if selected {
                            UnevenRoundedRectangle(topLeadingRadius:12,topTrailingRadius:12)
                                .fill(Color(red:0.985,green:0.973,blue:0.946))
                                .overlay(alignment:.top) {RoundedRectangle(cornerRadius:2).fill(theme.ink).frame(width:16,height:3)}
                                .matchedGeometryEffect(id:"bookmark",in:marker)
                        }
                    }
                }.buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim:tool.title))
                .accessibilityValue(Text(verbatim:tool == .media && offPaperCount>0 ? String(offPaperCount):""))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(tool.identifier)
                if tool == .text,let decor {
                    Button(action:decor) {
                        VStack(spacing:3) {
                            Image(systemName:"sparkles").font(.system(size:17)).frame(height:21)
                            Text(verbatim:studioText("装饰","Decor")).font(.caption2).lineLimit(1).minimumScaleFactor(0.78)
                        }.padding(.horizontal,2).frame(minWidth:44,minHeight:54)
                            .background(decorActive ? theme.ink.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain)
                        .accessibilityLabel(studioText("添加装饰","Add decoration"))
                        .accessibilityAddTraits(decorActive ? .isSelected:[])
                        .accessibilityIdentifier("editor-direct-decor")
                }
            }
        }.foregroundStyle(theme.ink)
        .animation(JournalMotion.panel(reduced:reduced),value:active)
    }
}

enum StudioCatalogCategory:String,CaseIterable {
    case all,christmas,life,pets,calendar,mine
    var title:String {
        switch self {
        case .all:return studioText("全部","All")
        case .life:return studioText("生活","Life")
        case .christmas:return studioText("圣诞","Noël")
        case .pets:return studioText("宠物","Pets")
        case .calendar:return studioText("时间","Time")
        case .mine:return studioText("我的","Mine")
        }
    }
    func includes(_ recipe:MomentTemplate)->Bool {
        switch self {
        case .all:return true
        case .mine:return false
        case .christmas:return recipe.noelID != nil || recipe.winterLife == .winterwish
        case .pets:return recipe.petLife != nil
        case .calendar:return recipe.periodDriven
        case .life:return !recipe.periodDriven && recipe.noelID == nil && recipe.petLife == nil
        }
    }
}

struct StudioCatalogTabs:View {
    @Binding var category:StudioCatalogCategory
    var body:some View {
        Picker(studioText("分类","Category"),selection:$category) {
            ForEach(StudioCatalogCategory.allCases,id:\.self) { value in
                Text(verbatim:value.title).tag(value)
            }
        }.pickerStyle(.segmented).labelsHidden()
            .frame(minHeight:44)
    }
}

struct StudioTemplatePeriodBar:View {
    let recipe:MomentTemplate
    let change:(MomentTemplate)->Void
    @State private var choosing=false
    var body:some View {
        HStack {
            Button {if let next=recipe.shiftedPeriod(-1) {change(next)}} label:{
                Image(systemName:"chevron.left").frame(width:44,height:44)
            }.accessibilityLabel(studioText("上一期","Previous period"))
            Spacer(minLength:0)
            Button {choosing=true} label:{
                HStack(spacing:4) {
                    Text(recipe.periodTitle).font(.caption.weight(.medium)).monospacedDigit().multilineTextAlignment(.center)
                    Image(systemName:"chevron.down").font(.caption2)
                }.frame(minHeight:44)
            }.accessibilityIdentifier("studio-period-select")
            Spacer(minLength:0)
            Button {if let next=recipe.shiftedPeriod(1) {change(next)}} label:{
                Image(systemName:"chevron.right").frame(width:44,height:44)
            }.accessibilityLabel(studioText("下一期","Next period"))
        }.buttonStyle(.plain)
        .sheet(isPresented:$choosing) {
            StudioPeriodQuickPicker(recipe:recipe,change:change)
                .presentationDetents([.medium,.large])
        }
    }
}

private struct StudioPeriodQuickPicker:View {
    let recipe:MomentTemplate
    let change:(MomentTemplate)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var date:Date
    @State private var year:Int
    @State private var month:Int
    private var calendar:Calendar {recipe.calendarDefinition?.calendar ?? MomentTemplate.calendar}
    private var kind:JournalCalendarRecipe.Kind? {recipe.calendarDefinition?.kind}
    init(recipe:MomentTemplate,change:@escaping(MomentTemplate)->Void) {
        self.recipe=recipe;self.change=change
        let cal=recipe.calendarDefinition?.calendar ?? MomentTemplate.calendar
        let initial=recipe.calendarDefinition?.date ?? recipe.first
        _date=State(initialValue:initial)
        _year=State(initialValue:cal.component(.year,from:initial))
        _month=State(initialValue:cal.component(.month,from:initial))
    }
    private var target:MomentTemplate? {
        let nextDate:Date?
        if kind == .week {nextDate=date}
        else {nextDate=calendar.date(from:DateComponents(year:year,month:kind == .year ? 1:month,day:1,hour:12))}
        guard let nextDate else{return nil}
        let next=recipe.settingPeriod(nextDate)
        return next.valid ? next:nil
    }
    var body:some View {
        NavigationStack {
            VStack(spacing:10) {
                if kind == .week {
                    DatePicker(studioText("选择一周中的任意一天","Choose a day in the week"),selection:$date,displayedComponents:.date)
                        .datePickerStyle(.graphical)
                        .environment(\.calendar,calendar).environment(\.timeZone,calendar.timeZone)
                } else {
                    HStack(spacing:0) {
                        Picker(studioText("年","Year"),selection:$year) {
                            ForEach(min(1900,year)...max(2200,year),id:\.self){value in Text(String(value)).tag(value)}
                        }.pickerStyle(.wheel)
                        if kind != .year {
                            Picker(studioText("月","Month"),selection:$month) {
                                ForEach(1...12,id:\.self){value in Text(calendar.monthSymbols[value-1]).tag(value)}
                            }.pickerStyle(.wheel)
                        }
                    }
                }
                if let target {Text(target.periodTitle).font(.subheadline.weight(.medium)).monospacedDigit()}
                Button(studioText("当前期间","Current period")) {
                    let next=recipe.settingPeriod(.now)
                    if next.valid {change(next);dismiss()}
                }.frame(minHeight:44)
                Spacer(minLength:0)
            }.padding(.horizontal,16)
            .navigationTitle(studioText("选择期间","Choose period")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button(studioText("取消","Cancel")){dismiss()}}
                ToolbarItem(placement:.confirmationAction){
                    Button(studioText("确定","Done")) {
                        if let target {change(target);dismiss()}
                    }.disabled(target==nil)
                }
            }
        }
    }
}

enum StudioWorkspaceTab: String, CaseIterable {
    case templates, fill, group, adjust
    var title: String {
        switch self {
        case .templates: return studioText("模板选择","Templates")
        case .fill: return studioText("填充","Fill")
        case .group: return studioText("整体换位","Arrange")
        case .adjust: return studioText("调整","Adjust")
        }
    }
    var icon: String {
        switch self {
        case .templates: return "rectangle.3.group"
        case .fill: return "plus.rectangle.on.rectangle"
        case .group: return "arrow.left.arrow.right"
        case .adjust: return "slider.horizontal.3"
        }
    }
    static func available(_ recipe:MomentTemplate?) -> [Self] {
        guard let recipe else {return [.templates]}
        return recipe.supportsStructureAdjustment ? allCases : [.templates,.fill,.group]
    }
}

struct StudioWorkspaceDock:View {
    let active:StudioWorkspaceTab
    let recipe:MomentTemplate?
    let ink:Color
    let close:()->Void
    let choose:(StudioWorkspaceTab)->Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        HStack(spacing:2) {
            Button(action:close) {
                Image(systemName:"chevron.left").font(.system(size:17,weight:.medium))
                    .frame(width:44,height:49).contentShape(Rectangle())
            }.accessibilityLabel(studioText("返回编辑工具","Back to editing tools"))
                .accessibilityIdentifier("studio-workspace-back")
            ForEach(StudioWorkspaceTab.available(recipe),id:\.self) { tab in
                Button {
                    if active != tab {UISelectionFeedbackGenerator().selectionChanged()}
                    choose(tab)
                } label:{
                    EditorV3DockGlyph(icon:tab.icon,title:tab.title,active:active == tab,ink:ink)
                        .frame(maxWidth:.infinity)
                        .contentShape(Rectangle())
                }.accessibilityAddTraits(active == tab ? .isSelected:[])
                    .accessibilityIdentifier("studio-workspace-"+tab.rawValue)
            }
        }.buttonStyle(.plain)
            .foregroundStyle(ink)
            .animation(JournalMotion.panel(reduced:reduceMotion),value:active)
    }
}

struct StudioPicker: View {
    let page: PersonalPage
    var previewPage:PersonalPage? = nil
    let store:PersonalStore
    @Binding var drawing:Bool
    @Binding var slotEditing:Bool
    @Binding var workspaceTab:StudioWorkspaceTab
    var groupActive:Bool = false
    var endGroup:()->Void = {}
    var alignGroup:(String)->Void = {_ in}
    var scaleGroup:(Double)->Void = {_ in}
    var stagedImage:(String)->UIImage? = {_ in nil}
    var exportTemplate:()->Void = {}
    let apply: (MomentTemplate?,Set<UUID>?,Bool) -> Void
    let preview: (MomentTemplate,Set<UUID>?,StudioPackage?,Bool) -> Int?
    let commitPreview: () -> Bool
    let discardPreview: () -> Void
    @State private var category:StudioCatalogCategory = .all
    @State private var choice:StudioSelection?
    @State private var selectedTemplate:MomentTemplate?
    @State private var preserveGridOnSelection=false
    @State private var unplacedCount=0
    @State private var reading=false
    @State private var fileReadTask:Task<Void,Never>?
    private var target:PersonalPage {previewPage ?? page}
    private var current:MomentTemplate? {target.studio}
    private var mediaCandidates:[PersonalLayer] {target.studioMediaCandidates}
    private var browsing:Bool {workspaceTab == .templates || current == nil}
    // Free additions on an existing template stay independent unless
    // explicitly included in its media selection.
    private var catalogMedia:[PersonalLayer] {
        if target.studio != nil {return mediaCandidates.filter{$0.studioSlotIndex != nil || $0.studioInstanceMember == true}}
        if target.calendarSheet != nil {return mediaCandidates.filter{$0.calendarSlotDate != nil}}
        return mediaCandidates
    }
    private var catalog:[MomentTemplate] {
        let recipes=MomentTemplate.gallery()
        let media=catalogMedia
        guard !media.isEmpty else{return recipes}
        let subjects=media.map(\.isSticker)
        return recipes.map { recipe in
            let free=store.studioAvailableSlots(recipe,source:target)
            let positions=JournalTemplateSelection.positions(free,for:recipe,existing:media,sameTemplate:target.studio==recipe)
            return (recipe,JournalTemplateSelection.priority(recipe,subjects:subjects,availableCount:free.count,positions:positions))
        }.sorted{$0.1<$1.1}.map{$0.0}
    }
    private func request(_ value:MomentTemplate, keeping:Set<UUID>?=nil,package:StudioPackage?=nil,preserveGrid:Bool=false) {
        drawing=false;slotEditing=false
        guard let count=preview(value,keeping,package,preserveGrid) else{return}
        selectedTemplate=value;unplacedCount=count;preserveGridOnSelection=preserveGrid
        workspaceTab = .templates
    }
    private func resetChoice() {selectedTemplate=nil;unplacedCount=0;preserveGridOnSelection=false;workspaceTab = .templates}
    let media: () -> Void
    var selectGroup: () -> Void = {}
    var adjustStructure: (MomentTemplate,Bool) -> Bool = {_,_ in false}
    var cancelAdjustment: () -> Void = {}
    var removeTheme: () -> Void = {}
    var slot: (Int) -> Void = {_ in}
    let error: (String) -> Void
    @AppStorage(MomentTemplate.savedKey) private var saved = Data()
    @AppStorage(MomentTemplate.libraryKey) private var libraryData = Data()
    @State private var managingPreset:StudioSavedPreset?
    @State private var presetName=""
    @State private var namingPreset=false
    @State private var presetIncludesBackground=false
    @State private var presetIncludesAuthored=false
    @AppStorage(MomentTemplate.defaultKey) private var preferred = Data()
    @State private var importing = false
    @State private var editing = false
    @State private var caption = ""
    private var savedPresets:[StudioSavedPreset] {StudioSavedPreset.library(libraryData,legacy:saved)}
    private func persistPresets(_ values:[StudioSavedPreset]) {
        do {libraryData=try StudioSavedPreset.encoded(values)}
        catch {self.error(error.localizedDescription)}
    }
    private func savePreset()->Bool {
        do {
            let name=presetName.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !name.isEmpty else{throw PersonalStorageError.invalid}
            var values=savedPresets
            if let managingPreset {
                guard let index=values.firstIndex(where:{$0.id==managingPreset.id}) else{throw PersonalStorageError.invalid}
                values[index].name=String(name.prefix(60))
            } else {
                let recipe=try MomentTemplate.capture(page,includeBackground:presetIncludesBackground,includeAuthored:presetIncludesAuthored)
                values.append(StudioSavedPreset(name:String(name.prefix(60)),recipe:recipe))
            }
            libraryData=try StudioSavedPreset.encoded(values)
            managingPreset=nil
            return true
        } catch {self.error(error.localizedDescription);return false}
    }
    var body: some View {
            // The shared inspector owns vertical scrolling and its height.
            // Nested horizontal strips keep their own native scrolling.
            VStack(alignment:.leading,spacing:6) {
                if workspaceTab == .templates || current == nil {
                    templateLibrary
                } else if workspaceTab == .fill,let current {
                    fillPanel(current)
                } else if workspaceTab == .group,let current {
                    groupPanel(current)
                } else if workspaceTab == .adjust,let current,current.supportsStructureAdjustment {
                    StudioStructureControls(recipe:current,change:adjustStructure,cancel:cancelAdjustment)
                }
                if let current,previewPage != nil {
                    HStack {
                        Button(studioText("取消","Cancel"),role:.cancel) {discardPreview();resetChoice()}
                            .accessibilityIdentifier("studio-cancel-preview")
                        if target.offPaperMedia.count>0 {
                            Button(studioText("未上纸","Off paper")+" "+String(target.offPaperMedia.count)) {
                                choice=StudioSelection(recipe:current,layers:mediaCandidates)
                            }.accessibilityIdentifier("studio-unplaced-preview")
                        }
                        Spacer()
                        Button(studioText("使用模板","Use template")) {if commitPreview() {resetChoice()}}
                            .accessibilityIdentifier("studio-apply-preview")
                    }.frame(minHeight:44)
                }
            }.font(.subheadline).buttonStyle(.plain)
        .onChange(of:previewPage == nil) {_,empty in
            if empty {selectedTemplate=nil;unplacedCount=0}
        }
        .onDisappear {drawing=false;slotEditing=false;fileReadTask?.cancel()}
        .sheet(item:$choice){ item in
            StudioMediaChoice(choice:item,store:store){ ids in request(item.recipe,keeping:ids,preserveGrid:preserveGridOnSelection) }
        }
        .disabled(reading)
        .sheet(isPresented:$namingPreset,onDismiss:{managingPreset=nil}) {
            NavigationStack {
                Form {
                    TextField(studioText("模板名称","Name"),text:$presetName)
                    if managingPreset == nil {
                        Section {
                            if page.paperBackground != nil {
                                Toggle(studioText("包含当前背景","Include current background"),isOn:$presetIncludesBackground)
                            }
                            Toggle(studioText("包含自编文字和装饰","Include authored text and decorations"),isOn:$presetIncludesAuthored)
                        } footer:{
                            Text(studioText("默认仅保存模板结构与主题，不包含照片、贴纸或私人文字。日历日期仍随期间变化。","By default, save the template structure and theme only. Photos, stickers and private text are excluded. Calendar dates remain period-driven."))
                        }
                    }
                }
                .navigationTitle(managingPreset == nil ? studioText("保存模板","Save template"):studioText("重命名模板","Rename template"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction) {
                        Button(studioText("取消","Cancel")) {namingPreset=false}
                    }
                    ToolbarItem(placement:.confirmationAction) {
                        Button(studioText("保存","Save")) {
                            if savePreset(){namingPreset=false}
                        }.disabled(presetName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }
                }
            }.presentationDetents([.medium,.large])
        }
        .alert(studioText("文字","Caption"),isPresented:$editing) {
            TextField("",text:$caption)
            Button(studioText("确定","Done")) {
                if var recipe=page.studio {recipe.caption=String(caption.prefix(300));apply(recipe,nil,true)}
            }
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            guard case .success(let url)=result else{return}
            guard fileReadTask==nil else{return}
            reading=true
            fileReadTask=Task { @MainActor in
                defer {reading=false;fileReadTask=nil}
                do {
                    let package = try await Task.detached(priority:.userInitiated) {
                        let accessed=url.startAccessingSecurityScopedResource()
                        defer {if accessed {url.stopAccessingSecurityScopedResource()}}
                        let file=try FileHandle(forReadingFrom:url)
                        defer {try? file.close()}
                        guard let data=try file.read(upToCount:StudioPackage.limit+1),data.count<=StudioPackage.limit else {throw PersonalStorageError.invalid}
                        let decoder=JSONDecoder()
                        if let file=try? decoder.decode(StudioPackage.self,from:data) {return file}
                        let value=try decoder.decode(MomentTemplate.self,from:data)
                        return StudioPackage(template:value)
                    }.value
                    try Task.checkCancellation()
                    try package.validate()
                    request(package.template,package:package)
                } catch {
                    if !Task.isCancelled {self.error(error.localizedDescription)}
                }
            }
        }
    }
    @ViewBuilder private var templateLibrary:some View {
        HStack {
            Text(current?.displayTitle ?? StudioTool.template.title).font(.subheadline.weight(.medium))
            Spacer()
            if let current,previewPage == nil {
                Menu {
                                Button(studioText("手绘","Draw")) {drawing.toggle()}
                                Button(studioText("导出模板","Export template"),action:exportTemplate)
                                Button(studioText("改文字","Caption")) {caption=current.caption;editing=true}
                                Button(studioText("装饰","Ornaments")) {var next=current;next.ornaments.toggle();apply(next,nil,true)}
                                Button(studioText("保存为模板","Save as template")) {
                                    managingPreset=nil;presetName=current.displayTitle
                                    presetIncludesBackground=false;presetIncludesAuthored=false;namingPreset=true
                                }.accessibilityIdentifier("studio-save-preset")
                                Button(studioText("设为默认模板","Set as default")) {
                                    do {preferred=try JSONEncoder().encode(MomentTemplate.capture(page,includeBackground:false,includeAuthored:false))}
                                    catch {self.error(error.localizedDescription)}
                                }
                                if !preferred.isEmpty {Button(studioText("清除默认模板","Clear default")){preferred=Data()}}
                                Button(studioText("解除模板布局","Detach layout")){apply(nil,nil,false)}
                                Button(studioText("移除模板主题","Remove theme"),role:.destructive,action:removeTheme)
                            } label:{Label(studioText("更多","More"),systemImage:"ellipsis.circle")}
            }
        }
                        StudioCatalogTabs(category:$category)
                ScrollView(.horizontal,showsIndicators:false) {
                    LazyHStack(spacing:12) {
                        ForEach(catalog.filter{category.includes($0)},id:\.catalogID) { recipe in
                            card(recipe,recipe.displayTitle,catalogSample:true)
                        }
                        if category == .mine || category == .all {
                            ForEach(savedPresets) {preset in
                                card(preset.recipe,preset.name)
                                    .contextMenu {
                                        Button(studioText("重命名","Rename")) {managingPreset=preset;presetName=preset.name;namingPreset=true}
                                        Button(studioText("复制","Duplicate")) {
                                            var copy=preset;copy.id=UUID();copy.name=String((preset.name+studioText(" 副本"," copy")).prefix(60))
                                            persistPresets(savedPresets+[copy])
                                        }
                                        Button(studioText("删除","Delete"),role:.destructive) {persistPresets(savedPresets.filter{$0.id != preset.id})}
                                    }
                            }
                        }
                        if category == .all || category == .mine {
                            Button {importing=true} label:{
                                VStack {Image(systemName:"plus").frame(width:66,height:88); Text(studioText("导入","Import")).font(.caption)}
                            }
                        }
                    }.padding(.horizontal,3).padding(.top,3)
                }

        if let current,current.periodDriven {
            StudioTemplatePeriodBar(recipe:current) {value in
                if previewPage != nil {request(value)}
                else {apply(value,nil,true)}
            }
        }
    }

    @ViewBuilder private func fillPanel(_ recipe:MomentTemplate)->some View {
        let vacant=store.studioVacantSlots(in:target)
        HStack {
            Text(studioText("已填充","Filled")+" "+String(target.studioOccupiedIndices.count)+"/"+String(recipe.capacity))
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Spacer()
            Button(action:media) {
                Label(vacant.isEmpty ? studioText("自由添加","Add freely"):studioText("填充","Fill"),systemImage:"plus.rectangle")
            }.accessibilityIdentifier("studio-choose-media")
                .disabled(vacant.isEmpty && previewPage != nil)
        }.frame(minHeight:44)
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:8) {
                ForEach(0..<recipe.capacity,id:\.self) {index in
                    if let layer=target.items.first(where:{$0.studioMedia && $0.studioSlotIndex==index}) {
                        VStack(spacing:2) {
                            Group {
                                if let image=stagedImage(layer.sticker) {
                                    Image(uiImage:image).resizable().aspectRatio(contentMode:layer.isSticker ? .fit:.fill)
                                } else {
                                    JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) {image in
                                        Image(uiImage:image).resizable().aspectRatio(contentMode:layer.isSticker ? .fit:.fill)
                                    }
                                }
                            }.frame(width:46,height:46).clipped().clipShape(RoundedRectangle(cornerRadius:5))
                            Text(String(index+1)).font(.caption2)
                        }
                    } else if vacant.contains(index) {
                        Button {slot(index)} label:{
                            VStack(spacing:2) {
                                let role=recipe.slots.indices.contains(index) ? recipe.slots[index].role:nil
                                Image(systemName:role == .sticker ? "square.stack":role == .photo ? "photo.badge.plus":"plus").frame(width:46,height:46)
                                    .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(Color.secondary.opacity(0.4),style:StrokeStyle(lineWidth:1,dash:[3,3])))
                                Text(String(index+1)).font(.caption2)
                            }
                        }.accessibilityLabel(studioText("填充空位","Fill slot")+" "+String(index+1))
                            .accessibilityIdentifier("studio-fill-slot-"+String(index))
                    }
                }
            }
        }.scrollBounceBehavior(.basedOnSize)
        if previewPage == nil && !target.offPaperMedia.isEmpty {
            Text(studioText("本页素材区","Page media")+" "+String(target.offPaperMedia.count))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func groupPanel(_ recipe:MomentTemplate)->some View {
        let locked=target.studioHasLockedMembers
        HStack(spacing:8) {
            arrangeMode(studioText("整体","Group"),icon:"viewfinder",selected:groupActive,id:"template-group-select",disabled:locked) {
                slotEditing=false;drawing=false
                selectGroup()
            }
            if recipe.capacity>1 {
                arrangeMode(studioText("换位","Swap"),icon:"arrow.left.arrow.right",selected:slotEditing,
                    id:previewPage == nil ? "studio-slot-edit":"studio-preview-slot-edit",
                    disabled:!target.items.contains{$0.studioMedia && $0.studioSlotIndex != nil}) {
                    endGroup();drawing=false;slotEditing=true
                }
            }
            Spacer(minLength:0)
        }
        if slotEditing {
            Label(studioText("长按纸面素材，拖到目标位置","Hold and drag a photo to another slot"),systemImage:"hand.tap")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("studio-arrange-hint")
        } else if groupActive {
            Label(studioText("拖动选框移动，拖动角点缩放","Drag the frame to move, drag corners to resize"),systemImage:"hand.draw")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("studio-arrange-hint")
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:4) {
                    arrangeAction("minus.magnifyingglass",title:studioText("缩小","Scale down")) {scaleGroup(0.9)}
                    arrangeAction("plus.magnifyingglass",title:studioText("放大","Scale up")) {scaleGroup(1.1)}
                    arrangeAction("viewfinder",title:studioText("居中","Center")) {alignGroup("center")}
                    arrangeAction("align.horizontal.left",title:studioText("左对齐","Align left")) {alignGroup("left")}
                    arrangeAction("align.horizontal.right",title:studioText("右对齐","Align right")) {alignGroup("right")}
                    arrangeAction("align.vertical.top",title:studioText("上对齐","Align top")) {alignGroup("top")}
                    arrangeAction("align.vertical.bottom",title:studioText("下对齐","Align bottom")) {alignGroup("bottom")}
                }
            }.scrollBounceBehavior(.basedOnSize)
        } else if locked {
            Text(studioText("解锁模板成员后可整体移动","Unlock template members to move the group"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func arrangeMode(_ title:String,icon:String,selected:Bool,id:String,disabled:Bool,action:@escaping()->Void)->some View {
        Button(action:action) {
            Label(title,systemImage:icon).font(.caption.weight(.medium))
                .padding(.horizontal,12).frame(minHeight:44)
                .background(selected ? Color.primary.opacity(0.10):Color.clear,in:RoundedRectangle(cornerRadius:8))
                .contentShape(Rectangle())
        }.accessibilityIdentifier(id)
            .accessibilityAddTraits(selected ? .isSelected:[])
            .disabled(disabled)
    }

    private func arrangeAction(_ icon:String,title:String,action:@escaping()->Void)->some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:17)).frame(width:44,height:44).contentShape(Rectangle())
        }.accessibilityLabel(title)
    }

    private func month(_ delta:Int,_ current:MomentTemplate) {
        guard let date=MomentTemplate.calendar.date(byAdding:.month,value:delta,to:current.first) else{return}
        var next=current
        next.month=MomentTemplate.calendar.component(.month,from:date)
        next.year=MomentTemplate.calendar.component(.year,from:date)
        // A period change is metadata-only, not a new preset application.
        // Keep custom slots and authored geometry (including a deleted grid).
        apply(next,nil,true)
    }
    private func card(_ recipe:MomentTemplate,_ name:String,catalogSample:Bool=false)->some View {
        Button {
            var target=recipe
            if selectedTemplate == nil, let active=page.studio, active.kind == .lamp,
               recipe.kind == .lamp, recipe.fixed == nil, recipe.lamplightGridIncluded == nil,
               active.year == recipe.year, active.month == recipe.month,
               !page.items.contains(where: \.isLamplightGrid) {
                // Explicitly choosing an already active built-in preset can
                // restore its grid; comparing drafts still restores the original.
                target.lamplightGridIncluded = active.lamplightGridIncluded == true ? nil : true
            }
            request(target)
        } label:{
            VStack(spacing:5) {
                let media=catalogMedia
                let paper=target.fixedBounds ?? JournalPaperRatio.portrait.extent
                let free=store.studioAvailableSlots(recipe,source:target)
                let positions=media.isEmpty ? Array(free.prefix(31)):JournalTemplateSelection.positions(free,for:recipe,existing:media,sameTemplate:target.studio==recipe)
                let routed=recipe.hasTypedSlots ? recipe.routes(media.map(\.isSticker),available:free,existing:media,keep:target.studio==recipe):[:]
                let shown=recipe.hasTypedSlots ? media.indices.compactMap{routed[$0]}:media.isEmpty ? positions.filter{i in recipe.timePrint == nil && recipe.winterLife == nil && recipe.cafeLife == nil && recipe.petLife == nil && (recipe.kind != .lamp || i%3 == 1)}:Array(positions.prefix(media.count))
                let subjects=recipe.hasTypedSlots ? Set(routed.compactMap{media[$0.key].isSticker ? $0.value:nil}):Set(zip(shown,media).compactMap{entry in entry.1.isSticker ? entry.0:nil})
                StudioTemplateArt(recipe:recipe,store:store,paper:paper,filledSlots:shown,catalogPoster:catalogSample && media.isEmpty,
                    stickerSlots:subjects) {slot in
                    if let i=(recipe.hasTypedSlots ? routed.first(where:{$0.value==slot})?.key:shown.firstIndex(of:slot)),i<media.count {
                        if let image=stagedImage(media[i].sticker) {
                            StudioSlotPreview(image:image,layer:media[i],fallbackCrop:media[i].isPhoto ? recipe.slot(slot,in:paper).crop:nil)
                        } else {
                            JournalThumbnail(store:store,key:media[i].sticker,tier:.small,showProgress:false){ image in
                                StudioSlotPreview(image:image,layer:media[i],fallbackCrop:media[i].isPhoto ? recipe.slot(slot,in:paper).crop:nil)
                            }
                        }
                    } else {
                        Image(slot%2==0 ? "moments-voyage-ocean":"moments-voyage-forest").resizable().scaledToFill()
                    }
                }.frame(width:catalogSample && media.isEmpty ? 66:min(66,88*paper.width/paper.height),
                         height:catalogSample && media.isEmpty ? 88:min(88,66*paper.height/paper.width))
                 .clipShape(RoundedRectangle(cornerRadius:7))
                 .overlay {if recipe == (selectedTemplate ?? page.studio) {RoundedRectangle(cornerRadius:7).strokeBorder(lineWidth:2)}}
                 .frame(width:66,height:88)
                Text(verbatim:name).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
            }
        }.accessibilityLabel(Text(verbatim:name))
    }
}

private struct StudioPortraitPreviewKey:EnvironmentKey {static let defaultValue=false}
private extension EnvironmentValues {
    var studioPortraitPreview:Bool {
        get{self[StudioPortraitPreviewKey.self]}
        set{self[StudioPortraitPreviewKey.self]=newValue}
    }
}
/// One bounded thumbnail scan per decoded static cutout, shared by cards.
/// Dynamic sources keep their complete canvas across every frame.
@MainActor
struct StudioSlotPreview:View {
    @Environment(\.studioPortraitPreview) private var portraitPreview
    private static let crops:NSCache<CGImage,UIImage> = {
        let cache=NSCache<CGImage,UIImage>()
        cache.countLimit=64;cache.totalCostLimit=12*1024*1024
        return cache
    }()
    let image:UIImage
    let sticker:Bool
    let trimAlpha:Bool
    var trim:TemplateStickerTrim?
    let photoCrop:PhotoCrop?
    init(image:UIImage,sticker:Bool,trimAlpha:Bool,photoCrop:PhotoCrop?=nil) {
        self.image=image;self.sticker=sticker;self.trimAlpha=trimAlpha;self.photoCrop=photoCrop
    }
    init(image:UIImage,layer:PersonalLayer,fallbackCrop:PhotoCrop?=nil) {
        self.image=image;sticker=layer.isSticker;trim=layer.templateStickerTrim
        photoCrop=layer.crop ?? fallbackCrop
        trimAlpha=layer.dynamicSticker==nil && layer.refinement==nil && layer.elementMask==nil && layer.stickerMask==nil
    }
    private var artwork:UIImage {
        guard sticker else{
            // Apply only the authored source crop. The destination frame
            // still performs its own aspect fill, just as in the saved slot.
            guard let crop=photoCrop,crop.valid,image.imageOrientation == .up,let cg=image.cgImage else{return image}
            let w=CGFloat(cg.width),h=CGFloat(cg.height)
            let rect=CGRect(x:crop.x*w,y:crop.y*h,width:crop.width*w,height:crop.height*h)
                .integral.intersection(CGRect(x:0,y:0,width:w,height:h))
            guard !rect.isEmpty,let pixels=cg.cropping(to:rect) else{return image}
            return UIImage(cgImage:pixels,scale:image.scale,orientation:.up)
        }
        if let trim {return JournalStickerAlpha.crop(image,trim:trim) ?? image}
        guard trimAlpha,let cg=image.cgImage,cg.width<=512,cg.height<=512 else{return image}
        if let cached=Self.crops.object(forKey:cg) {return cached}
        let bounds=try? JournalStickerAlpha.analyzeImage(cg)
        let result=JournalStickerAlpha.crop(image,trim:bounds?.trim) ?? image
        Self.crops.setObject(result,forKey:cg,cost:cg.bytesPerRow*cg.height)
        return result
    }
    var body:some View {
        let value=artwork
        if portraitPreview,let cg=value.cgImage {
            Image(uiImage:value).resizable().scaledToFill().mask {StudioIsolatedPreview(source:cg,portraitMask:true)}
        } else {
            Image(uiImage:value).resizable().aspectRatio(contentMode:sticker ? .fit:.fill)
        }
    }
}

/// One artwork compositor for the template catalog and creation preview.
@MainActor
struct StudioTemplateArt<Media:View>:View {
    let recipe:MomentTemplate
    let store:PersonalStore
    let paper:CGRect
    let filledSlots:[Int]
    let catalogPoster:Bool
    let stickerSlots:Set<Int>
    let animatePreview:Bool
    let clips:[Int:LivingPreviewClip]
    let media:(Int)->Media
    init(recipe:MomentTemplate,store:PersonalStore,paper:CGRect,filledSlots:[Int],catalogPoster:Bool=false,
         stickerSlots:Set<Int>=[],animatePreview:Bool=false,clips:[Int:LivingPreviewClip]=[:],@ViewBuilder media:@escaping(Int)->Media) {
        self.clips=clips
        self.recipe=recipe;self.store=store;self.paper=paper;self.filledSlots=filledSlots;self.catalogPoster=catalogPoster;self.media=media
        self.stickerSlots=stickerSlots;self.animatePreview=animatePreview
    }
    @ViewBuilder var body:some View {
        if catalogPoster,let image=recipe.timePrint?.image("sample") {
            Image(uiImage:image).resizable().scaledToFit().accessibilityHidden(true)
        } else if let design=recipe.noel {
            if catalogPoster,let image=UIImage(named:"Noel/"+design.id+"-poster.jpg") {
                Image(uiImage:image).resizable().scaledToFit().accessibilityHidden(true)
            } else {
                backdrop.overlay {
                    StudioLayeredPreview(recipe:recipe,design:design,paper:paper,filled:Set(filledSlots),animate:animatePreview,media:media)
                }.clipped()
            }
        } else if catalogPoster,let pet=recipe.petLife,PetLifeTemplate.assetsReady,UIImage(named:pet.posterName) != nil {
            Image(pet.posterName).resizable().scaledToFit().accessibilityHidden(true)
        } else if catalogPoster,let cafe=recipe.cafeLife,CafeLifeTemplate.assetsReady {
            Image(cafe.posterName).resizable().scaledToFit()
                .accessibilityHidden(true)
        } else if catalogPoster,let winter=recipe.winterLife,WinterLifeTemplate.assetsReady {
            // Composed preview only. Never insert sample photography into user media.
            Image(winter.posterName).resizable().scaledToFit()
                .accessibilityHidden(true)
        } else { liveArt }
    }
    @ViewBuilder private func slotContent(_ index:Int)->some View {
        if catalogPoster,filledSlots.isEmpty,let page=recipe.living,let image=UIImage(named:page.sample(index)) {
            Image(uiImage:image).resizable().scaledToFill()
        } else {media(index)}
    }
    private var backdrop:some View {
        Rectangle().fill(.clear).aspectRatio(paper.width/paper.height,contentMode:.fit)
            .overlay {
                GeometryReader { proxy in
                    if let background=recipe.background {
                        JournalThumbnail(store:store,key:background.still,tier:.small,showProgress:false){ image in
                            Image(uiImage:image).resizable().scaledToFill()
                                .frame(width:proxy.size.width,height:proxy.size.height).clipped()
                        }
                    } else {StudioArtwork(recipe:recipe)}
                }
                .journalMaterial(recipe.paperMaterial,unit:1)
            }
    }
    private var liveArt:some View {
        backdrop.overlay {
                if let pet=recipe.petLife {
                    GeometryReader { proxy in
                        let unit=proxy.size.width/paper.width
                        let back=recipe.generatedForeground(in:paper).filter{$0.isDecoration && pet.backRoleIDs.contains($0.id)}
                        ForEach(back) { layer in
                            if let value=layer.decoration {
                                let size=layer.logicalSize()
                                JournalDecorationArt(value:value,unit:unit*layer.displayScale)
                                    .frame(width:size.width*unit,height:size.height*unit)
                                    .opacity(layer.displayOpacity).rotationEffect(.degrees(layer.angle))
                                    .position(x:layer.at.x*340*unit,y:layer.at.y*340*unit)
                            }
                        }
                    }.allowsHitTesting(false)
                    StudioArtwork(recipe:recipe,foreground:true,previewGeneratedText:true,previewPetBackdropOnly:true,previewPaper:paper)
                }
                if recipe.cafeLife == .betweenShowers {
                    GeometryReader { proxy in
                        let unit=proxy.size.width/paper.width
                        let id=PersonalPage.stableID("studio-foreground-cafe-rain-map-art-0")
                        if let raw=recipe.generatedForeground(in:paper).first(where:{$0.id == id}),let layer=try? (recipe.initialTransform ?? StudioInstanceTransform()).applying(to:raw),let value=layer.decoration {
                            let size=layer.logicalSize()
                            JournalDecorationArt(value:value,unit:unit*layer.displayScale)
                                .frame(width:size.width*unit,height:size.height*unit)
                                .opacity(layer.displayOpacity).rotationEffect(.degrees(layer.angle))
                                .position(x:layer.at.x*340*unit,y:layer.at.y*340*unit)
                        }
                    }.allowsHitTesting(false)
                }
            }
            .overlay {
                GeometryReader { proxy in
                    let transform=recipe.initialTransform ?? StudioInstanceTransform()
                    let calendarSlots=recipe.calendarDefinition?.slots(in:paper)
                    let fits=recipe.calendarDefinition == nil || calendarSlots?.count==recipe.capacity
                    let sample = catalogPoster && recipe.living != nil && filledSlots.isEmpty
                    let indices = sample ? Array(0..<recipe.capacity) : filledSlots
                    ForEach(fits ? indices:[],id:\.self) { index in
                        let spec=recipe.slot(index,in:paper,calendarSlots:calendarSlots),frame=spec.frame
                        let paperHeight = Double(paper.height)
                        let normalizedY = Double(frame.midY) * paperHeight / 340.0
                        let center = transform.point(LayerPoint(x: Double(frame.midX), y: normalizedY))
                        let positionX = CGFloat(center.x) * proxy.size.width
                        let positionY = CGFloat(center.y * 340.0 / paperHeight) * proxy.size.height
                        Group {
                            if let clip=clips[index] {
                                LivingClipPreview(clip:clip,contour:spec.contour)
                                    .id(clip.key)
                                    .environment(\.journalMotionLoad,max(1,clips.count))
                                    .frame(width:frame.width*proxy.size.width*transform.factor,height:frame.height*proxy.size.height*transform.factor)
                                    .clipped()
                            } else if stickerSlots.contains(index) {
                                // Cutouts keep their alpha silhouette, just like
                                // MomentTemplate.arranged. A photo mask (or the
                                // split rain mask) must not recrop the subject.
                                slotContent(index)
                                    .frame(width:frame.width*proxy.size.width*transform.factor,height:frame.height*proxy.size.height*transform.factor)
                            } else if let contour=spec.contour,contour.paired {
                                VStack(spacing:0) {
                                    slotContent(index).frame(width:frame.width*proxy.size.width*transform.factor,height:frame.height*proxy.size.height*transform.factor/2)
                                        .clipped().mask{JournalRainPairMask(positive:contour.positiveFirst,kind:contour.kind).fill(.white,style:FillStyle(eoFill:true))}
                                    slotContent(index).frame(width:frame.width*proxy.size.width*transform.factor,height:frame.height*proxy.size.height*transform.factor/2)
                                        .clipped().mask{JournalRainPairMask(positive:!contour.positiveFirst,kind:contour.kind).fill(.white,style:FillStyle(eoFill:true))}
                                }
                            } else {
                                slotContent(index)
                                    .frame(width:frame.width*proxy.size.width*transform.factor,height:frame.height*proxy.size.height*transform.factor)
                                    .clipped().clipShape(JournalEditorPhotoMask(shape:spec.shape ?? .original,fraction:spec.corner,contour:spec.contour))
                            }
                        }
                        .scaleEffect(x:spec.flipX == true ? -1:1,y:spec.flipY == true ? -1:1)
                        .opacity(spec.opacity ?? 1)
                        .rotationEffect(.degrees(spec.angle+transform.angle))
                        .position(x:positionX,y:positionY)
                    }
                }
            }
            .overlay {
                if recipe.timePrint != nil {
                    TimePrintOverlay(recipe:recipe,paper:paper,filled:Set(filledSlots))
                } else if recipe.calendarDefinition.map({$0.slots(in:paper)?.count==recipe.capacity}) ?? true {
                    StudioArtwork(recipe:recipe,foreground:true,previewGeneratedText:true,previewFilledSlots:Set(filledSlots),previewPaper:paper)
                } else {
                    Text(studioText("当前参数不适合此纸幅","Layout does not fit this paper")).font(.caption2).multilineTextAlignment(.center).padding(4)
                }
            }
            .overlay {
                if recipe.winterLife != nil || recipe.cafeLife != nil || recipe.living != nil || recipe.petLife == .busyDay {
                    GeometryReader { proxy in
                        let unit=proxy.size.width/paper.width
                        let layers=recipe.generatedForeground(in:paper).filter{$0.isDecoration && $0.id != PersonalPage.stableID("studio-foreground-cafe-rain-map-art-0") && !(recipe.petLife?.backRoleIDs.contains($0.id) ?? false)}.compactMap { layer in
                            guard let transform=recipe.initialTransform else{return layer}
                            return try? transform.applying(to:layer)
                        }
                        ForEach(layers) { layer in
                            if let value=layer.decoration {
                                let size=layer.logicalSize()
                                Group {
                                    if let motion=layer.decorationMotion,let preset=motion.systemPreset {
                                        if recipe.living != nil && animatePreview {
                                            JournalAnimatedDecoration(recipe:motion,playing:true) { Color.clear }
                                        } else {
                                            JournalSystemMotionArtwork(preset:preset,phase:preset.posterPhase,
                                                perspective:motion.resolvedPerspective,brightness:motion.resolvedBrightness,
                                                text:motion.resolvedRingText,letterStyle:motion.letterStyle)
                                        }
                                    } else {
                                        JournalDecorationArt(value:value,unit:unit*layer.displayScale)
                                    }
                                }
                                .frame(width:size.width*unit,height:size.height*unit)
                                .opacity(layer.displayOpacity)
                                .rotationEffect(.degrees(layer.angle))
                                .position(x:layer.at.x*340*unit,y:layer.at.y*340*unit)
                            }
                        }
                    }.allowsHitTesting(false)
                }
            }
            .clipped().accessibilityHidden(true)
    }
}

/// Parameter controls share the active template transaction. Changes preview
/// against the same saved page; only release of a slider persists one edit.
private struct StudioStructureControls:View {
    let recipe:MomentTemplate
    let change:(MomentTemplate,Bool)->Bool
    let cancel:()->Void
    @State private var candidate:MomentTemplate?
    @State private var parameter:Parameter = .size
    @State private var linked=false
    private enum Parameter:String,CaseIterable {
        case size,gap,margin,shape
    }
    private var params:[Parameter] {recipe.calendarDefinition == nil ? [.gap,.shape]:Parameter.allCases}
    private var active:Parameter {params.contains(parameter) ? parameter:params[0]}
    private func name(_ value:Parameter)->String {
        switch value {
        case .size:return studioText("布局大小","Layout size")
        case .gap:return recipe.calendarDefinition == nil ? studioText("格内留白","Cell inset"):studioText("间距","Spacing")
        case .margin:return studioText("边缘距","Margin")
        case .shape:return studioText("形状","Shape")
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:8) {
                    ForEach(params,id:\.self) {value in
                        Button {parameter=value} label:{
                            Text(name(value)).font(.caption.weight(.medium)).padding(.horizontal,10).frame(minHeight:44)
                                .background(active == value ? Color.primary.opacity(0.08):Color.clear,in:RoundedRectangle(cornerRadius:8))
                        }.accessibilityAddTraits(active == value ? .isSelected:[])
                            .accessibilityIdentifier("studio-parameter-"+value.rawValue)
                    }
                    Button(studioText("恢复默认","Reset")) {resetStructure()}
                        .font(.caption).frame(minHeight:44).accessibilityIdentifier("studio-reset-structure")
                }
            }
            if let definition=(candidate ?? recipe).calendarDefinition {
                switch active {
                case .size:
                    slider(studioText("布局大小","Layout size"),value:definition.size,range:0.45...1,key:\.size)
                case .gap:
                    gapLink
                    parameterSlider(studioText("横向间距","Horizontal gap"),value:definition.gapX,range:0...30) {value,n in
                        value.gapX=n;if linked {value.gapY=n}
                    }
                    if !linked {slider(studioText("纵向间距","Vertical gap"),value:definition.gapY,range:0...30,key:\.gapY)}
                case .margin:
                    slider(studioText("边缘距","Margin"),value:definition.margin,range:0...48,key:\.margin)
                case .shape:
                    Menu {
                        Button(studioText("模板默认","Template default")){setShape(nil)}
                        ForEach(JournalRecipeGeometry.Shape.allCases.filter{$0 != .natural},id:\.self){shape in
                            Button(shape.rawValue){setShape(shape)}
                        }
                    } label:{Label(definition.shape?.rawValue ?? studioText("模板默认形状","Template default shape"),systemImage:"square.on.circle").frame(minHeight:44)}
                    if definition.shape == .rounded {
                        slider(studioText("圆角","Corner"),value:definition.corner ?? 0.15,range:0...0.5,optionalKey:\.corner)
                    }
                }
            } else if recipe.kind == .lamp {
                let settings=(candidate ?? recipe).lampMediaSettings ?? .init()
                if active == .gap {
                    gapLink
                    lampSlider(studioText("横向格内留白","Horizontal cell inset"),value:settings.gapX,range:0...20) {
                        $0.gapX=$1;if linked {$0.gapY=$1}
                    }
                    if !linked {lampSlider(studioText("纵向格内留白","Vertical cell inset"),value:settings.gapY,range:0...20){$0.gapY=$1}}
                } else {
                    Menu {
                        Button(studioText("模板默认","Template default")){setLampShape(nil)}
                        ForEach(JournalRecipeGeometry.Shape.allCases.filter{$0 != .natural},id:\.self){shape in
                            Button(shape.rawValue){setLampShape(shape)}
                        }
                    } label:{Label(settings.shape?.rawValue ?? studioText("模板默认形状","Template default shape"),systemImage:"square.on.circle").frame(minHeight:44)}
                    if settings.shape == .rounded {
                        lampSlider(studioText("圆角","Corner"),value:settings.corner ?? 0.15,range:0...0.5){$0.corner=$1}
                    }
                }
            }
        }.onDisappear {candidate=nil;cancel()}
    }
    private var gapLink:some View {
        HStack {
            Spacer()
            Button {linked.toggle()} label:{
                Label(linked ? studioText("联动","Linked"):studioText("独立","Independent"),systemImage:linked ? "link":"link.badge.plus")
                    .font(.caption).frame(minHeight:44)
            }.accessibilityIdentifier("studio-gap-link")
        }
    }
    private func resetStructure() {
        candidate=nil;cancel()
        var next=recipe
        if var definition=next.calendarDefinition {
            let defaults=JournalCalendarRecipe(kind:definition.kind,date:definition.date ?? recipe.first,timeZone:definition.calendar.timeZone)
            definition.size=defaults.size;definition.margin=defaults.margin;definition.margins=nil
            definition.gapX=definition.printStyle == nil ? defaults.gapX:0;definition.gapY=definition.printStyle == nil ? defaults.gapY:0
            definition.shape=nil;definition.aspect=nil;definition.corner=nil
            next.calendarDefinition=definition
        } else {next.lampMediaSettings=nil}
        _=change(next,true)
    }
    private func lampSlider(_ title:String,value:Double,range:ClosedRange<Double>,update:@escaping (inout MomentTemplate.LampMediaSettings,Double)->Void)->some View {
        HStack {
            Text(title).font(.caption).frame(minWidth:64,alignment:.leading)
            Slider(value:Binding(get:{value},set:{newValue in
                var next=candidate ?? recipe
                var settings=next.lampMediaSettings ?? .init()
                update(&settings,newValue);next.lampMediaSettings=settings
                if change(next,false){candidate=next}
            }),in:range,onEditingChanged:{active in
                if !active,let next=candidate {_=change(next,true);candidate=nil}
            }).accessibilityLabel(title)
            Text(String(format:"%.0f",value)).font(.caption.monospacedDigit()).frame(minWidth:24)
        }.frame(minHeight:44)
    }
    private func setLampShape(_ shape:JournalRecipeGeometry.Shape?) {
        var next=recipe
        var settings=next.lampMediaSettings ?? .init()
        settings.shape=shape;settings.corner=shape == .rounded ? 0.15:nil
        next.lampMediaSettings=settings
        _=change(next,true)
    }
    private func slider(_ title:String,value:Double,range:ClosedRange<Double>,key:WritableKeyPath<JournalCalendarRecipe,Double>)->some View {
        parameterSlider(title,value:value,range:range){definition,newValue in
            definition[keyPath:key]=newValue
            if key == \.margin {definition.margins=nil}
        }
    }
    private func slider(_ title:String,value:Double,range:ClosedRange<Double>,optionalKey:WritableKeyPath<JournalCalendarRecipe,Double?>)->some View {
        parameterSlider(title,value:value,range:range){definition,newValue in definition[keyPath:optionalKey]=newValue}
    }
    private func parameterSlider(_ title:String,value:Double,range:ClosedRange<Double>,update:@escaping (inout JournalCalendarRecipe,Double)->Void)->some View {
        HStack {
            Text(title).font(.caption).frame(minWidth:64,alignment:.leading)
            Slider(value:Binding(get:{value},set:{newValue in
                var next=candidate ?? recipe
                guard var definition=next.calendarDefinition else{return}
                update(&definition,newValue);next.calendarDefinition=definition
                if change(next,false){candidate=next}
            }),in:range,onEditingChanged:{active in
                if !active,let next=candidate {
                    _=change(next,true);candidate=nil
                }
            }).accessibilityLabel(title)
            Text(range.upperBound<=1 ? String(Int((value*100).rounded()))+"%":String(format:"%.0f",value))
                .font(.caption.monospacedDigit()).frame(minWidth:32)
        }.frame(minHeight:44)
    }
    private func setShape(_ shape:JournalRecipeGeometry.Shape?) {
        var next=recipe
        guard var definition=next.calendarDefinition else{return}
        definition.shape=shape;definition.aspect=nil;definition.corner=shape == .rounded ? 0.15:nil
        next.calendarDefinition=definition
        _=change(next,true)
    }
}

private struct StudioSelection: Identifiable {
    let id=UUID()
    let recipe:MomentTemplate
    let layers:[PersonalLayer]
}

private struct StudioMediaChoice:View {
    let choice:StudioSelection
    let store:PersonalStore
    let commit:(Set<UUID>)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected=Set<UUID>()
    var body:some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:92),spacing:6)],spacing:6) {
                    ForEach(choice.layers) {layer in
                        Button {
                            if selected.contains(layer.id) {selected.remove(layer.id)}
                            else if choice.recipe.capacity==1 {selected=[layer.id]}
                            else if selected.count<choice.recipe.capacity {selected.insert(layer.id)}
                        } label:{
                            JournalThumbnail(store:store,key:layer.sticker,tier:.small,showProgress:false) { image in
                                Image(uiImage:image).resizable().scaledToFit()
                            }
                            .frame(height:106).frame(maxWidth:.infinity)
                            .background(Color.secondary.opacity(0.07),in:RoundedRectangle(cornerRadius:10))
                            .overlay(alignment:.topTrailing) {
                                if selected.contains(layer.id) {
                                    Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette)
                                        .foregroundStyle(.white,Color.accentColor).padding(6)
                                }
                            }
                        }.accessibilityAddTraits(selected.contains(layer.id) ? .isSelected:[])
                    }
                }.padding()
            }
            .navigationTitle(studioText("选择保留的素材","Choose media to keep"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button(studioText("取消","Cancel")){dismiss()}}
                ToolbarItem(placement:.confirmationAction){
                    Button(studioText("保留","Keep")+" \(selected.count)/\(choice.recipe.capacity)") {
                        commit(selected)
                        dismiss()
                    }.disabled(selected.isEmpty)
                }
            }
        }
    }
}

struct StudioInk:View {
    let dark:Bool
    let commit:(MomentTemplate.Stroke)->Void
    @State private var points:[LayerPoint]=[]
    var body:some View {
        GeometryReader { proxy in
            let s=proxy.size
            Path { p in p.addLines(points.map{CGPoint(x:$0.x*s.width,y:$0.y*s.height)}) }
                .stroke(dark ? Color(red:0.24,green:0.21,blue:0.18):.white,style:StrokeStyle(lineWidth:s.width*5/1290,lineCap:.round,lineJoin:.round))
                .contentShape(Rectangle())
                .highPriorityGesture(DragGesture(minimumDistance:0).onChanged { value in
                    guard s.width>0,s.height>0 else{return}
                    if points.count>=512 {points=stride(from:0,to:512,by:2).map{points[$0]}}
                    points.append(LayerPoint(x:min(1,max(0,value.location.x/s.width)),y:min(1,max(0,value.location.y/s.height))))
                }.onEnded { _ in
                    let stroke=MomentTemplate.Stroke(points:points)
                    points=[]
                    if stroke.valid {commit(stroke)}
                })
        }
    }
}

/// Interleave media with authored layers; a ribbon between photos must not
/// become a topmost sticker simply because this is a small preview.
@MainActor
private struct StudioLayeredPreview<Media:View>:View {
    let recipe:MomentTemplate
    let design:NoelDesign
    let paper:CGRect
    let filled:Set<Int>
    let animate:Bool
    let media:(Int)->Media

    var body:some View {
        GeometryReader { proxy in
            let unit=proxy.size.width/paper.width
            let layers=Dictionary(uniqueKeysWithValues:recipe.generatedForeground(in:paper).map{($0.id,$0)})
            let slots=Dictionary(uniqueKeysWithValues:design.slots.enumerated().map{($0.element.id,$0.offset)})
            ZStack(alignment:.topLeading) {
                ForEach(design.nodes,id:\.id) { node in
                    if let i=slots[node.id] {
                        slotView(i,unit:unit)
                    } else if let layer=layers[node.identity] {
                        object(layer,unit:unit)
                    }
                }
                if design.id=="noel-09",recipe.ornaments,filled.contains(0) {
                    slotView(0,unit:unit).environment(\.studioPortraitPreview,true)
                }
            }.frame(width:proxy.size.width,height:proxy.size.height,alignment:.topLeading)
        }
    }
    private func object(_ item:PersonalLayer,unit:CGFloat)->some View {
        let layer=(try? (recipe.initialTransform ?? StudioInstanceTransform()).applying(to:item)) ?? item
        let size=layer.logicalSize()
        return PaperObjectArt(layer:layer,image:nil,unit:unit,playDecoration:animate)
            .frame(width:size.width*unit,height:size.height*unit)
            .rotationEffect(.degrees(layer.angle))
            .position(x:layer.at.x*340*unit,y:layer.at.y*340*unit)
    }
    private func slotView(_ index:Int,unit:CGFloat)->some View {
        let spec=recipe.slot(index,in:paper)
        let tr=recipe.initialTransform ?? StudioInstanceTransform()
        let f=spec.frame
        let center=tr.point(LayerPoint(x:f.midX,y:f.midY*paper.height/340))
        let w=f.width*paper.width*tr.factor*unit,h=f.height*paper.height*tr.factor*unit
        return Group {
            if filled.contains(index) {
                if spec.role == .sticker {
                    if animate,let loop=spec.loop {
                        JournalAnimatedDecoration(recipe:JournalDecorationMotion(studio:loop,phase:Double(index%7)/7),
                            playing:true,unit:unit) {media(index).frame(width:w,height:h)}
                    } else {media(index).frame(width:w,height:h)}
                } else {
                    media(index).frame(width:w,height:h).clipped()
                        .journalGrade(spec.grade)
                        .overlay(Color.black.opacity(spec.photoShade ?? 0))
                        .clipShape(JournalEditorPhotoMask(shape:spec.shape ?? .original,fraction:spec.corner,contour:spec.contour))
                }
            } else {
                JournalEditorPhotoMask(shape:spec.shape ?? .original,fraction:spec.corner,contour:spec.contour)
                    .fill(Color.secondary.opacity(0.14))
                    .overlay {
                        Image(systemName:spec.role == .sticker ? "square.stack":"photo")
                            .font(.system(size:max(3,min(14,min(w,h)*0.28)))).foregroundStyle(.secondary)
                    }.frame(width:w,height:h)
            }
        }.scaleEffect(x:spec.flipX == true ? -1:1,y:spec.flipY == true ? -1:1)
         .opacity(spec.opacity ?? 1)
         .rotationEffect(.degrees(spec.angle+tr.angle))
         .position(x:center.x*340*unit,y:center.y*340*unit)
    }
}
