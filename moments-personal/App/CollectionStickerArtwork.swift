import SwiftUI

/// Local display settings affect collection and daily tiles, not saved pages.
enum StickerListBackdrop:String,CaseIterable,Codable,Identifiable {
    case clear="None", paper="Paper", cream="Cream", sage="Sage", gray="Gray"
    var id:String {rawValue}
    var color:Color {
        switch self {
        case .clear:.clear
        case .paper:Color(red:0.957,green:0.941,blue:0.913)
        case .cream:Color(red:0.95,green:0.92,blue:0.86)
        case .sage:Color(red:0.86,green:0.90,blue:0.85)
        case .gray:Color(red:0.89,green:0.89,blue:0.88)
        }
    }
}


struct StickerDisplayStyle:Equatable {
    var outline=true
    var edgeWidth=2.0
    var outlineColor="#FFFDF8"
    var shadow=true
    var shadowColor="#302820"
    var shadowOpacity=0.18
    var shadowRadius=5.0
    var shadowX=0.0
    var shadowY=3.0
    var backdrop=StickerListBackdrop.paper.rawValue
    var density=3.0
    var spacing=10.0
    static let defaults=Self()
    var resolvedBackdrop:StickerListBackdrop {StickerListBackdrop(rawValue:backdrop) ?? .paper}
    var resolvedShadow:StickerDisplayShadow {
        .init(color:(JournalColorPalette.parse(shadowColor)?.color ?? .black).opacity(min(0.4,max(0,shadowOpacity))),
              radius:CGFloat(min(10,max(0,shadowRadius))),
              offset:CGSize(width:min(8,max(-8,shadowX)),height:min(8,max(-8,shadowY))))
    }
}

/// Collection surfaces resolve the current display digest, unlike immutable
/// journal placement snapshots.
@MainActor
struct CollectionStickerArtwork: View {
    @ObservedObject var store:PersonalStore
    let id:String
    let tier:JournalPreviewTier
    var widthScale:Double=0.35
    var trim:TemplateStickerTrim?=nil
    var playMotion=false
    var surfaceBackdrop=true
    var displayOverride:StickerDisplayStyle?=nil
    @AppStorage("moments.sticker.list.edge") private var edgeWidth=2.0
    @AppStorage("moments.sticker.list.shadow") private var shadow=true
    @AppStorage("moments.sticker.list.backdrop") private var backdrop=StickerListBackdrop.paper.rawValue
    @AppStorage("moments.sticker.list.outline") private var outline=true
    @AppStorage("moments.sticker.list.outline.color") private var outlineColor="#FFFDF8"
    @AppStorage("moments.sticker.list.shadow.color") private var shadowColor="#302820"
    @AppStorage("moments.sticker.list.shadow.opacity") private var shadowOpacity=0.18
    @AppStorage("moments.sticker.list.shadow.radius") private var shadowRadius=5.0
    @AppStorage("moments.sticker.list.shadow.x") private var shadowX=0.0
    @AppStorage("moments.sticker.list.shadow.y") private var shadowY=3.0
    private var displayStyle:StickerDisplayStyle {
        displayOverride ?? StickerDisplayStyle(outline:outline,edgeWidth:edgeWidth,outlineColor:outlineColor,
            shadow:shadow,shadowColor:shadowColor,shadowOpacity:shadowOpacity,shadowRadius:shadowRadius,
            shadowX:shadowX,shadowY:shadowY,backdrop:backdrop)
    }
    var body:some View {
        let record=store.dailySticker(id)
        let bg=(displayOverride == nil ? record?.listBackdrop:nil) ?? displayStyle.resolvedBackdrop
        JournalThumbnail(store:store,key:record?.displayAsset ?? id,tier:tier,showProgress:false) {image in
            if let record,record.displayAsset==record.id,
               let motion=record.dynamicSticker,motion.valid {
                JournalListMotionArtwork(store:store,motion:motion,still:image,tier:tier,playing:playMotion) {frame in
                    artwork(frame,record:record)
                }
            } else {
                artwork(image,record:record)
            }
        }.background(surfaceBackdrop && bg != .paper ? bg.color:.clear,in:RoundedRectangle(cornerRadius:9))
    }

    private func artwork(_ image:UIImage,record:PersonalSticker?) -> some View {
        let visible=JournalStickerAlpha.crop(image,trim:trim) ?? image
        let display=displayStyle
        return Group {
            if displayOverride == nil,let style=record?.receivedAppearance {
                PersonalCutout(image:visible,edge:.original,width:style.thickness,hasShadow:display.shadow,
                    customTint:style.color.color,outlinePattern:style.pattern,outlineGap:style.gap,outlineUnit:widthScale,displayShadow:display.resolvedShadow)
            } else {
                PersonalCutout(image:visible,edge:display.outline ? .white:.original,width:min(4,max(1,display.edgeWidth)),hasShadow:display.shadow,
                    customTint:JournalColorPalette.parse(display.outlineColor)?.color,displayShadow:display.resolvedShadow,
                    outerContourTint:display.outline ? Color(red:0.80,green:0.75,blue:0.69).opacity(0.70):nil)
            }
        }
    }
}

