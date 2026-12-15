import SwiftUI
import PhotosUI

enum SpacePreviewMode: String, CaseIterable {
    case overview, home, library
    var title:String {
        switch self {
        case .overview:return studioText("全貌","Overview")
        case .home:return studioText("首页","Home")
        case .library:return studioText("贴纸","Library")
        }
    }
}

struct SpacePreviewViewport:View {
    let snapshot:SpaceThemeSnapshot
    let mode:SpacePreviewMode
    let preview:(SpaceThemeSnapshot,Bool)->AnyView
    var body:some View {
        GeometryReader {geo in
            let count=mode == .overview ? 2:1
            let scale=min(max(1,geo.size.width-CGFloat(count-1)*10)/(340*CGFloat(count)),max(1,geo.size.height)/420)
            HStack(spacing:10) {
                if mode != .library {device(library:false,scale:scale)}
                if mode != .home {device(library:true,scale:scale)}
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
    private func device(library:Bool,scale:CGFloat)->some View {
        preview(snapshot,library).frame(width:340,height:420)
            .clipShape(RoundedRectangle(cornerRadius:24))
            .overlay {RoundedRectangle(cornerRadius:24).strokeBorder(Color.black.opacity(0.09),lineWidth:1)}
            .scaleEffect(scale)
            .frame(width:340*scale,height:420*scale)
    }
}

/// Lightweight swatch cards; the selected theme's full preview uses actual
/// calendar and sticker renderers, not a second interactive implementation.
@MainActor
struct SpaceThemeSwatch:View {
    let snapshot:SpaceThemeSnapshot
    let store:PersonalStore
    var body:some View {
        let h=snapshot.home.appearance()
        let p=snapshot.palette
        HStack(spacing:5) {
            ZStack {
                surface(h)
                VStack(alignment:.leading,spacing:4) {
                    Text("12").font(.system(size:20,weight:.regular,design:.serif))
                        .foregroundStyle(p.foreground(for:h))
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:2),count:7),spacing:2) {
                        ForEach(0..<28,id:\.self) {i in
                            h.dayShape.shape.fill(i==14 ? p.tint.color:p.control.color.opacity(max(0.12,h.dayOpacity)))
                                .frame(height:6)
                        }
                    }
                    Spacer(minLength:0)
                }.padding(7)
            }.clipShape(RoundedRectangle(cornerRadius:8))
            ZStack {
                surface(snapshot.library.appearance())
                VStack(spacing:5) {
                    ForEach(0..<3,id:\.self) {i in
                        RoundedRectangle(cornerRadius:4).fill(p.control.color.opacity(0.45))
                            .frame(height:12)
                            .overlay(alignment:.leading) {Capsule().fill(p.accent.color.opacity(0.55)).frame(width:12,height:4).padding(3)}
                    }
                }.padding(7)
            }.clipShape(RoundedRectangle(cornerRadius:8))
        }.frame(height:86).accessibilityHidden(true)
    }
    @ViewBuilder private func surface(_ a:HomeAppearance)->some View {
        ZStack {
            (a.source == .original ? Color(red:0.997,green:0.991,blue:0.979):a.color.color)
            if a.source == .photo,let photo=a.photo {
                GeometryReader {geo in
                    JournalThumbnail(store:store,key:photo.still,tier:.small,showProgress:false) {image in
                        Image(uiImage:image).resizable().scaledToFill()
                            .frame(width:geo.size.width,height:geo.size.height).clipped()
                    }
                }.allowsHitTesting(false)
                Color.white.opacity(0.34)
            }
        }
    }
}

