import AVFoundation
import SwiftUI
import UIKit

enum JournalVideoRenderPolicy {
    static func nativeAllowed(explicit:Bool,blur:Double,hasMaterial:Bool)->Bool {
        explicit && blur==0 && !hasMaterial
    }
}

/// No UIImage or SwiftUI frame publication in the plain native video path.
/// Still photo remains under the layer until the first frame is ready.
@MainActor
struct JournalNativeMovie:UIViewRepresentable {
    let url:URL
    let failed:()->Void
    final class Surface:UIView {
        override class var layerClass:AnyClass {AVPlayerLayer.self}
        var videoLayer:AVPlayerLayer {layer as! AVPlayerLayer}
    }
    @MainActor
    final class Coordinator {
        private var url:URL?
        private var temp:URL?
        private var player:AVQueuePlayer?
        private var looper:AVPlayerLooper?
        private var readiness:NSKeyValueObservation?
        private var startup:Task<Void,Never>?
        private var token=UUID()
        func attach(_ view:Surface,url:URL,failed:@escaping()->Void) {
            guard self.url != url else{return}
            stop(view);self.url=url
            let id=UUID();token=id
            let copy=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mov")
            do {try FileManager.default.linkItem(at:url,to:copy)}
            catch {Task { @MainActor [weak self] in if self?.token==id {failed()} };return}
            temp=copy
            startup=Task { @MainActor [weak self,weak view] in
                guard let self,let view else{return}
                do {
                    let asset=AVURLAsset(url:copy)
                    let duration=try await asset.load(.duration).seconds
                    try Task.checkCancellation()
                    guard self.token==id else{return}
                    guard duration.isFinite,duration>0 else{failed();return}
                    let player=AVQueuePlayer()
                    player.isMuted=true
                    let item=AVPlayerItem(asset:asset)
                    self.player=player
                    self.looper=AVPlayerLooper(player:player,templateItem:item)
                    view.videoLayer.videoGravity = .resizeAspectFill
                    view.videoLayer.opacity=0
                    view.videoLayer.player=player
                    self.readiness=view.videoLayer.observe(\.isReadyForDisplay,options:[.initial,.new]) { [weak self,weak view] _,_ in
                        Task { @MainActor in
                            guard let self,let view,self.token==id,view.videoLayer.isReadyForDisplay else{return}
                            CATransaction.begin();CATransaction.setDisableActions(true)
                            view.videoLayer.opacity=1
                            CATransaction.commit()
                            JournalTrace.event("NativeMovieReady")
                        }
                    }
                    player.play()
                    // Never leave a blank or broken layer above the real still.
                    try await Task.sleep(for:.seconds(3))
                    guard self.token==id,!Task.isCancelled else{return}
                    if !view.videoLayer.isReadyForDisplay || player.status == .failed || self.looper?.status == .failed {
                        failed()
                    }
                } catch {
                    if self.token==id,!Task.isCancelled {failed()}
                }
            }
        }
        func stop(_ view:Surface) {
            token=UUID();startup?.cancel();startup=nil
            readiness?.invalidate();readiness=nil
            player?.pause();looper?.disableLooping();looper=nil
            player?.removeAllItems();player=nil
            view.videoLayer.player=nil;view.videoLayer.opacity=0
            if let temp {try? FileManager.default.removeItem(at:temp)}
            temp=nil;url=nil
        }
    }
    func makeCoordinator()->Coordinator {Coordinator()}
    func makeUIView(context:Context)->Surface {
        let view=Surface()
        view.backgroundColor = .clear;view.isUserInteractionEnabled=false;view.clipsToBounds=true
        context.coordinator.attach(view,url:url,failed:failed)
        return view
    }
    func updateUIView(_ view:Surface,context:Context) {
        context.coordinator.attach(view,url:url,failed:failed)
    }
    static func dismantleUIView(_ uiView:Surface,coordinator:Coordinator){coordinator.stop(uiView)}
}