/// The ribbon admits at most two visible dynamic subjects. Decode on the
/// existing bounded thumbnail cache, never the source movie or full-size image.
/// A stopped task cannot install a frame into a different sticker.
@MainActor
private struct JournalListMotionArtwork<Artwork:View>:View {
    let store:PersonalStore
    let motion:JournalDynamicSticker
    let still:UIImage
    let tier:JournalPreviewTier
    let playing:Bool
    @ViewBuilder let artwork:(UIImage)->Artwork
    @Environment(\.scenePhase) private var scene
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.journalMotionLoad) private var motionLoad
    @State private var frame:UIImage?
    @State private var frameMotion:JournalDynamicSticker?
    @State private var frameTier:JournalPreviewTier?
    @State private var frameIndex=0
    @State private var token:UUID?
    private struct Request:Equatable {
        let motion:JournalDynamicSticker
        let tier:JournalPreviewTier
        let active:Bool
        let sampleRate:Int
    }
    var body:some View {
        let rate=max(1,min(JournalPlaybackBudget.sampleRate(activeCount:motionLoad,preferred:motion.fps),12/max(1,motionLoad)))
        let request=Request(motion:motion,tier:tier,active:playing && scene == .active && !reduced,sampleRate:rate)
        let matches=frameMotion==motion && frameTier==tier
        artwork(matches ? (frame ?? still):still)
            .task(id:request) {
                let id=UUID();token=id
                defer {if token==id {token=nil}}
                if frameMotion != motion || frameTier != tier {
                    frame=nil;frameIndex=0;frameMotion=motion;frameTier=tier
                }
                guard request.active,motion.valid else{return}
                let started=ProcessInfo.processInfo.systemUptime
                let phase=Double(frameIndex)/max(1,Double(motion.fps))
                let clock=ContinuousClock()
                let tick=Duration.nanoseconds(Int64(1_000_000_000/request.sampleRate))
                var previous:String? = frame != nil && motion.frames.indices.contains(frameIndex) ? motion.frames[frameIndex]:nil
                while !Task.isCancelled,token==id {
                    let deadline=clock.now+tick
                    let elapsed=phase+ProcessInfo.processInfo.systemUptime-started
                    if let index=JournalDynamicPlayback.index(elapsed:elapsed,fps:motion.fps,count:motion.frames.count) {
                        let key=motion.frames[index]
                        if key != previous,let image=await store.thumbnail(key,tier:tier) {
                            guard !Task.isCancelled,token==id else{return}
                            frame=image;frameIndex=index;previous=key
                        }
                    }
                    do {try await clock.sleep(until:max(deadline,clock.now+tick/2))} catch {return}
                }
            }
            .onDisappear {token=nil;frame=nil;frameIndex=0}
            .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) {_ in
                token=nil;frame=nil;frameIndex=0
            }
    }
}

/// One visual and geometry contract for daily, collection and editor pickers.
/// IDs and actions remain owned by each host, so no record is implicitly
/// restored into the library or inserted in a journal.
enum StickerGridMetrics {
    static let inset:CGFloat=18
    static let columnGap:CGFloat=9
    static let rowGap:CGFloat=16
    static let artworkInset:CGFloat=5
    static func columns(_ value:Int)->[GridItem] {
        Array(repeating:GridItem(.flexible(minimum:0),spacing:columnGap),count:max(1,value))
    }
    static func tileWidth(viewport:CGFloat,columns:Int)->CGFloat {
        let count=max(1,columns)
        return max(1,(viewport-2*inset-CGFloat(count-1)*columnGap)/CGFloat(count))
    }