@MainActor
struct SpaceThemeSummary:View {
    @ObservedObject var store:PersonalStore
    var body:some View {
        HStack(spacing:16) {
            VStack(alignment:.leading,spacing:5) {
                Text(studioText("主题","Themes")).font(.caption).foregroundStyle(.secondary)
                Text(store.notebook.selectedSpaceTheme?.name ?? studioText("当前主题","Current theme"))
                    .font(.title3.weight(.medium)).foregroundStyle(.primary)
                if store.notebook.spaceThemeDirty {
                    Text(studioText("自定义","Custom")).font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength:4)
            SpaceThemeSwatch(snapshot:store.notebook.currentSpaceTheme,store:store).frame(width:126)
        }.padding(.vertical,7)
    }
}

@MainActor
struct SpaceThemeGallery:View {
    @ObservedObject var store:PersonalStore
    let preview:(SpaceThemeSnapshot,Bool)->AnyView
    @State private var candidate:String
    @State private var mode:SpacePreviewMode = .overview
    @State private var confirmSwitch=false
    @State private var confirmDelete=false
    @State private var deletingID:String?
    @State private var naming=false
    @State private var name=""
    @State private var nameAction:NameAction = .save
    @State private var error:String?
    private enum NameAction {case save,saveThenApply(String),rename(String),copy(String)}

