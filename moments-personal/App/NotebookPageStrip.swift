import SwiftUI

/// Only the small window is rebuilt at page boundaries. Each moving wrapper
/// observes the same display-link sample as the full-size paper above it.
@MainActor
struct NotebookPageStrip: View {
    let motion: NotebookPagerMotion
    let keys: [String]
    let store: PersonalStore
    let theme: PaperTheme
    let current: String?
    let deferPreviews: Bool
    let select: (String) -> Void
    @GestureState private var touching = false
    @State private var horizontal: Bool?
    @State private var prepared = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        GeometryReader { geo in
            let width = min(geo.size.width, 340)
            // Reserve space throughout the flight without decoding a second
            // set of papers while the actual cover is being opened. Retain
            // the existing thumbnails when a closing drag is interrupted.
            Group {
                if prepared {
                    NotebookStripWindow(window: motion.window, motion: motion, keys: keys,
                                        store: store, theme: theme, revision: store.contentRevision)
                        .transition(.opacity)
                } else { Color.clear }
            }
                .frame(width: width, height: geo.size.height)
                .mask(LinearGradient(stops: [
                    .init(color:.clear,location:0),.init(color:.white,location:0.15),
                    .init(color:.white,location:0.85),.init(color:.clear,location:1)
                ],startPoint:.leading,endPoint:.trailing))
                .contentShape(Rectangle())
                .gesture(scrub(width:width))
                .frame(maxWidth:.infinity)
        }
        .onChange(of:deferPreviews,initial:true) { _, deferred in
            if !deferred && !prepared {
                withAnimation(reduced ? nil : .easeOut(duration:0.14)) { prepared=true }
            }
        }
        .onChange(of: touching) { _, active in
            if !active {
                // onEnded is skipped on system cancellation or a lost touch.
                Task { @MainActor in
                    await Task.yield()
                    guard !touching else {return}
                    horizontal = nil
                    motion.cancelStrip()
                }
            }
        }
        .onDisappear { motion.cancelStrip() }
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(Text(studioText("页码", "Page")))
        .accessibilityValue("\((current.flatMap { keys.firstIndex(of:$0) } ?? 0)+1) / \(keys.count)")
        .accessibilityIdentifier("notebook-page-strip")
        .accessibilityAdjustableAction { direction in
            guard let current, let i=keys.firstIndex(of:current) else { return }
            let next = i + (direction == .increment ? 1 : -1)
            if keys.indices.contains(next) { select(keys[next]) }
        }
    }

    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance:0)
            .updating($touching) { _, active, _ in active = true }
            .onChanged { value in
                let v=value.translation
                if horizontal == nil, max(abs(v.width),abs(v.height)) > 5 {
                    horizontal = abs(v.width) > abs(v.height)
                    if horizontal == true { motion.beginStrip() }
                }
                guard horizontal == true else { return }
                motion.moveStrip(v.width,count:keys.count)
            }
            .onEnded { value in
                defer { horizontal = nil }
                guard horizontal != false, !keys.isEmpty else { motion.cancelStrip(); return }
                let target: CGFloat
                if let start=motion.stripStart {
                    target=NotebookStripGeometry.position(from:start,translation:value.translation.width,count:keys.count)
                    motion.endStrip()
                } else {
                    target=NotebookStripGeometry.position(from:motion.sample.position,
                        translation:width/2-value.location.x,count:keys.count)
                }
                let key=keys[Int(target.rounded())]
                withAnimation(reduced ? nil : .easeOut(duration:0.22)) { select(key) }
            }
    }
}

