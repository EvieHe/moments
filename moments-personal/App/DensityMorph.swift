import SwiftUI
import UIKit

/// A virtualized projection between real grid densities. The stored layout
/// stays intact until the gesture settles; only visible/nearby tiles render.
struct DensityMorphSession {
    enum Kind { case stickers,book }
    let kind:Kind
    let keys:[String]
    let viewport:CGSize
    let start:Int
    let anchorIndex:Int
    let fraction:CGPoint
    let focal:CGPoint
    let stickerCaptionHeight:CGFloat
    let bottomContentMargin:CGFloat
    var limits:ClosedRange<Int> { kind == .stickers ? 2...6 : 1...4 }
    var key:String { keys[anchorIndex] }

    init?(kind:Kind,keys:[String],viewport:CGSize,start:Int,frames:[String:CGRect],point:CGPoint,stickerCaptionHeight:CGFloat=0,bottomContentMargin:CGFloat=0) {
        let visible=CGRect(origin:.zero,size:viewport)
        guard viewport.width>0,viewport.height>0,
              let key=NotebookDensity.focalKey(frames,point:point,viewport:visible),
              let index=keys.firstIndex(of:key),let frame=frames[key],
              frame.width>0,frame.height>0 else { return nil }
        self.kind=kind;self.keys=keys;self.viewport=viewport;self.start=start;anchorIndex=index
        self.stickerCaptionHeight=max(0,stickerCaptionHeight)
        self.bottomContentMargin=max(0,bottomContentMargin)
        fraction=CGPoint(x:min(1,max(0,(point.x-frame.minX)/frame.width)),
                         y:min(1,max(0,(point.y-frame.minY)/frame.height)))
        focal=CGPoint(x:frame.minX+fraction.x*frame.width,y:frame.minY+fraction.y*frame.height)
    }

    func density(_ scale:CGFloat)->CGFloat {
        guard scale.isFinite,scale>0 else { return CGFloat(start) }
        return min(CGFloat(limits.upperBound),max(CGFloat(limits.lowerBound),CGFloat(start)/scale))
    }
    func snapped(_ scale:CGFloat)->Int { Int(density(scale).rounded()) }

    private func raw(_ index:Int,columns:Int)->CGRect {
        if kind == .book && columns==1 {
            return CGRect(x:CGFloat(index)*viewport.width+20,y:8,
                width:max(1,viewport.width-40),height:max(1,viewport.height-16))
        }
        let inset:CGFloat=kind == .stickers ? 18:15
        let horizontal:CGFloat=kind == .stickers ? 9:10
        let vertical:CGFloat=kind == .stickers ? 16:12
        let top:CGFloat=kind == .stickers ? 13:6
        let width=max(1,(viewport.width-2*inset-CGFloat(columns-1)*horizontal)/CGFloat(columns))
        let height=kind == .stickers ? width+stickerCaptionHeight:width/0.75+19
        return CGRect(x:inset+CGFloat(index%columns)*(width+horizontal),
                      y:top+CGFloat(index/columns)*(height+vertical),width:width,height:height)
    }

    private func aligned(_ index:Int,columns:Int,translation:CGSize,settled:Bool)->CGRect {
        let anchor=raw(anchorIndex,columns:columns)
        // Density is a zoom, not a pan. Lock the first two-finger focal
        // position for the entire gesture, including snapping.
        let desired=focal
        let target=CGPoint(x:anchor.minX+fraction.x*anchor.width,y:anchor.minY+fraction.y*anchor.height)
        var dx=desired.x-target.x,dy=desired.y-target.y
        if kind == .book && columns==1 {
            dx=settled ? -CGFloat(anchorIndex)*viewport.width : min(0,max(-CGFloat(keys.count-1)*viewport.width,dx))
            dy=0
        } else {
            let bottom=raw(keys.count-1,columns:columns).maxY+(kind == .stickers ? 13:6)+bottomContentMargin
            dy=min(0,max(min(0,viewport.height-bottom),dy))
            if settled { dx=0 }
        }
        return raw(index,columns:columns).offsetBy(dx:dx,dy:dy)
    }