    /// Grid is the measured inner LazyVGrid rect (excluding its padding).
    /// A focal-frame request needs only visible rows, regardless of library size.
    static func uniformFrame(index:Int,columns:Int,grid:CGRect)->CGRect? {
        guard index>=0,columns>0,grid.width.isFinite,grid.width>0,
              grid.minX.isFinite,grid.minY.isFinite else{return nil}
        let width=max(1,(grid.width-CGFloat(columns-1)*columnGap)/CGFloat(columns))
        return CGRect(x:grid.minX+CGFloat(index%columns)*(width+columnGap),
                      y:grid.minY+CGFloat(index/columns)*(width+rowGap),width:width,height:width)
    }
    static func visibleFrames(keys:[String],columns:Int,grid:CGRect,viewport:CGSize)->[String:CGRect] {
        guard !keys.isEmpty,viewport.width.isFinite,viewport.height.isFinite,
              viewport.width>0,viewport.height>0,
              let first=uniformFrame(index:0,columns:columns,grid:grid) else{return [:]}
        let pitch=first.height+rowGap
        let lastRow=(keys.count-1)/columns
        let lo=Int(min(CGFloat(lastRow),max(0,floor(-grid.minY/pitch)-1)))
        let hi=Int(min(CGFloat(lastRow),max(0,ceil((viewport.height-grid.minY)/pitch)+1)))
        guard lo<=hi else{return [:]}
        let visible=CGRect(origin:.zero,size:viewport)
        var result:[String:CGRect]=[:]
        for index in (lo*columns)..<min(keys.count,(hi+1)*columns) {
            if let frame=uniformFrame(index:index,columns:columns,grid:grid),frame.intersects(visible) {
                result[keys[index]]=frame
            }
        }
        return result
    }
}

@MainActor
struct StickerGridArtwork:View {
    let store:PersonalStore
    let asset:String
    let tier:JournalPreviewTier
    var trim:TemplateStickerTrim?=nil
    var selected:Bool=false
    var aspect:CGFloat=1
    var reveal:JournalRevealPhase = .immediate
    var revealOrder:Int=0
    var playMotion=false
    var surfaceBackdrop=true
    var body:some View {
        Color.clear.aspectRatio(aspect,contentMode:.fit)
            .overlay {
                CollectionStickerArtwork(store:store,id:asset,tier:tier,trim:trim,playMotion:playMotion,surfaceBackdrop:surfaceBackdrop)
                    .padding(StickerGridMetrics.artworkInset)
                    .journalReveal(reveal,style:.tile,order:revealOrder)
            }
            .overlay(alignment:.topTrailing) {
                if selected {MomentIcon("checkmark.circle.fill",size:19).padding(3)}
            }
    }
}


