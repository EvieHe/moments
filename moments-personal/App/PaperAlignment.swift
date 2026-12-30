import CoreGraphics

/// Screen-point alignment. Only proximity to a matching edge/center can
/// acquire a guide. Hysteresis keeps it stable without forcing a grid.
enum PaperAlignment {
    struct Match: Equatable {
        let guide: CGFloat
        let anchor: Int
        let delta: CGFloat
    }
    struct Result: Equatable {
        var x: Match? = nil
        var y: Match? = nil
        var dx: CGFloat { x?.delta ?? 0 }
        var dy: CGFloat { y?.delta ?? 0 }
        func entersGuide(from old: Result) -> Bool {
            (x != nil && (x?.guide != old.x?.guide || x?.anchor != old.x?.anchor)) ||
            (y != nil && (y?.guide != old.y?.guide || y?.anchor != old.y?.anchor))
        }
    }

    /// Prepared once at gesture admission, preserving guide order and tie
    /// breaking. No peer-array construction in the per-frame drag path.
    struct Guides {
        fileprivate let horizontal:[CGFloat]
        fileprivate let vertical:[CGFloat]
        init(paper:CGRect,peers:[CGRect]) {
            horizontal=[paper.minX,paper.midX,paper.maxX]+peers.flatMap {[$0.minX,$0.midX,$0.maxX]}
            vertical=[paper.minY,paper.midY,paper.maxY]+peers.flatMap {[$0.minY,$0.midY,$0.maxY]}
        }
    }
    static func resolve(rect: CGRect, paper: CGRect, peers: [CGRect],
                        previous: Result = .init(), enter: CGFloat = 5, exit: CGFloat = 9) -> Result {
        resolve(rect:rect,guides:Guides(paper:paper,peers:peers),previous:previous,enter:enter,exit:exit)
    }
    static func resolve(rect:CGRect,guides:Guides,previous:Result = .init(),enter:CGFloat=5,exit:CGFloat=9)->Result {
        Result(x: match(anchors:[rect.minX,rect.midX,rect.maxX],guides:guides.horizontal,old:previous.x,enter:enter,exit:exit),
               y: match(anchors:[rect.minY,rect.midY,rect.maxY],guides:guides.vertical,old:previous.y,enter:enter,exit:exit))
    }

    /// Snap a moving point constrained to a line (e.g. an aspect-locked
    /// corner). The returned correction lies along that line; the fixed
    /// opposite corner is not translated. Hysteresis chooses just one axis.
    static func constrainedCorner(point:CGPoint,vector:CGPoint,guides:Guides,
                                  previous:Result = .init(),enter:CGFloat=5,exit:CGFloat=9)->(correction:CGSize,result:Result) {
        let norm=hypot(vector.x,vector.y)
        guard norm.isFinite,norm>0.000001,[point.x,point.y].allSatisfy(\.isFinite) else{return (.zero,.init())}
        let ux=vector.x/norm,uy=vector.y/norm
        let x=abs(ux)>0.15 ? match(anchors:[point.x],guides:guides.horizontal,old:previous.x,enter:enter,exit:exit):nil
        let y=abs(uy)>0.15 ? match(anchors:[point.y],guides:guides.vertical,old:previous.y,enter:enter,exit:exit):nil
        let tx=x.map{$0.delta/ux},ty=y.map{$0.delta/uy}
        if let x,let tx,abs(tx)<=exit/abs(ux),
           ty==nil || (previous.x?.guide==x.guide && previous.y==nil) || abs(tx)<=abs(ty ?? .infinity) {
            return (CGSize(width:tx*ux,height:tx*uy),Result(x:x))
        }
        if let y,let ty,abs(ty)<=exit/abs(uy) {
            return (CGSize(width:ty*ux,height:ty*uy),Result(y:y))
        }
        return (.zero,.init())
    }

    static func freeCorner(point:CGPoint,guides:Guides,previous:Result = .init())->Result {
        Result(x:match(anchors:[point.x],guides:guides.horizontal,old:previous.x,enter:5,exit:9),
               y:match(anchors:[point.y],guides:guides.vertical,old:previous.y,enter:5,exit:9))
    }

    private static func match(anchors: [CGFloat], guides: [CGFloat], old: Match?, enter: CGFloat, exit: CGFloat) -> Match? {
        if let old, guides.contains(old.guide), anchors.indices.contains(old.anchor) {
            let delta = old.guide - anchors[old.anchor]
            if abs(delta) <= exit { return Match(guide: old.guide, anchor: old.anchor, delta: delta) }
        }
        var best: Match?
        for (index, anchor) in anchors.enumerated() {
            for guide in guides {
                let delta = guide - anchor
                guard abs(delta) <= enter else { continue }
                if best == nil || abs(delta) < abs(best!.delta) {
                    best = Match(guide: guide, anchor: index, delta: delta)
                }
            }
        }
        return best
    }
}
