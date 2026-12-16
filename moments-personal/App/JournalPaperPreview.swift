import SwiftUI
import UIKit
import CoreImage

/// Same date/title hierarchy in the editable board, preview and exported paper.
struct JournalPaperHeader: View {
    let day: String
    let theme: PaperTheme
    let finish: PaperFinish
    var blank = false
    var pageTitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(pageTitle.map { $0.uppercased() } ?? (day == PersonalDay.today ? "TODAY" : PersonalDay.label(day).uppercased()))
                .font(.caption2.weight(.semibold)).tracking(2).foregroundStyle(theme.ink)
            if pageTitle == nil && !blank {
                InkTitle(text:
                    (PersonalDay.date(day)?.formatted(.dateTime.weekday(.wide).locale(PersonalDay.displayLocale)) ?? PersonalDay.label(day)),
                    finish: finish)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }
}

/// An active page promises motion for each unpaused item. A small cover is
/// only a preview: bound its decoding work and consider its visible crop first.
private struct JournalMotionLoadKey:EnvironmentKey {static let defaultValue=1}
extension EnvironmentValues {
    var journalMotionLoad:Int {
        get {self[JournalMotionLoadKey.self]}
        set {self[JournalMotionLoadKey.self]=max(1,newValue)}
    }
}

enum JournalPlaybackBudget {
    /// Degrade frame *sampling*, not playback eligibility or export timing.
    /// Every active clip still follows elapsed real time. Keep small groups at
    /// their original cadence and prevent large pages from saturating raster work.
    static func sampleRate(activeCount:Int,preferred:Int)->Int {
        let budget=activeCount<=3 ? 24 : activeCount<=6 ? 20 : activeCount<=10 ? 15 : 12
        return max(1,min(preferred,budget))
    }
    enum Surface { case readingPage, notebookPager, coverPreview }

    static func playsInReader(_ layer:PersonalLayer)->Bool {
        layer.motionPaused != true && (layer.photoMovie != nil || layer.dynamicSticker?.frames.first == layer.sticker)
    }

    static func playsAuthoredEffect(_ layer:PersonalLayer)->Bool {
        layer.motionPaused != true && layer.decorationMotion?.valid == true && layer.decorationMotion?.paused == false
    }

    static func foregroundIDs(_ page:PersonalPage,surface:Surface = .readingPage,
                              visibleIDs:Set<UUID>?=nil)->Set<UUID> {
        let eligible=page.items.filter { layer in
            playsInReader(layer) && (visibleIDs?.contains(layer.id) ?? true)
        }
        switch surface {
        case .readingPage, .notebookPager:
            return Set(eligible.map(\.id))
        case .coverPreview:
            let remaining=page.paperBackground?.movie == nil ? 3:2
            return Set(eligible.prefix(remaining).map(\.id))
        }
    }
}

/// Optional reader interaction, independent of the editor's transactions.
struct NotebookReadActions {
    let blank:()->Void
    let edit:()->Void
    let original:(PersonalLayer,UIImage)->Void
    let zoom:()->Void
    let fit:()->Void
}

/// The cover is a bounded crop of the same logical paper, not a second
/// layout of its content. Only media intersecting the visible crop is loaded.
@MainActor
struct JournalStaticCanvas: View {
    let page: PersonalPage
    let board: PaperBoardGeometry
    let visibleHeight: CGFloat
    var images: [String: UIImage] = [:]
    // Synchronous export may supply a high-resolution crop per layer.
    var trimmedImages: [UUID: UIImage] = [:]
    var store: PersonalStore? = nil
    var previewPixelScale: CGFloat? = nil
    var revealPhase:JournalRevealPhase = .immediate
    var playBackground=false
    var rasterGrade=false
    var playForeground=false
    var playAuthoredEffects:Bool?=nil
    var playbackSurface:JournalPlaybackBudget.Surface = .coverPreview
    var sampleTime:Double?=nil
    var readActions:NotebookReadActions?=nil
    var readerResolution:JournalPreviewTier?=nil
    @Environment(\.displayScale) private var readerDisplayScale
    var preparationID:String?=nil
    var miniature = false
    @Environment(\.notebookPagerLayerContext) private var pagerContext
    @Environment(\.journalMotionLoad) private var inheritedMotionLoad
    @Environment(\.notebookPlaybackScope) private var notebookPlaybackScope
    @Environment(\.notebookArrivalPresentation) private var arrivalPhase
    @Environment(\.notebookReaderLayerContext) private var readerContext