private struct NotebookStripWindow: View {
    @ObservedObject var window: NotebookPagerWindow
    let motion: NotebookPagerMotion
    let keys: [String]
    let store: PersonalStore
    let theme: PaperTheme
    let revision: UInt64
    var body: some View {
        let range=NotebookStripGeometry.range(around:window.position,count:keys.count)
        ZStack {
            ForEach(Array(range.map { (index:$0,key:keys[$0]) }),id:\.key) { item in
                NotebookStripArtwork(key:item.key,store:store,theme:theme,revision:revision,epoch:store.previewCacheEpoch,motion:motion,index:item.index)
                    .equatable()
                    .modifier(NotebookStripPose(motion:motion,index:item.index))
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
        .overlay { Color.clear.contentShape(Rectangle()) }
    }
}

private struct NotebookStripPose: ViewModifier {
    @ObservedObject var motion: NotebookPagerMotion
    let index: Int
    func body(content: Content) -> some View {
        let d=CGFloat(index)-motion.sample.position
        let focus=1-HomeVisualGeometry.phase(abs(d),from:0,to:1)
        content
            .overlay {
                RoundedRectangle(cornerRadius:5,style:.continuous)
                    .strokeBorder(Color.white.opacity(Double(focus)),lineWidth:1.5)
            }
            .scaleEffect(0.74 + 0.26*focus)
            .opacity(0.63 + 0.37*Double(focus))
            .offset(x:d*NotebookStripGeometry.pitch + min(1,max(-1,d))*5)
    }
}

private struct NotebookStripArtwork: View, Equatable {
    let key: String
    let store: PersonalStore
    let theme: PaperTheme
    let revision: UInt64
    let epoch:UInt64
    let motion:NotebookPagerMotion
    let index:Int
    nonisolated static func == (lhs:Self,rhs:Self) -> Bool {
        lhs.key == rhs.key && lhs.store === rhs.store && lhs.theme == rhs.theme && lhs.revision == rhs.revision &&
        lhs.epoch==rhs.epoch && lhs.motion===rhs.motion && lhs.index==rhs.index
    }

    var body: some View {
        let page=store.displayPage(key)
        let extent=page.boardExtent()
        let unit=min(29/max(1,extent.width),38/max(1,extent.height))
        let board=PaperBoardGeometry(extent:extent,unit:unit)
        let visible=JournalStaticCanvas.visibleItems(page.items,board:board,height:board.size.height)
        let assets=(page.paperBackground.map{[$0.still]} ?? []) + visible.filter(\.hasMedia).map(\.sticker)
        // A strip slot has ONE raster. No live canvas or per-object tasks
        // compete with the cover, and only idle slots request small media.
        JournalPreparedRaster(store:store,identity:key+"|strip|"+theme.rawValue,signature:.surface(page),
            size:board.size,inputs:assets.map{JournalRasterInput(key:$0,tier:.small)},
            canPrepare:{motion.canPrepare(index:index,strip:true)},
            priority:{0.2+abs(CGFloat(index)-motion.sample.position)*0.1},
            prepareInputs:{loaded in
                // Preflight common alpha masks off the main actor, so the
                // exact static drawing below can reuse the finished edges.
                for item in visible where item.isSticker {
                    guard !Task.isCancelled else{return}
                    guard let image=loaded[item.sticker] else{continue}
                    let logical=item.logicalSize(aspect:image.size.width/max(1,image.size.height))
                    let stamp=CGSize(width:logical.width*unit,height:logical.height*unit)
                    guard let style=NotebookCutoutStyle(item:item,image:image,stamp:stamp),style.edge>0 else{continue}
                    _=await StickerContourCache.shared.preview(.init(image:image,size:stamp,
                        fitted:style.rect,radius:style.edge,path:false))
                }
            }) { loaded in
                JournalStaticCanvas(page:page,board:board,visibleHeight:board.size.height,images:loaded)
                    .background {
                        Group {
                            if let color=page.paperColor {color.color}
                            else {PersonalPaper(theme:theme,finish:page.finish)}
                        }.journalMaterial(page.basePaperMaterial,unit:unit)
                    }
                    .journalGrade(page.pageGrade)
            } fallback: {
                (page.paperColor?.color ?? theme.tint)
                    .frame(width:board.size.width,height:board.size.height)
            }
            .frame(width:29,height:38)
            .background(Color.white.opacity(0.09))
            .clipShape(RoundedRectangle(cornerRadius:5,style:.continuous))
            .accessibilityHidden(true)
    }
}
