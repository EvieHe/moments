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
    private var appearanceShadow: StickerDisplayShadow {
        StickerDisplayShadow(color:(JournalColorPalette.parse(shadowColor)?.color ?? .black).opacity(min(0.4,max(0,shadowOpacity))),
            radius:CGFloat(min(10,max(0,shadowRadius))),
            offset:CGSize(width:min(8,max(-8,shadowX)),height:min(8,max(-8,shadowY))))
    }
    var body:some View {
        let record=store.dailySticker(id)
        let bg=record?.listBackdrop ?? StickerListBackdrop(rawValue:backdrop) ?? .paper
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
        return Group {
            if let style=record?.receivedAppearance {
                PersonalCutout(image:visible,edge:.original,width:style.thickness,hasShadow:shadow,
                    customTint:style.color.color,outlinePattern:style.pattern,outlineGap:style.gap,outlineUnit:widthScale,displayShadow:appearanceShadow)
            } else {
                PersonalCutout(image:visible,edge:outline ? .white:.original,width:min(4,max(1,edgeWidth)),hasShadow:shadow,
                    customTint:JournalColorPalette.parse(outlineColor)?.color,displayShadow:appearanceShadow,
                    outerContourTint:outline ? Color(red:0.80,green:0.75,blue:0.69).opacity(0.70):nil)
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


/// The existing Settings/Stickers section owns these preferences. Preview
/// and consumers use CollectionStickerArtwork, not a second image renderer.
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
    @AppStorage("moments.sticker.ribbon.density") private var density=4.5
    @AppStorage("moments.sticker.ribbon.spacing") private var spacing=10.0

    private func color(_ value: Binding<String>, fallback: Color) -> Binding<Color> {
        Binding(get:{JournalColorPalette.parse(value.wrappedValue)?.color ?? fallback},
                set:{next in if let rgb=JournalRGB(color:next) {value.wrappedValue=JournalColorPalette.hex(rgb)}})
    }
    private func adjustment(_ title:String, _ value:Binding<Double>, range:ClosedRange<Double>, step:Double) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(MomentL10n.text(title)).font(.caption)
            Slider(value:value,in:range,step:step).accessibilityLabel(MomentL10n.text(title))
        }
    }
    var body: some View {
        if !previewAssets.isEmpty {
            HStack(spacing:CGFloat(spacing)) {
                ForEach(Array(previewAssets.prefix(3)),id:\.self) { key in
                    let height=max(44,min(94,96-10*(density-2)))
                    CollectionStickerArtwork(store:store,id:key,tier:.small,surfaceBackdrop:false)
                        .frame(height:height).frame(maxWidth:.infinity)
                }
            }.padding(8)
                .background((StickerListBackdrop(rawValue:backdrop) ?? .paper).color,in:RoundedRectangle(cornerRadius:10))
                .accessibilityHidden(true)
        }
        DisclosureGroup(MomentL10n.text("Outline")) {
            Toggle(MomentL10n.text("Outline"),isOn:$outline).accessibilityIdentifier("sticker-list-outline-enabled")
            if outline {
                ColorPicker(MomentL10n.text("Edge color"),selection:color($outlineColor,fallback:.white),supportsOpacity:false)
                adjustment("Width",$edgeWidth,range:1...4,step:0.2)
            }
        }.accessibilityIdentifier("sticker-list-outline-controls")
        DisclosureGroup(MomentL10n.text("Shadow")) {
            Toggle(MomentL10n.text("Shadow"),isOn:$shadow).accessibilityIdentifier("sticker-list-shadow-enabled")
            if shadow {
                ColorPicker(MomentL10n.text("Color"),selection:color($shadowColor,fallback:.black),supportsOpacity:false)
                adjustment("Opacity",$shadowOpacity,range:0...0.4,step:0.01)
                adjustment("Blur",$shadowRadius,range:0...10,step:0.5)
                adjustment("Horizontal offset",$shadowX,range:-8...8,step:0.5)
                adjustment("Vertical offset",$shadowY,range:-8...8,step:0.5)
            }
        }.accessibilityIdentifier("sticker-list-shadow-controls")
        DisclosureGroup(MomentL10n.text("Size & spacing")) {
            adjustment("Size",$density,range:2...6,step:0.5)
            adjustment("Spacing",$spacing,range:4...20,step:1)
        }.accessibilityIdentifier("sticker-list-density-controls")
        Picker(MomentL10n.text("Background"),selection:$backdrop) {
            ForEach(StickerListBackdrop.allCases) {value in
                Text(MomentL10n.text(value.rawValue)).tag(value.rawValue)
            }
        }
        Button(MomentL10n.text("Restore default")) {
            outline=true;edgeWidth=2.0;outlineColor="#FFFDF8"
            shadow=true;shadowColor="#302820";shadowOpacity=0.18;shadowRadius=5;shadowX=0;shadowY=3
            backdrop=StickerListBackdrop.paper.rawValue;density=4.5;spacing=10
        }.accessibilityIdentifier("sticker-list-restore-default")
    }
}