    static func visibleItems(_ items: [PersonalLayer], board: PaperBoardGeometry, height: CGFloat) -> [PersonalLayer] {
        let visible = CGRect(x: 0, y: 0, width: board.size.width, height: height)
        return items.filter { item in
            let size = item.rotatedSize(item.logicalSize())
            let center = board.local(item.at)
            let bounds = CGRect(x: center.x - size.width * board.unit / 2,
                                y: center.y - size.height * board.unit / 2,
                                width: size.width * board.unit, height: size.height * board.unit)
            return bounds.intersects(visible)
        }
    }

    var body: some View {
        let visible=Self.visibleItems(page.items,board:board,height:visibleHeight)
        let ranks=page.revealRecipe?.ranks(in:page) ?? [:]
        let readerTiers=readerResolution.map{NotebookReaderImageBudget.tiers(visible,unit:board.unit,scale:readerDisplayScale,allowDetail:$0 == .detail)} ?? [:]
        let activeIDs:Set<UUID> = playForeground && !rasterGrade ? JournalPlaybackBudget.foregroundIDs(page,surface:playbackSurface,visibleIDs:Set(visible.map(\.id))) : []
        let activeEffects=visible.filter{(playAuthoredEffects ?? playForeground) && JournalPlaybackBudget.playsAuthoredEffect($0)}
        let prepare=preparationID != nil && pagerContext != nil && readActions == nil && !rasterGrade && sampleTime == nil && revealPhase == .immediate
        let runs=JournalPreparedLayerRun.partition(visible,enabled:prepare && page.revealRecipe == nil && page.studioDepthOrder == nil)
        let orderByID=Dictionary(visible.enumerated().map{($0.element.id,ranks[$0.element.id] ?? $0.offset)},uniquingKeysWith:{first,_ in first})
        ZStack(alignment: .topLeading) {
            if let actions=readActions {
                Color.clear.contentShape(Rectangle()).onTapGesture(perform:actions.blank)
                    .accessibilityLabel("Paper canvas")
                    .accessibilityIdentifier("fixed-paper-canvas")
                    .accessibilityAction(named:Text("Zoom in"),actions.zoom)
                    .accessibilityAction(named:Text("Fit all content"),actions.fit)
            } else {Color.clear}
            if prepare {
            ForEach(runs) {run in
                if run.prepared,let store,let preparationID,let pagerContext {
                    let requests=run.layers.filter(\.hasMedia).map {JournalRasterInput(key:$0.sticker,tier:previewTier($0))}
                    JournalPreparedRaster(store:store,identity:preparationID+"|run|"+run.id.uuidString,signature:.objects(run.layers),
                        size:CGSize(width:board.size.width,height:visibleHeight),inputs:requests,
                        canPrepare:{pagerContext.motion.canPrepare(index:pagerContext.index)},priority:{abs(CGFloat(pagerContext.index)-pagerContext.motion.sample.position)}) { loaded in
                        JournalFixedRunArtwork(layers:run.layers,board:board,height:visibleHeight,images:loaded)
                    } fallback: {
                        ZStack(alignment:.topLeading) {
                            ForEach(run.layers) {item in
                                liveItem(item,order:orderByID[item.id] ?? 0,active:activeIDs.contains(item.id),readerTier:readerTiers[item.id])
                            }
                        }.frame(width:board.size.width,height:visibleHeight)
                    }
                } else {
                    ForEach(run.layers) {item in
                        liveItem(item,order:orderByID[item.id] ?? 0,active:activeIDs.contains(item.id),readerTier:readerTiers[item.id])
                    }
                }
            }
            } else {
                ForEach(Array(visible.enumerated()),id:\.element.id) {index,item in
                    liveItem(item,order:ranks[item.id] ?? index,active:activeIDs.contains(item.id),readerTier:readerTiers[item.id])
                }
            }
        }
        .frame(width: board.size.width, height: visibleHeight)
        .background {
            if prepare,let store,let preparationID,let pagerContext,
               page.paperBackground?.movie == nil,page.studio == nil,
               page.paperBackground != nil || page.compositionPaper != nil {
                let inputs=page.paperBackground.map{[JournalRasterInput(key:$0.still,tier:.detail)]} ?? []
                JournalPreparedRaster(store:store,identity:preparationID+"|surface",signature:.surface(page),size:CGSize(width:board.size.width,height:visibleHeight),inputs:inputs,
                    canPrepare:{pagerContext.motion.canPrepare(index:pagerContext.index)},priority:{abs(CGFloat(pagerContext.index)-pagerContext.motion.sample.position)}) { loaded in
                    staticSurface(loaded:loaded,preview:true)
                } fallback: {staticSurface(loaded:images,preview:false)}
            } else {staticSurface(loaded:images,preview:false)}
        }
        .overlay {if let recipe=page.studio {StudioMarks(recipe:recipe,replay:nil,seconds:sampleTime)}}
        .environment(\.journalMotionLoad,max(inheritedMotionLoad,activeIDs.count + activeEffects.count + (playBackground && page.paperBackground?.movie != nil ? 1:0)))
        .clipped()
    }

