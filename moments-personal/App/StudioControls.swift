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
    let choose: (StudioTool) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Namespace private var marker
    var body: some View {
        HStack(spacing:0) {
            ForEach(StudioTool.allCases,id:\.self) { tool in
                let selected = active == tool
                Button {
                    if active != tool {UISelectionFeedbackGenerator().selectionChanged()}
                    choose(tool)
                } label: {
                    VStack(spacing:3) {
                        Image(systemName:tool.icon).font(.system(size:17)).frame(height:21)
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
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(tool.identifier)
            }
        }.foregroundStyle(theme.ink)
        .animation(JournalMotion.panel(reduced:reduced),value:active)
    }
}

struct StudioPicker: View {
    let page: PersonalPage
    let apply: (MomentTemplate?) -> Void
    let media: () -> Void
    let error: (String) -> Void
    @AppStorage(MomentTemplate.savedKey) private var saved = Data()
    @AppStorage(MomentTemplate.defaultKey) private var preferred = Data()
    @State private var importing = false
    @State private var editing = false
    @State private var caption = ""
    private var custom: MomentTemplate? {
        guard let result = try? JSONDecoder().decode(MomentTemplate.self,from:saved),result.valid else {return nil}
        return result
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:8) {
                HStack {
                    Text(page.studio?.kind.title ?? StudioTool.template.title).font(.subheadline.bold())
                    Spacer()
                    Button(studioText("选择素材  ›","Add media  ›"),action:media)
                        .accessibilityIdentifier("studio-choose-media")
                }.frame(minHeight:44)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:12) {
                        ForEach(MomentTemplate.Kind.allCases,id:\.self) { kind in
                            card(MomentTemplate(kind),kind.title)
                        }
                        if let custom {card(custom,studioText("我的模板","Saved"))}
                        Button {importing=true} label:{
                            VStack {Image(systemName:"plus").frame(width:66,height:88); Text(studioText("导入","Import")).font(.caption)}
                        }
                    }.padding(.horizontal,3).padding(.top,3)
                }
                if let current = page.studio {
                    if current.kind == .lamp {
                        HStack {
                            Button {month(-1,current)} label:{Image(systemName:"chevron.left").frame(width:44,height:44)}
                            Text(verbatim:"\(current.year) / \(current.month)").monospacedDigit()
                            Button {month(1,current)} label:{Image(systemName:"chevron.right").frame(width:44,height:44)}
                        }
                    }
                    HStack {
                        Button(studioText("改文字","Caption")) {caption=current.caption;editing=true}
                        Spacer()
                        Button(studioText("装饰","Ornaments")) {var next=current; next.ornaments.toggle();apply(next)}
                        Spacer()
                        Button(studioText("解除模板","Detach")) {apply(nil)}
                    }.frame(minHeight:44)
                    Button(studioText("设为默认模板","Set as default")) {
                        do {preferred = try JSONEncoder().encode(MomentTemplate.capture(page))}
                        catch {self.error(error.localizedDescription)}
                    }.frame(minHeight:44)
                }
                if !preferred.isEmpty {
                    Button(studioText("清除默认模板","Clear default")) {preferred=Data()}.frame(minHeight:44)
                }
            }.font(.subheadline).buttonStyle(.plain)
        }
        .alert(studioText("文字","Caption"),isPresented:$editing) {
            TextField("",text:$caption)
            Button(studioText("确定","Done")) {
                if var recipe=page.studio {recipe.caption=String(caption.prefix(300));apply(recipe)}
            }
            Button(studioText("取消","Cancel"),role:.cancel){}
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]) { result in
            do {
                let url=try result.get()
                let accessed=url.startAccessingSecurityScopedResource()
                defer {if accessed {url.stopAccessingSecurityScopedResource()}}
                let file=try FileHandle(forReadingFrom:url)
                defer {try? file.close()}
                guard let data=try file.read(upToCount:1_048_577),data.count<=1_048_576 else {throw PersonalStorageError.invalid}
                let recipe=try JSONDecoder().decode(MomentTemplate.self,from:data)
                guard recipe.valid else {throw PersonalStorageError.invalid}
                saved=try JSONEncoder().encode(recipe)
                apply(recipe)
            } catch {self.error(error.localizedDescription)}
        }
    }
    private func month(_ delta:Int,_ current:MomentTemplate) {
        guard let date=MomentTemplate.calendar.date(byAdding:.month,value:delta,to:current.first) else{return}
        var next=current
        next.month=MomentTemplate.calendar.component(.month,from:date)
        next.year=MomentTemplate.calendar.component(.year,from:date)
        next.slots=[]
        apply(next)
    }
    private func card(_ recipe:MomentTemplate,_ name:String)->some View {
        Button {apply(recipe)} label:{
            VStack(spacing:5) {
                ZStack {
                    StudioArtwork(recipe:recipe)
                    ForEach(0..<min(recipe.capacity,31),id:\.self) { i in
                        let frame=recipe.slot(i).frame
                        if recipe.kind != .lamp || i%3 == 1 {
                            Rectangle().fill(Color.black.opacity(0.18))
                                .frame(width:frame.width*66,height:frame.height*88)
                                .position(x:frame.midX*66,y:frame.midY*88)
                        }
                    }
                    StudioArtwork(recipe:recipe,foreground:true)
                }.frame(width:66,height:88).clipShape(RoundedRectangle(cornerRadius:7))
                 .overlay {if recipe == page.studio {RoundedRectangle(cornerRadius:7).strokeBorder(lineWidth:2)}}
                Text(verbatim:name).font(.caption)
            }
        }.accessibilityLabel(Text(verbatim:name))
    }
}