    func rect(_ index:Int,density:CGFloat,translation:CGSize,settled:Bool)->CGRect {
        let bounded=min(CGFloat(limits.upperBound),max(CGFloat(limits.lowerBound),density))
        let low=Int(floor(bounded)),high=Int(ceil(bounded)),t=bounded-CGFloat(low)
        let a=aligned(index,columns:low,translation:translation,settled:settled)
        let b=aligned(index,columns:high,translation:translation,settled:settled)
        func mix(_ x:CGFloat,_ y:CGFloat)->CGFloat { x+(y-x)*t }
        return CGRect(x:mix(a.minX,b.minX),y:mix(a.minY,b.minY),
                      width:mix(a.width,b.width),height:mix(a.height,b.height))
    }

    struct Tile:Identifiable { let id:String;let frame:CGRect }
    func visible(density:CGFloat,translation:CGSize,settled:Bool)->[Tile] {
        let visible=CGRect(origin:.zero,size:viewport).insetBy(dx:-60,dy:-80)
        // Window independent of total collection size. 6-column phone grid
        // at ordinary phone aspect ratios has far fewer than 100 visible tiles.
        let lo=max(0,anchorIndex-120),hi=min(keys.count,anchorIndex+121)
        return (lo..<hi).compactMap { i in
            let frame=rect(i,density:density,translation:translation,settled:settled)
            guard visible.intersects(frame) else { return nil }
            return Tile(id:keys[i],frame:frame)
        }
    }
}

@MainActor
final class DensityMorphFeedback:ObservableObject {
    struct Snapshot {
        let session:DensityMorphSession
        var density:CGFloat
        var translation:CGSize = .zero
        var settled=false
    }
    @Published private(set) var snapshot:Snapshot?
    func begin(_ session:DensityMorphSession) {
        snapshot=Snapshot(session:session,density:CGFloat(session.start))
    }
    func update(_ scale:CGFloat,translation:CGSize) {
        guard var s=snapshot,!s.settled else { return }
        let next=s.session.density(scale)
        guard abs(next-s.density)>0.0001 else { return }
        s.density=next;s.translation = .zero;snapshot=s
    }
    func settle(_ density:Int,translation:CGSize) {
        guard var s=snapshot else { return }
        s.density=CGFloat(density);s.translation = .zero;s.settled=true;snapshot=s
    }
    func clear() { snapshot=nil }
}

struct DensityMorphOverlay<Content:View>:View {
    @ObservedObject var feedback:DensityMorphFeedback
    @ViewBuilder let tile:(String,CGRect,CGFloat)->Content
    var body:some View {
        GeometryReader { _ in
            if let s=feedback.snapshot {
                ZStack(alignment:.topLeading) {
                    ForEach(s.session.visible(density:s.density,translation:s.translation,settled:s.settled)) { item in
                        tile(item.id,item.frame,s.density)
                            .frame(width:item.frame.width,height:item.frame.height)
                            .position(x:item.frame.midX,y:item.frame.midY)
                    }
                }.frame(width:s.session.viewport.width,height:s.session.viewport.height,alignment:.topLeading)
            }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

@MainActor
final class DensityScrollPosition {
    private weak var scroll:UIScrollView?
    func connect(_ view:UIScrollView) { scroll=view }
    func align(frame:CGRect,fraction:CGFloat,at y:CGFloat) {
        guard let scroll else { return }
        scroll.layoutIfNeeded()
        let inset=scroll.adjustedContentInset
        let low = -inset.top
        let high=max(low,scroll.contentSize.height-scroll.bounds.height+inset.bottom)
        let delta=frame.minY+frame.height*fraction-y
        let target=min(high,max(low,scroll.contentOffset.y+delta))
        scroll.setContentOffset(CGPoint(x:scroll.contentOffset.x,y:target),animated:false)
    }
}
