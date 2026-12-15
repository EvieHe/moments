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