    @ViewBuilder private func staticSurface(loaded:[String:UIImage],preview:Bool)->some View {
        if miniature, let store, let asset=page.paperBackground {
            JournalThumbnail(store:store,key:asset.still,tier:.small,showProgress:false) { image in
                PaperBackgroundSurface(asset:asset,store:nil,image:image,play:false,framing:page.backgroundFraming ?? .initial)
                    .journalMaterial(page.paperMaterial,unit:board.unit)
            }
        } else if let asset=page.paperBackground {
            PaperBackgroundSurface(asset:asset,store:preview ? nil:store,image:loaded[asset.still],play:preview ? false:playBackground,framing:page.backgroundFraming ?? .initial)
                .journalMaterial(page.paperMaterial,unit:board.unit)
        } else if let recipe=page.studio,page.paperColor==nil {
            StudioArtwork(recipe:recipe).journalMaterial(page.paperMaterial,unit:board.unit)
        } else if let style=page.compositionPaper {
            CompositionPaperSurface(style:style,board:board,visibleHeight:visibleHeight).journalMaterial(page.paperMaterial,unit:board.unit)
        }
    }

    @ViewBuilder private func depth(after item:PersonalLayer)->some View {
            if let source=page.studioDepthSource,let end=page.studioDepthOrder,page.items[end].id==item.id {
                let rank=page.revealRecipe?.ranks(in:page)[source.id] ?? 0
                StudioDepthPass(layer:source,board:board,store:store,image:images[source.sticker],
                    exportMask:images[StudioDepth.exportKey(source)],raster:rasterGrade)
                    .modifier(NotebookAuthoredLayerSample(recipe:page.revealRecipe,order:rank,enabled:true,sampleTime:sampleTime,defaultArrival:notebookPlaybackScope != nil,layer:source))
                    .allowsHitTesting(false)
            }
        }

    @ViewBuilder private func liveItem(_ item:PersonalLayer,order:Int,active:Bool,readerTier:JournalPreviewTier?=nil)->some View {
        if let cropped=trimmedImages[item.id] {
            positioned(item,image:cropped,alreadyTrimmed:true,order:order,active:active)
        } else if let original=images[item.sticker],item.hasMedia {
            positioned(item,image:original,order:order,active:active)
        } else if let store,item.hasMedia {
            if let readerResolution {
                JournalPaperMedia(store:store,key:item.sticker,tier:readerTier ?? readerResolution,boundedPreview:true) {image in
                    positioned(item,image:image,order:order,active:active)
                }
            } else {
                JournalThumbnail(store:store,key:item.sticker,tier:previewTier(item),showProgress:false,useMediumFallback:pagerContext != nil,
                    speculative:pagerContext?.visibleMediaPriority == false) {image in
                    positioned(item,image:image,order:order,active:active)
                }
            }
        } else {positioned(item,image:nil,order:order,active:active)}
        if page.studio?.noelID=="noel-09" {depth(after:item)}
    }

    private func previewTier(_ item: PersonalLayer) -> JournalPreviewTier {
        if miniature { return .small }
        guard let previewPixelScale else { return .medium }
        return NotebookDensity.usesSmallPreview(logicalSize: item.logicalSize(), boardUnit: board.unit,
                                               displayScale: previewPixelScale) ? .small : .medium
    }

    private func positioned(_ item:PersonalLayer,image:UIImage?,alreadyTrimmed:Bool=false,order:Int=0,active:Bool=false) -> AnyView {
        let aspect = image.map { Double($0.size.width / max(1, $0.size.height)) } ?? 1
        let size = item.logicalSize(aspect: aspect)
        var rendered=item
        if alreadyTrimmed { rendered.templateStickerTrim=nil }
        let retain=notebookPlaybackScope != nil && !rasterGrade && JournalPlaybackBudget.playsInReader(item)
        let movie=(active || retain) ? item.photoMovie.flatMap{store?.paperMovieURL($0)} : nil
        let art=PaperObjectArt(layer: rendered,image:image,unit:board.unit,rasterGrade:rasterGrade,motionURL:movie,
                              dynamicStore:(active || retain) ? store:nil,playDecoration:(playAuthoredEffects ?? playForeground) && item.motionPaused != true,
                              decorationSampleTime:sampleTime,playMedia:active)
        let stamp=CGSize(width:size.width*board.unit,height:size.height*board.unit)
        return AnyView(presentedArtwork(art,item:item,image:image,stamp:stamp,alreadyTrimmed:alreadyTrimmed,order:order)
            .environment(\.notebookPlaybackScope,notebookPlaybackScope?.layer(item.id))
            .position(board.local(item.at)))
    }