/// Independent display preferences, using the same artwork renderer as
/// daily and library surfaces. Changes persist on pause or exit.
@MainActor
struct StickerListSettings: View {
    let store: PersonalStore
    let previewAssets: [String]
    @AppStorage("moments.sticker.list.edge") private var edgeWidth=2.0
    @AppStorage("moments.sticker.list.shadow") private var shadow=true
    @AppStorage("moments.sticker.list.backdrop") private var backdrop=StickerListBackdrop.paper.rawValue
    @AppStorage("moments.sticker.list.outline") private var outline=true
    @AppStorage("moments.sticker.list.outline.color") private var outlineColor="#FFFDF8"
    @AppStorage("moments.sticker.list.shadow.color") private var shadowColor="#302820"
    @AppStorage("moments.sticker.list.shadow.opacity") private var shadowOpacity=0.18
    @AppStorage("moments.sticker.list.shadow.radius") private var shadowRadius=5.0
    @AppStorage("moments.sticker.list.shadow.x") private var shadowX=0.0
    @AppStorage("moments.sticker.list.shadow.y") private var shadowY=3.0
    @AppStorage("moments.sticker.ribbon.density") private var density=StickerDisplayStyle.defaults.density
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing=StickerDisplayStyle.defaults.spacing
    @State private var draft=StickerDisplayStyle.defaults
    @State private var loaded=false
    @State private var section:Section = .outline
    private enum Section:String,CaseIterable {
        case outline,shadow,size,backdrop
        var title:String {
            switch self {
            case .outline:return studioText("描边","Outline")
            case .shadow:return studioText("阴影","Shadow")
            case .size:return studioText("尺寸","Size")
            case .backdrop:return studioText("底色","Backdrop")
            }
        }
    }
    private var stored:StickerDisplayStyle {
        .init(outline:outline,edgeWidth:edgeWidth,outlineColor:outlineColor,shadow:shadow,
              shadowColor:shadowColor,shadowOpacity:shadowOpacity,shadowRadius:shadowRadius,
              shadowX:shadowX,shadowY:shadowY,backdrop:backdrop,density:density,spacing:spacing)
    }
    private func color(_ value:Binding<String>,fallback:Color)->Binding<Color> {
        Binding(get:{JournalColorPalette.parse(value.wrappedValue)?.color ?? fallback},
                set:{next in if let rgb=JournalRGB(color:next){value.wrappedValue=JournalColorPalette.hex(rgb)}})
    }
    private func adjustment(_ title:String,_ value:Binding<Double>,range:ClosedRange<Double>,step:Double)->some View {
        VStack(alignment:.leading,spacing:4) {
            Text(MomentL10n.text(title)).font(.caption)
            Slider(value:value,in:range,step:step).accessibilityLabel(MomentL10n.text(title))
        }
    }
    var body:some View {
        FixedAppearancePanel(preview:{
            HStack(spacing:CGFloat(draft.spacing)) {
                ForEach(Array(previewAssets.prefix(3)),id:\.self) {key in
                    let height=max(44,min(124,144-18*(draft.density-2)))
                    CollectionStickerArtwork(store:store,id:key,tier:.small,surfaceBackdrop:true,displayOverride:draft)
                        .frame(height:height).frame(maxWidth:.infinity)
                }
                if previewAssets.isEmpty {
                    ForEach(["leaf.fill","heart.fill","star.fill"],id:\.self) {symbol in
                        if let image=UIImage(systemName:symbol) {
                            PersonalCutout(image:image,edge:draft.outline ? .white:.original,width:draft.edgeWidth,
                                           hasShadow:draft.shadow,customTint:JournalColorPalette.parse(draft.outlineColor)?.color,
                                           displayShadow:draft.resolvedShadow)
                                .frame(width:64,height:64)
                                .background(draft.resolvedBackdrop.color,in:RoundedRectangle(cornerRadius:9))
                        }
                    }
                }
            }.padding(14).frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(StickerListBackdrop.paper.color,in:RoundedRectangle(cornerRadius:14))
                .padding(.horizontal,16).accessibilityHidden(true)
        },tools:{
            Picker("Display",selection:$section) {
                ForEach(Section.allCases,id:\.self){Text($0.title).tag($0)}
            }.pickerStyle(.segmented).accessibilityIdentifier("sticker-display-category")
        },controls:{
            switch section {
            case .outline:
                VStack(alignment:.leading,spacing:16) {
                    Toggle(MomentL10n.text("Outline"),isOn:$draft.outline).accessibilityIdentifier("sticker-list-outline-enabled")
                    if draft.outline {
                        ColorPicker(MomentL10n.text("Edge color"),selection:color($draft.outlineColor,fallback:.white),supportsOpacity:false)
                        adjustment("Width",$draft.edgeWidth,range:1...4,step:0.2)
                    }
                }.accessibilityIdentifier("sticker-list-outline-controls")
            case .shadow:
                VStack(alignment:.leading,spacing:16) {
                    Toggle(MomentL10n.text("Shadow"),isOn:$draft.shadow).accessibilityIdentifier("sticker-list-shadow-enabled")
                    if draft.shadow {
                        ColorPicker(MomentL10n.text("Color"),selection:color($draft.shadowColor,fallback:.black),supportsOpacity:false)
                        adjustment("Opacity",$draft.shadowOpacity,range:0...0.4,step:0.01)
                        adjustment("Blur",$draft.shadowRadius,range:0...10,step:0.5)
                        adjustment("Horizontal offset",$draft.shadowX,range:-8...8,step:0.5)
                        adjustment("Vertical offset",$draft.shadowY,range:-8...8,step:0.5)
                    }
                }.accessibilityIdentifier("sticker-list-shadow-controls")
            case .size:
                VStack(alignment:.leading,spacing:16) {
                    adjustment("Size",$draft.density,range:2...6,step:0.5)
                    adjustment("Spacing",$draft.spacing,range:4...20,step:1)
                }.accessibilityIdentifier("sticker-list-density-controls")
            case .backdrop:
                Picker(MomentL10n.text("Background"),selection:$draft.backdrop) {
                    ForEach(StickerListBackdrop.allCases){value in Text(MomentL10n.text(value.rawValue)).tag(value.rawValue)}
                }
            }
            Button(MomentL10n.text("Restore default")) {draft=StickerDisplayStyle.defaults}
                .accessibilityIdentifier("sticker-list-restore-default")
        })
        .navigationTitle(studioText("贴纸展示","Sticker display")).navigationBarTitleDisplayMode(.inline)
        .onAppear {if !loaded {draft=stored;loaded=true}}
        .task(id:draft) {
            do {try await Task.sleep(for:.milliseconds(300))} catch {return}
            guard !Task.isCancelled else{return};save()
        }.onDisappear {save()}
    }
    private func save() {
        guard loaded else{return}
        if outline != draft.outline {outline=draft.outline}
        if edgeWidth != draft.edgeWidth {edgeWidth=draft.edgeWidth}
        if outlineColor != draft.outlineColor {outlineColor=draft.outlineColor}
        if shadow != draft.shadow {shadow=draft.shadow}
        if shadowColor != draft.shadowColor {shadowColor=draft.shadowColor}
        if shadowOpacity != draft.shadowOpacity {shadowOpacity=draft.shadowOpacity}
        if shadowRadius != draft.shadowRadius {shadowRadius=draft.shadowRadius}
        if shadowX != draft.shadowX {shadowX=draft.shadowX}
        if shadowY != draft.shadowY {shadowY=draft.shadowY}
        if backdrop != draft.backdrop {backdrop=draft.backdrop}
        if density != draft.density {density=draft.density}
        if spacing != draft.spacing {spacing=draft.spacing}
    }
}
