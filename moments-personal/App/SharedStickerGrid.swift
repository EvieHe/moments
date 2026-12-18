import SwiftUI
import UIKit

private struct SharedStickerFrames:PreferenceKey {
    static var defaultValue:[String:CGRect] {[:]}
    static func reduce(value:inout [String:CGRect],nextValue:()->[String:CGRect]) {
        value.merge(nextValue(),uniquingKeysWith:{_,new in new})
    }
}

private struct SharedStickerFocus:Equatable {
    let key:String
    let density:Int
    let focal:CGFloat
    let fraction:CGFloat
}

/// The same physical-touch, virtual density and anchor-restoration pipeline
/// serves daily-record UUIDs and collection asset digests. Business actions
/// remain in the adapters; the grid never interprets either identifier.
@MainActor
struct SharedStickerGrid<Tile:View,Morph:View,Sweep:View>:View {
    let keys:[String]
    let scope:String
    @Binding var columns:Int
    @Binding var anchor:String?
    @Binding var settling:Bool
    let gate:InteractionTouchGate
    var enabled=true
    var captionHeight:CGFloat=0
    var landingKey:String?=nil
    var bottomContentMargin:CGFloat=0
    var edgeFade=false
    // Library tiles are square, including the import button. Daily tiles
    // may have captions; keep their measured-frame path unchanged.
    var uniformTiles=false
    let cancelSweep:()->Void
    var touchBegan:()->Void={}
    var pinchBegan:()->Void={}
    @ViewBuilder let tile:(String,Int)->Tile
    @ViewBuilder let morphTile:(String,CGRect)->Morph
    @ViewBuilder let sweep:()->Sweep

    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    @StateObject private var feedback=DensityMorphFeedback()
    @State private var frames=JournalGridFrames()
    @State private var scroll=DensityScrollPosition()
    @State private var focus:SharedStickerFocus?
    @State private var token=UUID()
    @State private var morphing=false
    private var density:Int {StickerCollectionDensity.clamp(columns)}
    private var gridFrameKey:String {"__moments_uniform_grid_frame__"}
    private func focalFrames(viewport:CGSize)->[String:CGRect] {
        guard uniformTiles else{return frames.values}
        guard let grid=frames.values[gridFrameKey] else{return [:]}
        return StickerGridMetrics.visibleFrames(keys:keys,columns:density,grid:grid,viewport:viewport)
    }
    private func focusFrame(_ key:String)->CGRect? {
        guard uniformTiles else{return frames.values[key]}
        guard let grid=frames.values[gridFrameKey],let index=keys.firstIndex(of:key) else{return nil}
        return StickerGridMetrics.uniformFrame(index:index,columns:density,grid:grid)
    }