    private func livePresentation<Artwork:View>(_ art:Artwork,item:PersonalLayer,stamp:CGSize,order:Int)->some View {
        art.frame(width:stamp.width,height:stamp.height,alignment:.top)
            .journalReveal(item.isDecoration ? .immediate:revealPhase,style:.paper,order:order,recipe:page.revealRecipe)
            .modifier(NotebookAuthoredLayerSample(recipe:page.revealRecipe,order:order,enabled:sampleTime != nil ? !item.isEmptyPhotoFrame:NotebookArrivalPolicy.eligible(item,authored:page.revealRecipe),sampleTime:sampleTime,defaultArrival:notebookPlaybackScope != nil,layer:item))
            .journalRotatedArtwork(size:stamp,angle:item.angle)
            .modifier(NotebookReaderLayerInertia(layer:item,order:order))
    }

    /// Preserve the exact original artwork, alpha, edge overflow, z-order and
    /// geometry. A warm ordinary texture gets direct native layer transforms.
    /// Complex/filter/mask/media cases retain their existing renderer.
    @ViewBuilder private func presentedArtwork(_ art:PaperObjectArt,item:PersonalLayer,image:UIImage?,stamp:CGSize,alreadyTrimmed:Bool,order:Int)->some View {
        if let image,let driver=readerContext?.layerDriver ?? pagerContext?.motion.layerDriver,
           notebookPlaybackScope != nil,!rasterGrade,!alreadyTrimmed,sampleTime==nil,revealPhase == .immediate,
           page.pageGrade==nil,page.revealRecipe?.coastalWipe != true,
           let style=NotebookCutoutStyle(item:item,image:image,stamp:stamp) {
            let envelope=JournalArtworkRotationGeometry.envelope(stamp,angle:item.angle)
            let track:NotebookArrivalTrack?=NotebookArrivalPolicy.eligible(item,authored:page.revealRecipe)
                ? NotebookArrivalTrack(recipe:page.revealRecipe,layer:item,order:order):nil
            AnyView(NotebookPreparedTexture(image:image,stamp:stamp,margin:0,angle:item.angle,
                driver:driver,index:pagerContext?.index ?? 0,
                weight:NotebookStickerMotion.zero.weight(item,order:order),order:order,
                reduced:pagerContext?.reduced ?? false,phase:arrivalPhase,track:track,cutout:style)
                .frame(width:max(1,envelope.width),height:max(1,envelope.height))
                .allowsHitTesting(false).accessibilityHidden(true))
        } else if let store,let preparationID,let pagerContext,readActions==nil,!rasterGrade,!alreadyTrimmed,sampleTime==nil,revealPhase == .immediate,
           JournalPreparedLayerRun.artworkEligible(item),
           (!item.hasMedia || image != nil),item.outlinePattern==nil,
           stamp.width>0,stamp.height>0,stamp.width.isFinite,stamp.height.isFinite,
           page.pageGrade==nil,page.revealRecipe?.coastalWipe != true {
            let margin:CGFloat=24
            let extent=CGSize(width:stamp.width+2*margin,height:stamp.height+2*margin)
            let envelope=JournalArtworkRotationGeometry.envelope(stamp,angle:item.angle)
            let track:NotebookArrivalTrack? = notebookPlaybackScope != nil && NotebookArrivalPolicy.eligible(item,authored:page.revealRecipe)
                ? NotebookArrivalTrack(recipe:page.revealRecipe,layer:item,order:order):nil
            let identity=preparationID+"|object|"+item.id.uuidString+"|"+String(image?.cgImage?.width ?? 0)+"|"+String(image?.cgImage?.height ?? 0)
            JournalPreparedRaster(store:store,identity:identity,signature:.objects([item]),size:extent,inputs:[],
                canPrepare:{pagerContext.motion.canPrepare(index:pagerContext.index)},
                priority:{abs(CGFloat(pagerContext.index)-pagerContext.motion.sample.position)},
                cachedArtwork:{texture in
                    AnyView(NotebookPreparedTexture(image:texture,stamp:stamp,margin:margin,angle:item.angle,
                        driver:pagerContext.motion.layerDriver,index:pagerContext.index,
                        weight:NotebookStickerMotion.zero.weight(item,order:order),order:order,reduced:pagerContext.reduced,
                        phase:arrivalPhase,track:track)
                        .frame(width:max(1,envelope.width),height:max(1,envelope.height))
                        .allowsHitTesting(false).accessibilityHidden(true))
                }) { _ in
                art.frame(width:stamp.width,height:stamp.height,alignment:.top).padding(margin)
            } fallback: {
                livePresentation(art.frame(width:stamp.width,height:stamp.height,alignment:.top).padding(margin)
                    .frame(width:stamp.width,height:stamp.height,alignment:.center),
                    item:item,stamp:stamp,order:order)
            }
        } else if let store,let preparationID,let pagerContext,readActions==nil,!rasterGrade,!alreadyTrimmed,sampleTime==nil,revealPhase == .immediate,
                  JournalPreparedLayerRun.artworkEligible(item),(item.isPhoto || item.isSticker),let image,item.outlinePattern==nil,
                  item.displayShadow || item.material?.active==true || item.isPhoto || item.displayEdge != .original {
            // Wipes and page-wide grading use the existing SwiftUI texture
            // path so their masks and color effects remain exact.
            let margin:CGFloat=24
            let extent=CGSize(width:stamp.width+2*margin,height:stamp.height+2*margin)
            let raster=JournalPreparedRaster(store:store,identity:preparationID+"|object|"+item.id.uuidString+"|"+String(image.cgImage?.width ?? 0)+"|"+String(image.cgImage?.height ?? 0),
                signature:.objects([item]),size:extent,inputs:[],canPrepare:{pagerContext.motion.canPrepare(index:pagerContext.index)},
                priority:{abs(CGFloat(pagerContext.index)-pagerContext.motion.sample.position)}) { _ in
                art.frame(width:stamp.width,height:stamp.height,alignment:.top).padding(margin)
            } fallback: {
                art.frame(width:stamp.width,height:stamp.height,alignment:.top).padding(margin)
            }
            livePresentation(raster.frame(width:stamp.width,height:stamp.height,alignment:.center),item:item,stamp:stamp,order:order)
        } else {livePresentation(readerArtwork(art,item:item,image:image),item:item,stamp:stamp,order:order)}
    }