    init(store:PersonalStore,preview:@escaping(SpaceThemeSnapshot,Bool)->AnyView) {
        self.store=store;self.preview=preview
        _candidate=State(initialValue:store.notebook.activeSpaceThemeID ?? BuiltInSpaceThemes.all[0].id)
    }
    private var record:SpaceThemeRecord {
        store.notebook.spaceThemes.first{$0.id==candidate} ?? BuiltInSpaceThemes.all[0]
    }
    private var isCurrent:Bool {store.notebook.activeSpaceThemeID==record.id && !store.notebook.spaceThemeDirty}
    var body:some View {
        FixedAppearancePanel(preview:{
            SpacePreviewViewport(snapshot:record.snapshot,mode:mode,preview:preview)
        },tools:{
            VStack(spacing:8) {
                Picker("Preview",selection:$mode) {
                    ForEach(SpacePreviewMode.allCases,id:\.self){Text($0.title).tag($0)}
                }.pickerStyle(.segmented).accessibilityIdentifier("theme-preview-mode")
                HStack {
                    Text(record.name).font(.headline).lineLimit(1)
                    Spacer()
                    Button(isCurrent ? studioText("使用中","In use"):studioText("使用主题","Use theme")) {
                        if store.notebook.spaceThemeDirty {confirmSwitch=true}
                        else {apply(record.id)}
                    }.buttonStyle(.borderedProminent).disabled(isCurrent)
                        .accessibilityIdentifier("theme-use")
                }
            }
        },controls:{
            HStack {
                Text(studioText("我的主题","My themes")).font(.headline)
                Spacer()
                Button {beginName(.save,initial:store.notebook.selectedSpaceTheme?.name ?? "")} label:{
                    Image(systemName:"plus").frame(minWidth:44,minHeight:44)
                }.buttonStyle(.plain).accessibilityLabel(studioText("收藏当前","Save current theme"))
                    .accessibilityIdentifier("theme-save-current")
            }
            if !(store.notebook.savedSpaceThemes ?? []).isEmpty {
                grid(store.notebook.savedSpaceThemes ?? [],personal:true)
            }
            Text(studioText("系统主题","Built-in themes")).font(.headline)
            grid(BuiltInSpaceThemes.all,personal:false)
            if let error {Text(error).font(.caption).foregroundStyle(.red)}
        })
        .navigationTitle(studioText("主题","Themes")).navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(studioText("保留当前修改？","Save current changes?"),isPresented:$confirmSwitch,titleVisibility:.visible) {
            Button(studioText("保存并切换","Save & switch")) {
                beginName(.saveThenApply(record.id),initial:store.notebook.selectedSpaceTheme?.name ?? "")
            }
            Button(studioText("直接切换","Switch without saving")) {apply(record.id)}
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
        .confirmationDialog(studioText("删除主题？","Delete theme?"),isPresented:$confirmDelete,titleVisibility:.visible) {
            Button(studioText("删除","Delete"),role:.destructive) {
                guard let id=deletingID else{return}
                perform {
                    try store.deleteSpaceTheme(id)
                    if candidate==id {candidate=store.notebook.activeSpaceThemeID ?? BuiltInSpaceThemes.all[0].id}
                }
            }
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
        .alert(studioText("主题名称","Theme name"),isPresented:$naming) {
            TextField(studioText("名称","Name"),text:$name)
            Button(studioText("保存","Save")) {commitName()}
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
    }
    private func grid(_ records:[SpaceThemeRecord],personal:Bool)->some View {
        LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible(),spacing:12)],spacing:12) {
            ForEach(records) {item in
                VStack(alignment:.leading,spacing:6) {
                    Button {candidate=item.id;error=nil} label:{
                        VStack(alignment:.leading,spacing:6) {
                            SpaceThemeSwatch(snapshot:item.snapshot,store:store)
                                .overlay(alignment:.topTrailing) {
                                    if candidate==item.id {
                                        Image(systemName:"checkmark.circle.fill").foregroundStyle(.white,Color.black.opacity(0.6)).padding(4)
                                    }
                                }
                            HStack(spacing:3) {
                                Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                if store.notebook.activeSpaceThemeID==item.id {Image(systemName:"checkmark").font(.caption2)}
                            }.foregroundStyle(.primary)
                        }.padding(8).frame(maxWidth:.infinity,alignment:.leading)
                            .background(Color.secondary.opacity(0.05),in:RoundedRectangle(cornerRadius:12))
                            .overlay {RoundedRectangle(cornerRadius:12).strokeBorder(candidate==item.id ? Color.accentColor:.clear,lineWidth:1.5)}
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityIdentifier("theme-card-"+item.id)
                        .accessibilityAddTraits(candidate==item.id ? .isSelected:[])
                    if personal {
                        Menu {
                            Button(studioText("重命名","Rename")) {beginName(.rename(item.id),initial:item.name)}
                            Button(studioText("复制","Duplicate")) {beginName(.copy(item.id),initial:item.name)}
                            Button(studioText("删除","Delete"),role:.destructive) {deletingID=item.id;confirmDelete=true}
                        } label:{Image(systemName:"ellipsis").frame(width:44,height:30)}
                        .accessibilityLabel(studioText("管理主题","Manage theme"))
                    }
                }
            }
        }
    }
    private func beginName(_ action:NameAction,initial:String) {
        nameAction=action;name=initial;naming=true
    }
    private func commitName() {
        perform {
            switch nameAction {
            case .save:candidate=try store.saveSpaceTheme(name)
            case .saveThenApply(let id):
                _=try store.saveSpaceTheme(name)
                try store.applySpaceTheme(id);candidate=id
            case .rename(let id):try store.renameSpaceTheme(id,name:name)
            case .copy(let id):
                guard let original=store.notebook.spaceThemes.first(where:{$0.id==id}) else{return}
                candidate=try store.saveSpaceTheme(name,snapshot:original.snapshot,select:false)
            }
        }
    }
    private func apply(_ id:String) {perform {try store.applySpaceTheme(id);candidate=id}}
    private func perform(_ action:() throws ->Void) {
        do {try action();error=nil}
        catch {self.error=studioText("主题未保存，请重试。","Theme could not be saved.")}
    }
}

@MainActor
struct SpaceThemeEditor:View {
    @ObservedObject var store:PersonalStore
    let preview:(SpaceThemeSnapshot,Bool)->AnyView
    @State private var draft:SpaceThemeSnapshot
    @State private var baseline:SpaceThemeSnapshot
    @State private var scope:Scope = .colors
    @State private var pane:Pane = .background
    @State private var mode:BackgroundMode = .theme
    @State private var photoItem:PhotosPickerItem?
    @State private var pendingScene:AppearanceScene?
    @State private var importing=false
    @State private var naming=false
    @State private var name=""
    @State private var error:String?
    private enum Scope:String,CaseIterable {
        case colors,home,library
        var title:String {
            switch self {case .colors:return studioText("配色","Colors");case .home:return studioText("首页","Home");case .library:return studioText("贴纸页","Library")}
        }
    }
    private enum Pane:String,CaseIterable {
        case background,material,calendar
        var title:String {
            switch self {case .background:return studioText("背景","Background");case .material:return studioText("材质","Material");case .calendar:return studioText("日历","Calendar")}
        }
    }
    private enum BackgroundMode:String,CaseIterable {
        case theme,color,photo
        var title:String {
            switch self {case .theme:return studioText("主题","Theme");case .color:return studioText("纯色","Color");case .photo:return studioText("照片","Photo")}
        }
    }
    init(store:PersonalStore,preview:@escaping(SpaceThemeSnapshot,Bool)->AnyView) {
        self.store=store;self.preview=preview
        let current=store.notebook.currentSpaceTheme
        _draft=State(initialValue:current)
        _baseline=State(initialValue:store.notebook.spaceThemeBaseline ?? current)
    }
    private var busy:Bool {importing || pendingScene != nil}
    private var surface:SpaceBackground {scope == .library ? draft.library:draft.home.background}
    private var originalSurface:SpaceBackground {scope == .library ? baseline.library:baseline.home.background}
    private var previewMode:SpacePreviewMode {
        switch scope {case .colors:return .overview;case .home:return .home;case .library:return .library}
    }
    var body:some View {
        FixedAppearancePanel(preview:{
            SpacePreviewViewport(snapshot:draft,mode:previewMode,preview:preview)
        },tools:{
            VStack(spacing:8) {
                Picker("Scope",selection:$scope) {
                    ForEach(Scope.allCases,id:\.self){Text($0.title).tag($0)}
                }.pickerStyle(.segmented).disabled(busy).accessibilityIdentifier("theme-edit-scope")
                if scope != .colors {
                    Picker("Category",selection:$pane) {
                        Text(Pane.background.title).tag(Pane.background)
                        Text(Pane.material.title).tag(Pane.material)
                        if scope == .home {Text(Pane.calendar.title).tag(Pane.calendar)}
                    }.pickerStyle(.segmented).disabled(busy).accessibilityIdentifier("theme-edit-category")
                }
            }
        },controls:{
            Group {
                if scope == .colors {paletteControls}
                else {
                    switch pane {
                    case .background:backgroundControls
                    case .material:materialControls
                    case .calendar:calendarControls
                    }
                }
                Button(studioText("恢复本分类","Reset section")) {resetSection()}
                    .disabled(draft==baseline || busy)
                if let error {Text(error).font(.caption).foregroundStyle(.red)}
            }.id(scope.rawValue+"."+pane.rawValue)
        })
        .safeAreaInset(edge:.bottom,spacing:0) {
            HStack(spacing:10) {
                if store.notebook.savedSpaceThemes?.contains(where:{$0.id==store.notebook.activeSpaceThemeID}) == true,
                   draft != baseline {
                    Button(studioText("更新主题","Update")) {
                        if saveDraft() {
                            do {try store.updateSelectedSpaceTheme();baseline=draft;error=nil}
                            catch {self.error=studioText("主题未保存，请重试。","Theme could not be saved.")}
                        }
                    }.buttonStyle(.bordered).disabled(busy)
                }
                Button(studioText("保存为我的主题","Save as my theme")) {
                    guard saveDraft() else{return}
                    name=store.notebook.selectedSpaceTheme?.name ?? "";naming=true
                }.buttonStyle(.borderedProminent).frame(maxWidth:.infinity)
                    .disabled(busy).accessibilityIdentifier("theme-save-personal")
            }.padding(.horizontal,16).padding(.vertical,8).background(.bar)
        }
        .navigationTitle(studioText("编辑主题","Customize theme")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement:.topBarTrailing) {
                Menu {
                    Button(studioText("恢复当前主题","Reset theme")) {draft=baseline;syncMode()}
                } label:{Image(systemName:"ellipsis.circle")}
                .disabled(busy)
            }
        }
        .onChange(of:scope) {_,_ in pane = .background;syncMode()}
        .alert(studioText("主题名称","Theme name"),isPresented:$naming) {
            TextField(studioText("名称","Name"),text:$name)
            Button(studioText("保存","Save")) {
                do {_=try store.saveSpaceTheme(name,snapshot:draft);baseline=draft;error=nil}
                catch {self.error=studioText("主题未保存，请重试。","Theme could not be saved.")}
            }
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
        .task(id:draft) {
            do {try await Task.sleep(for:.milliseconds(300))} catch {return}
            guard !Task.isCancelled else{return}
            _=saveDraft()
        }
        .task(id:photoItem) {
            guard let item=photoItem else{return}
            importing=true
            defer {importing=false;photoItem=nil}
            do {
                guard let bytes=try await item.loadTransferable(type:Data.self) else{throw PersonalStorageError.invalid}
                try Task.checkCancellation()
                try importPhoto(bytes,sceneID:nil)
            } catch {if !Task.isCancelled {self.error=studioText("无法读取照片，请重试。","Unable to use this photo.")}}
        }
        .task(id:pendingScene?.id) {
            guard let scene=pendingScene else{return}
            defer {if pendingScene?.id==scene.id {pendingScene=nil}}
            do {
                let bytes=try await scene.download()
                try Task.checkCancellation()
                guard pendingScene?.id==scene.id else{return}
                try importPhoto(bytes,sceneID:scene.id)
            } catch {if !Task.isCancelled {self.error=studioText("背景下载失败，请重试。","Could not download background.")}}
        }
        .onDisappear {_=saveDraft()}
    }
    private var paletteControls:some View {
        VStack(alignment:.leading,spacing:15) {
            paletteRow(studioText("文字色","Text"),key:\.ink)
            paletteRow(studioText("日历选中色","Selected day"),key:\.tint)
            paletteRow(studioText("强调色","Accent"),key:\.accent)
            paletteRow(studioText("控件底色","Controls"),key:\.control)
        }
    }
    private func paletteRow(_ title:String,key:WritableKeyPath<SpacePalette,JournalRGB>)->some View {
        VStack(alignment:.leading,spacing:6) {
            Text(title).font(.subheadline.weight(.medium))
            AppearanceColorControls(color:Binding(get:{draft.palette[keyPath:key]},set:{draft.palette[keyPath:key]=$0}),swatches:false)
        }
    }
    private var backgroundControls:some View {
        VStack(alignment:.leading,spacing:15) {
            Picker("Background",selection:Binding(get:{mode},set:{selectMode($0)})) {
                ForEach(BackgroundMode.allCases,id:\.self){Text($0.title).tag($0)}
            }.pickerStyle(.segmented).accessibilityIdentifier("theme-background-mode")
            if mode == .color {
                AppearanceColorControls(color:backgroundBinding(\.color))
            }
            if mode == .photo {
                if !store.reusableAppearancePhotos.isEmpty {
                    Text(studioText("我的背景","My backgrounds")).font(.headline)
                    SavedAppearancePhotoStrip(store:store,selected:surface.source == .photo ? surface.photo:nil,disabled:busy) {asset in
                        var next=surface;next.photo=asset;next.sceneID=nil;next.source = .photo;setSurface(next);error=nil
                    }
                }
                PhotosPicker(selection:$photoItem,matching:.images) {
                    Label(studioText("选择照片","Choose photo"),systemImage:"photo")
                }.disabled(busy)
                if importing {ProgressView()}
                if surface.source == .photo {
                    LabeledContent(studioText("柔焦","Soft focus")) {
                        Slider(value:backgroundBinding(\.blur),in:0...100)
                    }
                }
                Text(studioText("实景背景","Real scenery")).font(.headline)
                AppearanceScenePicker(disabled:busy,pendingID:pendingScene?.id,
                                      selectedID:surface.source == .photo ? surface.sceneID:nil) {pendingScene=$0}
            }
        }.disabled(busy)
    }
    private var materialControls:some View {
        AppearanceMaterialControls(material:Binding(get:{surface.material},set:{value in
            var next=surface;next.material=value
            if value != nil && next.source == .original {
                next.source = .solid;next.color=SpacePalette.rgb("#FEFDFA")
            }
            setSurface(next)
        }))
    }
    private var calendarControls:some View {
        VStack(alignment:.leading,spacing:15) {
            Picker(studioText("日历样式","Calendar style"),selection:Binding(get:{draft.home.calendar},set:{value in
                draft.home.calendar=value;draft.home.panel=nil;draft.home.cell=nil
            })) {
                Text(studioText("原始","Original")).tag(HomeCalendarStyle.original)
                Text(studioText("无框","Plain")).tag(HomeCalendarStyle.plain)
                Text(studioText("柔格","Soft grid")).tag(HomeCalendarStyle.soft)
                Text(studioText("细线","Fine lines")).tag(HomeCalendarStyle.lines)
            }
            Picker(studioText("日期形状","Day shape"),selection:Binding(get:{draft.home.shape ?? .rounded},set:{draft.home.shape=$0})) {
                Text(studioText("圆形","Circle")).tag(HomeDayShape.circle)
                Text(studioText("圆角","Rounded")).tag(HomeDayShape.rounded)
                Text(studioText("方格","Square")).tag(HomeDayShape.square)
            }.pickerStyle(.segmented)
            LabeledContent(studioText("日历背景","Calendar background")) {
                Slider(value:Binding(get:{draft.home.appearance().panelOpacity},set:{draft.home.panel=$0}),in:0...1)
            }
            LabeledContent(studioText("日期背景","Day background")) {
                Slider(value:Binding(get:{draft.home.appearance().dayOpacity},set:{draft.home.cell=$0}),in:0...1)
            }
        }
    }
    private func backgroundBinding<T>(_ key:WritableKeyPath<SpaceBackground,T>)->Binding<T> {
        Binding(get:{surface[keyPath:key]},set:{value in var next=surface;next[keyPath:key]=value;setSurface(next)})
    }
    private func setSurface(_ value:SpaceBackground) {
        if scope == .library {draft.library=value}
        else {draft.home.background=value}
    }
    private func syncMode() {
        let current=surface,original=originalSurface
        if current.source==original.source && current.color==original.color && current.photo==original.photo {mode = .theme}
        else {mode=current.source == .photo ? .photo:.color}
    }
    private func selectMode(_ next:BackgroundMode) {
        mode=next;error=nil
        var value=surface
        switch next {
        case .theme:
            value.source=originalSurface.source;value.color=originalSurface.color
            value.photo=originalSurface.photo;value.sceneID=originalSurface.sceneID
        case .color:value.source = .solid
        case .photo:if value.photo != nil {value.source = .photo}
        }
        setSurface(value)
    }
    private func resetSection() {
        if scope == .colors {draft.palette=baseline.palette;return}
        switch pane {
        case .background:
            let material=surface.material
            var next=originalSurface;next.material=material;setSurface(next);syncMode()
        case .material:
            var next=surface;next.material=originalSurface.material;setSurface(next)
        case .calendar:
            draft.home.calendar=baseline.home.calendar;draft.home.panel=baseline.home.panel
            draft.home.cell=baseline.home.cell;draft.home.shape=baseline.home.shape
        }
    }
    @discardableResult private func saveDraft()->Bool {
        guard draft.valid else{return false}
        do {try store.editSpaceTheme(draft);error=nil;return true}
        catch {self.error=studioText("外观未保存，请重试。","Appearance could not be saved.");return false}
    }
    private func importPhoto(_ data:Data,sceneID:String?) throws {
        guard saveDraft() else{throw PersonalStorageError.invalid}
        let library=scope == .library
        let base=library ? (store.notebook.libraryAppearance ?? HomeAppearance()):(store.notebook.homeAppearance ?? HomeAppearance())
        let value=library ? draft.library.appearance(over:base):draft.home.appearance(over:base)
        let result=try store.importHomeAppearancePhoto(data,draft:value,library:library,sceneID:sceneID)
        setSurface(SpaceBackground(result));mode = .photo;error=nil
    }
}

@MainActor
struct DefaultPaperSettings:View {
    @ObservedObject var store:PersonalStore
    let sampleDay:String?
    @State private var draft:Draft
    @State private var error:String?
    private struct Draft:Equatable {
        var finish:PaperFinish
        var color:JournalRGB?
    }
    init(store:PersonalStore,sampleDay:String?) {
        self.store=store;self.sampleDay=sampleDay
        _draft=State(initialValue:.init(finish:store.notebook.defaultFinish ?? .fine,color:store.notebook.defaultPaperColor))
    }
    private var sampleColor:JournalRGB {
        draft.color ?? SpacePalette.rgb(draft.finish == .fine ? "#FBF8F1":draft.finish == .rough ? "#EBDDD1":"#F5F1EB")
    }
    var body:some View {
        FixedAppearancePanel(preview:{
            JournalPaperSample(day:sampleDay,page:sampleDay.map{store.displayPage($0)} ?? PersonalPage(),
                               theme:store.notebook.theme,finish:draft.finish,store:store)
                .background(sampleColor.color).clipShape(RoundedRectangle(cornerRadius:12)).padding(.horizontal,24)
                .overlay {
                    if let color=draft.color {
                        VStack(alignment:.leading,spacing:12) {
                            Text("Aa").font(.system(size:32,design:.serif)).foregroundStyle(store.notebook.theme.ink)
                            Text("Moments").font(.caption).foregroundStyle(store.notebook.theme.ink)
                        }.frame(maxWidth:.infinity,maxHeight:.infinity)
                            .background(color.color).journalMaterial(material(draft.finish),unit:0.8)
                            .clipShape(RoundedRectangle(cornerRadius:12)).padding(.horizontal,24)
                    }
                }
        },tools:{
            Picker(studioText("质感","Paper"),selection:$draft.finish) {
                ForEach(PaperFinish.allCases,id:\.self){Text(MomentL10n.text($0.rawValue)).tag($0)}
            }.pickerStyle(.segmented)
        },controls:{
            Text(studioText("纸张颜色","Paper color")).font(.headline)
            AppearanceColorControls(color:Binding(get:{sampleColor},set:{draft.color=$0}))
            Button(studioText("恢复默认","Restore default")) {draft=Draft(finish:.fine,color:nil)}
            if let error {Text(error).font(.caption).foregroundStyle(.red)}
        }).navigationTitle(studioText("默认纸张","Default paper")).navigationBarTitleDisplayMode(.inline)
            .task(id:draft) {
                do {try await Task.sleep(for:.milliseconds(300))} catch {return}
                guard !Task.isCancelled else{return};save()
            }.onDisappear {save()}
    }
    private func material(_ finish:PaperFinish)->JournalMaterial {
        let preset:JournalMaterialPreset
        switch finish {case .fine:preset = .finePaper;case .rough:preset = .handmade;case .frosted:preset = .matte}
        return JournalMaterial(preset:preset,strength:0.48)
    }
    private func save() {
        do {try store.setDefaultPaper(finish:draft.finish,color:draft.color);error=nil}
        catch {self.error=studioText("纸张未保存，请重试。","Paper could not be saved.")}
    }
}