    var body:some View {
        GeometryReader {geo in
            ScrollViewReader {proxy in
                ScrollView {
                    LazyVGrid(columns:StickerGridMetrics.columns(density),spacing:StickerGridMetrics.rowGap) {
                        ForEach(keys,id:\.self) {key in
                            tile(key,density)
                                .id(key)
                                .background {
                                    if !uniformTiles {
                                        GeometryReader {frame in
                                            Color.clear.preference(key:SharedStickerFrames.self,value:[key:frame.frame(in:.named("sharedStickerViewport"))])
                                        }.allowsHitTesting(false)
                                    }
                                }
                        }
                    }.scrollTargetLayout()
                        .background {
                            if uniformTiles {
                                // One measurement for the regular grid, not
                                // a preference dictionary per visible cell.
                                GeometryReader {frame in
                                    Color.clear.preference(key:SharedStickerFrames.self,value:[gridFrameKey:frame.frame(in:.named("sharedStickerViewport"))])
                                }.allowsHitTesting(false)
                            }
                        }
                        .padding(.horizontal,StickerGridMetrics.inset).padding(.vertical,13)
                        .background {
                            CaptureScrollProbe(tracksLayout:true){scroll.connect($0)}
                            sweep()
                        }
                }
                .contentMargins(.bottom,bottomContentMargin,for:.scrollContent)
                .modifier(HomeScrollEdgeFade(enabled:edgeFade))
                .coordinateSpace(name:StickerSweepFrame.space)
                .coordinateSpace(name:"sharedStickerViewport")
                .scrollPosition(id:$anchor)
                .onPreferenceChange(SharedStickerFrames.self){frames.values=$0}
                .scrollDisabled(settling)
                .opacity(morphing ? 0:1)
                .accessibilityHidden(morphing)
                .overlay {
                    if morphing {
                        DensityMorphOverlay(feedback:feedback){key,frame,_ in morphTile(key,frame)}
                    }
                }
                .background {
                    InteractionTouchProbe(gate:gate,enabled:enabled,first:touchBegan,begin:{point in
                        cancelSweep()
                        pinchBegan()
                        token=UUID();focus=nil;settling=true
                        if let session=DensityMorphSession(kind:.stickers,keys:keys,viewport:geo.size,start:density,
                            frames:focalFrames(viewport:geo.size),point:point,stickerCaptionHeight:captionHeight,
                            bottomContentMargin:bottomContentMargin) {
                            feedback.begin(session);morphing=true
                        }
                    },changed:{scale,_ in
                        if morphing {feedback.update(scale,translation:.zero)}
                    },ended:{scale,_,cancelled in
                        let id=UUID();token=id
                        if let session=feedback.snapshot?.session,morphing {
                            let next=cancelled ? session.start:session.snapped(scale)
                            withAnimation(reduced ? nil:.easeOut(duration:0.14)) {feedback.settle(next,translation:.zero)}
                            var tx=Transaction(animation:nil);tx.disablesAnimations=true
                            withTransaction(tx){columns=next}
                            focus=SharedStickerFocus(key:session.key,density:next,focal:session.focal.y,fraction:session.fraction.y)
                            if next != session.start {UISelectionFeedbackGenerator().selectionChanged()}
                        }
                        Task { @MainActor in
                            try? await Task.sleep(for:.milliseconds(reduced ? 0:280))
                            guard id==token else{return}
                            morphing=false;feedback.clear();settling=false
                        }
                    })
                }
                .task(id:focus) {
                    guard let request=focus,request.density==density,keys.contains(request.key) else{return}
                    await Task.yield()
                    guard !Task.isCancelled,focus==request else{return}
                    var tx=Transaction(animation:nil);tx.disablesAnimations=true
                    withTransaction(tx){proxy.scrollTo(request.key,anchor:.center)}
                    for _ in 0..<8 {
                        try? await Task.sleep(for:.milliseconds(16))
                        guard !Task.isCancelled,focus==request else{return}
                        if let frame=focusFrame(request.key),
                           abs(frame.width-StickerGridMetrics.tileWidth(viewport:geo.size.width,columns:density))<4 {
                            scroll.align(frame:frame,fraction:request.fraction,at:request.focal);break
                        }
                    }
                    if focus==request {focus=nil}
                }
                .task(id:landingKey) {
                    guard enabled,let landingKey,keys.contains(landingKey) else{return}
                    await Task.yield()
                    guard !Task.isCancelled else{return}
                    var tx=Transaction(animation:nil);tx.disablesAnimations=true
                    withTransaction(tx){proxy.scrollTo(landingKey,anchor:.top)}
                }
                .onChange(of:scope){_,_ in reset()}
                .onChange(of:enabled){_,active in if !active {reset()}}
                .onChange(of:phase){_,value in if value != .active {reset()}}
                .onDisappear{reset()}
                .accessibilityAdjustableAction {direction in
                    guard enabled,!settling else{return}
                    switch direction {
                    case .increment:columns=StickerCollectionDensity.clamp(density-1)
                    case .decrement:columns=StickerCollectionDensity.clamp(density+1)
                    @unknown default:break
                    }
                }
            }.clipped()
        }
    }

    private func reset() {
        token=UUID();focus=nil;morphing=false;feedback.clear()
        if settling {settling=false}
    }
}