    @ViewBuilder private func readerArtwork<Art:View>(_ art:Art,item:PersonalLayer,image:UIImage?)->some View {
        if let actions=readActions {
            if item.isPhoto,let image {
                Button(action:actions.edit) {art}.buttonStyle(.plain)
                    .accessibilityLabel("Edit journal photo")
                    .accessibilityIdentifier("notebook-reader-photo-"+item.id.uuidString)
                    .contextMenu {Button("View original photo"){actions.original(item,image)}}
                    .accessibilityAction(named:Text("View original photo")){actions.original(item,image)}
            } else {art.allowsHitTesting(false)}
        } else {art}
    }
}

/// Shared read-only surface for both current and adjacent fixed pages.
/// The scroll/zoom host remains the gesture owner; editing is a separate route.
@MainActor
struct NotebookReadPaper:View {
    let page:PersonalPage
    let board:PaperBoardGeometry
    let theme:PaperTheme
    let store:PersonalStore
    let play:Bool
    var actions:NotebookReadActions?=nil
    var detail=false
    var body:some View {
        AnyView(JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,store:store,
            playBackground:play,playForeground:play,playAuthoredEffects:play,
            playbackSurface:.readingPage,readActions:actions,readerResolution:detail ? .detail:.medium))
            .background {
                if page.compositionPaper == nil {
                    Group {if let color=page.paperColor {color.color} else {PersonalPaper(theme:theme,finish:page.finish)}}
                        .journalMaterial(page.basePaperMaterial,unit:board.unit)
                }
            }
            .journalGrade(page.pageGrade)
            .clipShape(RoundedRectangle(cornerRadius:page.paperRatio == nil ? 0:HomeVisualGeometry.paperRadius(width:board.size.width,reading:1),style:.continuous))
            .overlay {if page.paperRatio != nil {
                RoundedRectangle(cornerRadius:HomeVisualGeometry.paperRadius(width:board.size.width,reading:1),style:.continuous)
                    .strokeBorder(Color.white.opacity(0.42),lineWidth:0.7).allowsHitTesting(false).accessibilityHidden(true)
            }}
    }
}

@MainActor
struct JournalCoverPreview: View {
    let day: String
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    var overview = false
    var fullPage = false
    var revealPhase:JournalRevealPhase = .immediate
    var playBackground=false
    var playbackSurface:JournalPlaybackBudget.Surface = .coverPreview
    @Environment(\.displayScale) private var displayScale
    @Environment(\.notebookPagePlayback) private var notebookPagePlayback
    @Environment(\.notebookArrivalEligible) private var arrivalEligible
    @Environment(\.notebookPagerLayerContext) private var pagerContext
    var playForeground:Bool?=nil
    var playAuthoredEffects:Bool?=nil
    var miniature = false

