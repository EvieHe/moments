import Foundation

/// Only a new, outward drag which begins at an edge can change dates.
/// Native scrolling and deceleration never feed the date selection.
enum DailyHomeRibbonSwipe {
    struct Edge: Equatable {
        let leading: Bool
        let trailing: Bool

        init(offset: CGFloat, minimum: CGFloat, maximum: CGFloat) {
            leading = offset <= minimum + 1
            trailing = offset >= maximum - 1
        }
    }

    static func direction(from edge: Edge, translation: CGPoint) -> Int? {
        let x = translation.x
        guard abs(x) > 8, abs(x) > abs(translation.y) * 1.25 else { return nil }
        if x > 0, edge.leading { return -1 }
        if x < 0, edge.trailing { return 1 }
        return nil
    }
    static func dayOffset(from edge: Edge, translation: CGPoint) -> Int? {
        guard abs(translation.x)>=44 else{return nil}
        return direction(from:edge,translation:translation)
    }
    static func previewOffset(distance:CGFloat,viewport:CGFloat)->CGFloat {
        guard viewport>0,distance.isFinite else{return 0}
        let limit=viewport*0.92
        return min(limit,limit*(1-exp(-max(0,distance-8)/max(1,limit))))
    }
}

/// Keep all snap destinations inside the real content, with no fake edge cells.
enum DailyRibbonGeometry {
    static func cellWidth(viewport: CGFloat, density: Double, spacing: CGFloat) -> CGFloat {
        let count = CGFloat(min(6, max(2, density)))
        return max(44, (viewport - (count - 1) * spacing) / count)
    }
    static func windowCount(viewport:CGFloat,cellWidth:CGFloat,spacing:CGFloat,inset:CGFloat)->Int {
        max(1,Int(ceil(max(1,viewport-2*inset+spacing)/max(1,cellWidth+spacing)))+1)
    }
    static func focusDistance(center:CGFloat,viewport:CGFloat)->CGFloat {
        min(1,abs(center-viewport/2)/max(1,viewport/2))
    }
    static func nearestDay(_ day:String, direction:Int, available:[String], today:String)->String? {
        guard direction == -1 || direction == 1 else{return nil}
        var best: String?
        for candidate in available where candidate <= today {
            if direction < 0 {
                if candidate < day && (best.map { candidate > $0 } ?? true) { best = candidate }
            } else if candidate > day && (best.map { candidate < $0 } ?? true) {
                best = candidate
            }
        }
        return best
    }
    static func smooth(_ value:CGFloat)->CGFloat {
        let t=min(1,max(0,value));return t*t*(3-2*t)
    }
    static func settleProgress(_ value:CGFloat)->CGFloat {
        let t=min(1,max(0,value));let remaining=1-t
        return 1-remaining*remaining*remaining
    }
    static func interruptedShift(start:CGFloat,translation:CGFloat,direction:Int,viewport:CGFloat)->CGFloat {
        let x=start+translation
        return direction<0 ? min(viewport,max(0,x)):max(-viewport,min(0,x))
    }
    struct Depth:Equatable {
        let scale:CGFloat
        let opacity:Double
        let y:CGFloat
    }
    // A single native tile recedes continuously. Never create an overflow
    // copy, translate it back into the viewport or compress the x stride.
    static func depth(center:CGFloat, viewport:CGFloat, cellWidth:CGFloat)->Depth {
        let d=focusDistance(center:center,viewport:viewport)
        // Adapt to density without compressing the horizontal stride.
        // One neighbor at the default density is ~71% of the central tile.
        let adjacent = min(0.74, max(0.42, 2*(cellWidth+10)/max(1,viewport)))
        let distance = d / adjacent
        let edge = smooth((d-0.78)/0.22)
        let scale = max(0.40,1-0.29*distance)
        let alpha = max(0.12,1-0.38*distance)
        return Depth(scale:scale+(0.35-scale)*edge,
                     opacity:Double(alpha*(1-edge)),y:7*distance+(18-7*distance)*edge)
    }
    // No layout or stride change: only the center artwork gets emphasis.
    static func focusedPose(center:CGFloat,viewport:CGFloat,cell:CGFloat,gap:CGFloat,height:CGFloat)->Depth {
        let pose=depth(center:center,viewport:viewport,cellWidth:cell)
        let distance=abs(center-viewport*0.5)/max(1,cell+gap)
        let focus=1-smooth(distance*2)
        let room=max(0,(height-12)/max(1,cell)-1)
        let extra=min(0.32,room,0.14+1.6*gap/max(1,cell))
        return Depth(scale:pose.scale*(1+focus*extra),opacity:pose.opacity,y:pose.y)
    }