    private var foreground:Bool {notebookPagePlayback?.media ?? playForeground ?? playBackground}
    private var effects:Bool {notebookPagePlayback?.effects ?? playAuthoredEffects ?? foreground}
    private var backgroundMotion:Bool {notebookPagePlayback?.media ?? playBackground}
    private func basePaper(_ board:PaperBoardGeometry)->some View {
        Group {if let color=page.paperColor {color.color} else {PersonalPaper(theme:theme,finish:page.finish)}}
            .journalMaterial(page.basePaperMaterial,unit:board.unit)
    }

    var body: some View {
        GeometryReader { geometry in
            if page.paperRatio != nil || fullPage {
                let extent=page.boardExtent()
                let unit=max(0.0001,min(geometry.size.width/max(1,extent.width),geometry.size.height/max(1,extent.height)))
                let board=PaperBoardGeometry(extent:extent,unit:unit)
                JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,store:store,previewPixelScale:displayScale,revealPhase:revealPhase,playBackground:backgroundMotion,playForeground:foreground,playAuthoredEffects:effects,playbackSurface:playbackSurface,preparationID:pagerContext != nil ? day:nil,miniature:miniature)
                    .background {
                        if let pagerContext,page.basePaperMaterial?.active == true {
                            JournalPreparedRaster(store:store,identity:day+"|base|"+theme.rawValue,signature:.surface(page),size:board.size,inputs:[],canPrepare:{pagerContext.motion.canPrepare(index:pagerContext.index)},priority:{abs(CGFloat(pagerContext.index)-pagerContext.motion.sample.position)}) { _ in
                                basePaper(board)
                            } fallback: {basePaper(board)}
                        } else {basePaper(board)}
                    }
                    .journalGrade(page.pageGrade)
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.center)
            } else {
            let scale = geometry.size.width / 390
            let visibleHeight = geometry.size.height / max(0.01, scale)
            let available = CGSize(width: 340, height: max(1, visibleHeight - (overview ? 40 : 80)))
            let board = overview || fullPage ? JournalBrowseContent.coverBoard(page, available: available) : JournalBrowseContent.coverPreviewBoard(page, available: available)
            VStack(alignment: .leading, spacing: 12) {
                JournalStaticCanvas(page: page, board: board, visibleHeight: board.size.height,
                                    store:store,previewPixelScale:overview ? scale * displayScale:nil,revealPhase:revealPhase,playBackground:backgroundMotion,playForeground:foreground,playAuthoredEffects:effects,playbackSurface:playbackSurface)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer(minLength: 8)
                if !overview {
                    Text(store.notebook.pageNames?[day] ?? PersonalDay.date(day)?.formatted(.dateTime.month(.abbreviated).day().year().locale(MomentL10n.locale)) ?? store.pageLabel(day))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 25).padding(.top, 20).padding(.bottom, 20)
            .frame(width: 390, height: visibleHeight, alignment: .topLeading)
            .background {
                Group {
                    if let color=page.paperColor {color.color}
                    else if page.compositionPaper != nil || page.finish == .fine { Color.white }
                    else { PersonalPaper(theme: theme, finish: page.finish) }
                }.journalMaterial(page.basePaperMaterial,unit:board.unit)
            }
            .journalGrade(page.pageGrade)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .clipped()
            }
        }
        .modifier(NotebookAuthoredArrival(recipe:page.revealRecipe,itemCount:page.items.count,enabled:effects && fullPage && arrivalEligible))
        .accessibilityHidden(true)
    }
}


/// Separate immutable paper content from the frequently changing pager
/// window and button closures. Environment and local playback updates still
/// reach descendants; only identical document inputs can skip reconstruction.
@MainActor
struct NotebookPagerPaper:View,Equatable {
    let day:String
    let page:PersonalPage
    let theme:PaperTheme
    let store:PersonalStore
    let revision:UInt64
    let mediaEpoch:UInt64
    nonisolated static func ==(lhs:Self,rhs:Self)->Bool {
        lhs.day==rhs.day && lhs.theme==rhs.theme && lhs.store===rhs.store &&
        lhs.revision==rhs.revision && lhs.mediaEpoch==rhs.mediaEpoch && lhs.page==rhs.page
    }
    var body:some View {
        JournalCoverPreview(day:day,page:page,theme:theme,store:store,
            fullPage:true,revealPhase:.immediate,playBackground:false,playbackSurface:.notebookPager)
    }
}

/// A tiny, preblurred still for the immersive rail. Immutable media digests
/// share the same bounded cache; no full-resolution image, video or blur
/// filter is evaluated during a scroll sample.
@MainActor
private final class NotebookAmbientRaster {
    static let shared=NotebookAmbientRaster()
    private let cache=NSCache<NSString,UIImage>()
    private let worker=NotebookAmbientWorker()
    private init(){cache.countLimit=48;cache.totalCostLimit=512*1024}
    func cached(_ key:String)->UIImage? {cache.object(forKey:key as NSString)}
    func image(_ source:UIImage,key:String) async ->UIImage? {
        if let cached=cached(key) {return cached}
        // The ImageIO loader already normalized orientation at decode.
        guard source.imageOrientation == .up,let cg=source.cgImage,
              let output=await worker.render(cg),!Task.isCancelled else{return nil}
        let result=UIImage(cgImage:output)
        cache.setObject(result,forKey:key as NSString,cost:output.bytesPerRow*output.height)
        return result
    }
}

private actor NotebookAmbientWorker {
    private lazy var context=CIContext(options:[.useSoftwareRenderer:true])
    func render(_ source:CGImage)->CGImage? {
        guard !Task.isCancelled,source.width>0,source.height>0 else{return nil}
        let span=JournalTrace.begin("NotebookAmbientWorker")
        defer {JournalTrace.end(span)}
        let scale=CGFloat(48)/CGFloat(max(source.width,source.height))
        let input=CIImage(cgImage:source).transformed(by:CGAffineTransform(scaleX:scale,y:scale))
        let bounds=input.extent.integral
        let blurred=input.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:[kCIInputRadiusKey:10.0]).cropped(to:bounds)
        return context.createCGImage(blurred,from:bounds)
    }
}

@MainActor
struct NotebookImmersiveBackdrop:View {
    let page:PersonalPage
    let theme:PaperTheme
    let store:PersonalStore
    let viewport:CGSize
    @State private var loaded:UIImage?
    @State private var loadedKey:String?
    @Environment(\.accessibilityReduceTransparency) private var reduced
    private var mediaKey:String? {
        // Use only media already visible on this paper; never expose an
        // untrimmed sticker's original photo or hidden/off-paper objects.
        if let background=page.paperBackground {return background.still}
        let bounds=page.boardExtent()
        return page.items.first(where:{item in
            guard item.isPhoto,item.hasMedia,item.displayOpacity>0.04 else{return false}
            return PaperBoardGeometry.occupied([item]).intersects(bounds)
        })?.sticker
    }
    private var paperTone:Color {page.paperColor?.color ?? theme.tint}
    var body:some View {
        let key=mediaKey
        ZStack {
            paperTone
            LinearGradient(colors:[paperTone,theme.ink.opacity(0.32)],startPoint:.top,endPoint:.bottom)
            if !reduced,let key,let image=NotebookAmbientRaster.shared.cached(key) ?? (loadedKey==key ? loaded:nil) {
                Image(uiImage:image).resizable().interpolation(.high).scaledToFill()
                    .frame(width:viewport.width,height:viewport.height)
                    .clipped().opacity(0.84)
            }
            LinearGradient(stops:[
                .init(color:.black.opacity(0.60),location:0),.init(color:.black.opacity(0.50),location:0.10),
                .init(color:.clear,location:0.27),.init(color:.clear,location:0.73),
                .init(color:.black.opacity(0.38),location:1)
            ],startPoint:.top,endPoint:.bottom)
        }
        .frame(width:viewport.width,height:viewport.height)
        .clipped()
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id:reduced ? nil:key) {
            loaded=nil;loadedKey=nil
            guard !reduced,let key else{return}
            if let cached=NotebookAmbientRaster.shared.cached(key) {loaded=cached;loadedKey=key;return}
            let image:UIImage
            if let warm=store.cachedThumbnail(key,tier:.small) ?? store.cachedThumbnail(key,tier:.medium) {
                image=warm
            } else {
                guard let fetched=await store.thumbnail(key,tier:.small) else{return}
                image=fetched
            }
            guard !Task.isCancelled else{return}
            guard let result=await NotebookAmbientRaster.shared.image(image,key:key),!Task.isCancelled else{return}
            loaded=result;loadedKey=key
        }
    }
}

/// Keep the paper's own measured frame/interaction inside a full-width
/// screen slot. Ambient pixels travel with the corresponding page, never
/// jump on a change of the selected ID.
struct NotebookImmersivePageSurface:ViewModifier {
    let presentation:NotebookBrowsePresentation
    let viewport:CGSize
    let page:PersonalPage
    let theme:PaperTheme
    let store:PersonalStore
    @ViewBuilder func body(content:Content)->some View {
        if presentation == .fullScreen {
            content.frame(width:viewport.width,height:viewport.height)
                .background {
                    NotebookImmersiveBackdrop(page:page,theme:theme,store:store,viewport:viewport)
                }
        } else {content}
    }
}