    // Neighbor rows are invisible between the edge bands; keep publication
    // stable while the native rail alone handles interior scrolling.
    static func visibleLeading(_ leading:CGFloat,extent:CGFloat,cell:CGFloat)->CGFloat {
        let band=max(44,cell)
        guard extent>2*band,leading < -band,leading > band-extent else{return leading}
        return -extent/2
    }

    static let edgeInset:CGFloat=24
    static func contentWidth(count:Int,cellWidth:CGFloat,spacing:CGFloat)->CGFloat {
        CGFloat(count)*cellWidth+CGFloat(max(0,count-1))*spacing
    }
    static func centeredInset(count:Int,cellWidth:CGFloat,spacing:CGFloat,viewport:CGFloat,inset:CGFloat)->CGFloat {
        // The first and last real item can both reach the viewport center,
        // even for a two-item day. Empty dates keep the separate add surface.
        count == 0 ? inset : max(inset,(viewport-cellWidth)/2)
    }
    // The adjacent day has a real row, not a collapsed overflow stack.
    // At rest only its closest record peeks into the side gutter.
    static func neighborTranslation(direction:Int,first:CGFloat,last:CGFloat,viewport:CGFloat,cellWidth:CGFloat)->CGFloat {
        let peek=min(edgeInset-2,max(12,cellWidth*0.42))
        return direction<0 ? peek-last : viewport-peek-first
    }
    static func rowHeight(viewport:CGFloat,density:Double,spacing:CGFloat,inset:CGFloat)->CGFloat {
        let cell=cellWidth(viewport:max(1,viewport-2*inset),density:density,spacing:spacing)
        return max(max(108,min(172,viewport*0.36)),min(216,cell+28))
    }
    static func mountOffset(index:Int,stride:CGFloat,extent:CGFloat,minimum:CGFloat,maximum:CGFloat)->CGFloat {
        min(max(minimum,maximum),minimum+min(max(0,extent),CGFloat(max(0,index))*max(0,stride)))
    }
    static func shouldSnap(targetWidth:CGFloat,viewport:CGFloat)->Bool {
        viewport>0 && targetWidth.isFinite && abs(targetWidth-viewport)<=1
    }
    static func snap(proposed: CGFloat, viewport: CGFloat, content: CGFloat,
                     cellWidth: CGFloat, spacing: CGFloat, inset: CGFloat) -> CGFloat {
        let end = max(0, content - viewport)
        let x = min(end, max(0, proposed))
        guard end > 0, x > 1, x < end - 1 else { return x }
        let stride = cellWidth + spacing
        guard stride > 0 else { return x }
        let first = inset + cellWidth / 2
        let index = max(0, ((x + viewport / 2 - first) / stride).rounded())
        return min(end, max(0, first + index * stride - viewport / 2))
    }
}

/// Stable selection by visible area and distance to viewport center.
enum DailyRibbonPlayback {
    static func candidates(frames:[UUID:CGRect], viewport:CGRect, eligible:Set<UUID>, budget:Int=2)->[UUID] {
        guard !viewport.isEmpty,!viewport.isNull,budget>0 else{return []}
        return frames.filter { id,frame in
            guard eligible.contains(id),frame.width>0,frame.height>0 else{return false}
            let intersection=frame.intersection(viewport)
            return !intersection.isNull && intersection.width*intersection.height >= frame.width*frame.height*0.8
        }.sorted {
            let a=abs($0.value.midX-viewport.midX),b=abs($1.value.midX-viewport.midX)
            return a==b ? $0.key.uuidString<$1.key.uuidString : a<b
        }.prefix(budget).map(\.key)
    }
}