/// Flight documents are frozen at admission. Reuse the same paper subtree
/// while its transform changes, instead of diffing every layer on each tick.
/// Playback environment and asset-local state remain independently live.
@MainActor
struct NotebookFlightPaper: View, Equatable {
    let flightID: UUID
    let day: String
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    let mediaEpoch: UInt64
    var playMedia = true
    var playEffects = true

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.flightID == rhs.flightID && lhs.day == rhs.day &&
        lhs.theme == rhs.theme && lhs.store === rhs.store &&
        lhs.mediaEpoch == rhs.mediaEpoch && lhs.playMedia == rhs.playMedia &&
        lhs.playEffects == rhs.playEffects
    }

    var body: some View {
        JournalCoverPreview(day:day,page:page,theme:theme,store:store,fullPage:true,
            playBackground:playMedia,playbackSurface:.notebookPager,
            playForeground:playMedia,playAuthoredEffects:playEffects)
    }
}

/// A single inert moving sheet for ordinary cover navigation. The actual
/// destination canvas is already at its final geometry: capture and editing
/// never inherit this animation's coordinate transform.
@MainActor
struct JournalCoverFlight: View, Animatable {
    let day: String
    let page: PersonalPage
    let theme: PaperTheme
    let store: PersonalStore
    let source: CGRect
    let destination: CGRect
    var flightID: UUID? = nil
    // Only the value-semantic animation scalar is nonisolated.
    // Reading the store and constructing the view remain on the main actor.
    nonisolated var progress: CGFloat
    var sourcePresentation:NotebookBrowsePresentation = .cards
    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }
    var body: some View {
        let q=min(1,max(0,progress))
        let rect = JournalMotion.coverFrame(source: source, destination: destination, progress: q)
            .offsetBy(dx:0,dy:0)
        // Keep the paper layout/asset tier stable during the shared-element flight.
        let base=CGSize(width:max(1,destination.width),height:max(1,destination.height))
        let sx=rect.width/base.width,sy=rect.height/base.height
        let sourceRadius=sourcePresentation == .fullScreen ? 0:HomeVisualGeometry.paperRadius(width:source.width)
        let destinationRadius:CGFloat=page.paperRatio == nil ? 0:HomeVisualGeometry.paperRadius(width:destination.width,reading:1)
        let radius: CGFloat = (sourceRadius*(1-q)+destinationRadius*q)/max(0.01,min(sx,sy))
        Group {
            if let flightID {
                NotebookFlightPaper(flightID:flightID,day:day,page:page,theme:theme,store:store,
                    mediaEpoch:store.previewCacheEpoch).equatable()
            } else {
                JournalCoverPreview(day:day,page:page,theme:theme,store:store,fullPage:true,
                    playBackground:true,playbackSurface:.notebookPager)
            }
        }
            .frame(width:base.width,height:base.height)

            .modifier(NotebookPaperEdge(radius:radius,depth:1-q))
            .scaleEffect(x:sx,y:sy)
            .position(x:destination.midX,y:destination.midY)
            .offset(x:rect.midX-destination.midX,y:rect.midY-destination.midY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}


/// Settings and paper selection are read-only samples of actual notebook
/// content, using the chosen paper surface rather than inventing a journal.
@MainActor
struct JournalPaperSample: View {
    let day: String?
    let page: PersonalPage
    let theme: PaperTheme
    let finish: PaperFinish
    let store: PersonalStore
    var color:JournalRGB?=nil

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 160
            let media = JournalBrowseContent.timelineMedia(page)
            let note = page.allText.trimmingCharacters(in: .whitespacesAndNewlines)
            HStack(spacing: compact ? 4 : 12) {
                VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                    if let day {
                        Text(store.pageLabel(day))
                            .font(.system(size: compact ? 9 : 15, weight: .semibold))
                            .lineLimit(1)
                    } else {
                        Text("Aa").font(.system(size: compact ? 19 : 28, weight: .medium))
                    }
                    if !note.isEmpty {
                        Text(note).font(.system(size: compact ? 8 : 12))
                            .lineLimit(compact ? 2 : 3)
                    }
                    Capsule().fill(theme.tint)
                        .frame(width: compact ? 18 : 28, height: compact ? 4 : 6)
                }
                .foregroundStyle(theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !media.isEmpty {
                    JournalMomentArt(page: page, theme: theme, store: store)
                        .frame(width: geometry.size.width * (compact ? 0.45 : 0.44),
                               height: geometry.size.height * 0.70)
                }
            }
            .padding(compact ? 8 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            if let color {color.color.journalMaterial(CreationPaperAppearance.material(for:finish),unit:0.8)}
            else {PersonalPaper(theme:theme,finish:finish)}
        }
        .accessibilityHidden(true)
    }
}
