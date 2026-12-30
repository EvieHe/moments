import SwiftUI
import UIKit

/// The 340 logical point basis never changes when the visible board expands.
struct PaperBoardGeometry: Equatable {
    static let basis: CGFloat = 340
    static let limit: ClosedRange<Double> = -1000...1000
    static let initial = CGRect(x: 0, y: 0, width: 340, height: 340)
    let extent: CGRect
    let unit: CGFloat

    var size: CGSize { CGSize(width: extent.width * unit, height: extent.height * unit) }
    func local(_ point: LayerPoint) -> CGPoint {
        CGPoint(x: (point.x * Self.basis - extent.minX) * unit,
                y: (point.y * Self.basis - extent.minY) * unit)
    }
    func logical(_ point: CGPoint) -> LayerPoint {
        LayerPoint(x: Self.clamp((point.x / max(0.000001, unit) + extent.minX) / Self.basis),
                   y: Self.clamp((point.y / max(0.000001, unit) + extent.minY) / Self.basis))
    }
    func scrollDelta(to next: PaperBoardGeometry, keeping anchor: LayerPoint) -> CGPoint {
        let before = local(anchor), after = next.local(anchor)
        return CGPoint(x: after.x - before.x, y: after.y - before.y)
    }
    static func anchoredTranslation(center: CGPoint, anchor: CGPoint, scale: CGFloat,
                                    radians: Double, drag: CGSize) -> CGSize {
        let x = (center.x - anchor.x) * scale, y = (center.y - anchor.y) * scale
        return CGSize(width: anchor.x + x * cos(radians) - y * sin(radians) - center.x + drag.width,
                      height: anchor.y + x * sin(radians) + y * cos(radians) - center.y + drag.height)
    }
    /// Points/second, with quadratic acceleration toward the visible edge.
    /// Explicit navigation/thumbnail targets always win over auto-panning.
    static func edgeVelocity(point: CGPoint, viewport: CGRect, excluded: [CGRect]) -> CGPoint {
        guard viewport.contains(point), !excluded.contains(where: { $0.contains(point) }) else { return .zero }
        let margin = min(42, min(viewport.width, viewport.height) / 4)
        guard margin > 0 else { return .zero }
        func component(_ value: CGFloat, low: CGFloat, high: CGFloat) -> CGFloat {
            let negative = max(0, 1 - (value-low)/margin)
            let positive = max(0, 1 - (high-value)/margin)
            return (positive*positive-negative*negative)*420
        }
        return CGPoint(x: component(point.x, low: viewport.minX, high: viewport.maxX),
                       y: component(point.y, low: viewport.minY, high: viewport.maxY))
    }

    /// Screen-space handle centers remain separated at small artwork sizes.
    /// Positions are independent of the artwork's own clipping/compositing.
    static func mediaHandleCenters(center:CGPoint,size:CGSize,angle:Double)->[CGPoint] {
        let halfWidth: CGFloat = max(44, size.width / 2)
        let halfHeight: CGFloat = max(44, size.height / 2)
        let radians: Double = angle * .pi / 180
        let cosine = CGFloat(cos(radians))
        let sine = CGFloat(sin(radians))
        let corners = [
            CGPoint(x: -halfWidth, y: -halfHeight),
            CGPoint(x: halfWidth, y: -halfHeight),
            CGPoint(x: -halfWidth, y: halfHeight),
            CGPoint(x: halfWidth, y: halfHeight)
        ]
        return corners.map { point in
            let horizontal = center.x + point.x * cosine - point.y * sine
            let vertical = center.y + point.x * sine + point.y * cosine
            return CGPoint(x: horizontal, y: vertical)
        }
    }
    static func clamp(_ n: Double) -> Double { min(limit.upperBound, max(limit.lowerBound, n)) }
    static func occupied(_ items: [PersonalLayer]) -> CGRect {
        items.reduce(CGRect.null) { rect, item in
            let size = item.rotatedSize(item.logicalSize())
            return rect.union(CGRect(x: item.at.x * basis - size.width / 2,
                                     y: item.at.y * basis - size.height / 2,
                                     width: size.width, height: size.height))
        }
    }
    /// A free edit can cross any edge without resizing or moving its artwork.
    /// Bound hidden coordinates to a generous local envelope so a corrupt or
    /// runaway gesture cannot create extreme render coordinates.
    static func validAuthoredPlacement(_ item:PersonalLayer,in paper:CGRect)->Bool {
        let size=item.rotatedSize(item.logicalSize())
        let center=CGPoint(x:item.at.x*basis,y:item.at.y*basis)
        guard [center.x,center.y,size.width,size.height].allSatisfy(\.isFinite),
              item.angle.isFinite, size.width>0,size.height>0,
              limit.contains(item.at.x),limit.contains(item.at.y) else{return false}
        return paper.insetBy(dx:-2*paper.width,dy:-2*paper.height).contains(center)
    }
    static func authoredPlacement(_ layer:PersonalLayer,in paper:CGRect?)->PersonalLayer {
        guard layer.supportsAuthoredMediaOverflow,let paper else{return layer}
        var next=layer
        next.authoredPaperOverflow=paper.insetBy(dx:-0.01,dy:-0.01).contains(occupied([layer])) ? nil:true
        return next
    }
    /// Recompute the marker for a user edit that changes existing artwork geometry.
    /// Layout generation continues to use full containment.
    static func authoredEdit(_ layer:PersonalLayer,previous:PersonalLayer,in paper:CGRect?)->PersonalLayer {
        guard layer != previous,layer.supportsAuthoredMediaOverflow,let paper else{return layer}
        guard layer.at != previous.at || layer.scale != previous.scale ||
              layer.angle != previous.angle || layer.logicalSize() != previous.logicalSize() else {
            var next=layer
            next.authoredPaperOverflow=previous.authoredPaperOverflow
            return next
        }
        return authoredPlacement(layer,in:paper)
    }

    static func fitted(_ items: [PersonalLayer]) -> CGRect {
        let occupied = occupied(items)
        return occupied.isNull ? initial : occupied.insetBy(dx: -24, dy: -24)
    }
    static func extent(_ items: [PersonalLayer], reserve: CGRect? = nil) -> CGRect {
        (reserve ?? initial).union(fitted(items))
    }
    static func fitZoom(extent: CGRect, viewport: CGSize, baseWidth: CGFloat) -> CGFloat {
        let base = max(1, baseWidth) / basis
        return min(4, max(0.00001, min(max(1, viewport.width - 50) / max(1, extent.width),
                                       max(1, viewport.height - 150) / max(1, extent.height)) / base))
    }
    static func logicalDrop(_ point: LayerPoint, canvas: CGRect, basisFrame: CGRect?) -> LayerPoint {
        guard let basisFrame, basisFrame.width > 0 else {
            return LayerPoint(x: point.x, y: point.y * canvas.height / max(1, canvas.width))
        }
        return LayerPoint(x: clamp((canvas.minX + point.x * canvas.width - basisFrame.minX) / basisFrame.width),
                          y: clamp((canvas.minY + point.y * canvas.height - basisFrame.minY) / basisFrame.width))
    }
}

/// Pan-triggered expansion, with native UIScrollView momentum. Do not grow
/// for programmatic fitting or keyboard-driven changes in content offset.
@MainActor
final class PaperBoardScroll: NSObject, ObservableObject {
    private weak var scroll: UIScrollView?
    var onGrow: ((CGFloat, CGFloat) -> Void)?
    private var lastGrowth: TimeInterval = 0
    private var pendingDelta = CGPoint.zero
    private var flushScheduled = false
    private var scrollGeneration = 0
    private var textViewportSnapshot:(offset:CGPoint,size:CGSize)?
    private var textViewportRestorePending=false
    private var heldVelocity = CGPoint.zero
    private var heldPanTask: Task<Void, Never>?
    var onHeldGrow: ((CGFloat, CGFloat) -> Void)?

    /// Use actual scroll limits so the first/last destination remains
    /// selectable when there is no further content to scroll.
    func destinationListVelocity(point: CGPoint, viewport: CGRect) -> CGFloat {
        guard let scroll else { return 0 }
        let inset = scroll.adjustedContentInset
        let minY = -inset.top
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        return NotebookTargetGeometry.scrollVelocity(point: point, viewport: viewport,
            canScrollUp: scroll.contentOffset.y > minY + 0.5,
            canScrollDown: scroll.contentOffset.y < maxY - 0.5)
    }

    func updateHeldPointer(_ velocity: CGPoint) {
        heldVelocity = velocity
        if velocity == .zero { stopHeldPan(); return }
        guard scroll != nil, heldPanTask == nil else { return }
        heldPanTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard !Task.isCancelled, let self else { return }
                self.tickHeldPan()
            }
        }
    }

    func stopHeldPan() {
        heldVelocity = .zero
        heldPanTask?.cancel()
        heldPanTask = nil
    }

    private func tickHeldPan() {
        guard let scroll, heldVelocity != .zero else { stopHeldPan(); return }
        let inset = scroll.adjustedContentInset, old = scroll.contentOffset
        let minX = -inset.left, minY = -inset.top
        let maxX = max(minX, scroll.contentSize.width - scroll.bounds.width + inset.right)
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let desired = CGPoint(x: old.x + heldVelocity.x / 60, y: old.y + heldVelocity.y / 60)
        let next = CGPoint(x: min(maxX, max(minX, desired.x)), y: min(maxY, max(minY, desired.y)))
        if next != old { scroll.setContentOffset(next, animated: false) }
        let dx: CGFloat = desired.x > maxX + 0.5 ? 1 : desired.x < minX - 0.5 ? -1 : 0
        let dy: CGFloat = desired.y > maxY + 0.5 ? 1 : desired.y < minY - 0.5 ? -1 : 0
        let now = ProcessInfo.processInfo.systemUptime
        if (dx != 0 || dy != 0) && now - lastGrowth > 0.35 {
            lastGrowth = now
            onHeldGrow?(dx, dy)
        }
    }

    func connect(_ view: UIScrollView) {
        guard scroll !== view else { return }
        scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
        stopHeldPan()
        scroll = view
        textViewportSnapshot=nil;textViewportRestorePending=false
        scrollGeneration += 1
        pendingDelta = .zero
        flushScheduled = false
        view.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
    }
    @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
        guard let scroll, recognizer.state == .changed else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastGrowth > 0.35 else { return }
        let speed = recognizer.velocity(in: scroll), inset = scroll.adjustedContentInset
        let minX = -inset.left, minY = -inset.top
        let maxX = max(minX, scroll.contentSize.width - scroll.bounds.width + inset.right)
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let dx: CGFloat = speed.x < -70 && scroll.contentOffset.x > maxX - 30 ? 1 :
            speed.x > 70 && scroll.contentOffset.x < minX + 12 ? -1 : 0
        let dy: CGFloat = speed.y < -70 && scroll.contentOffset.y > maxY - 30 ? 1 :
            speed.y > 70 && scroll.contentOffset.y < minY + 12 ? -1 : 0
        guard dx != 0 || dy != 0 else { return }
        lastGrowth = now
        onGrow?(dx, dy)
    }
    /// Text input/inspectors temporarily reveal the edited object without
    /// changing the user's saved canvas zoom or permanent scroll origin.
    func beginTextViewport() {
        guard let scroll,textViewportSnapshot==nil else{return}
        textViewportSnapshot=(scroll.contentOffset,scroll.bounds.size)
        textViewportRestorePending=false
    }
    func endTextViewport() {
        guard textViewportSnapshot != nil else{return}
        textViewportRestorePending=true
        restoreTextViewportIfReady()
    }
    func restoreTextViewportIfReady() {
        guard textViewportRestorePending,let snapshot=textViewportSnapshot,let scroll else{return}
        guard abs(scroll.bounds.width-snapshot.size.width)<2 else {
            clearTextViewport();return
        }
        guard scroll.bounds.height>=snapshot.size.height-2 else{return}
        let inset=scroll.adjustedContentInset
        let lowX = -inset.left,lowY = -inset.top
        let highX=max(lowX,scroll.contentSize.width-scroll.bounds.width+inset.right)
        let highY=max(lowY,scroll.contentSize.height-scroll.bounds.height+inset.bottom)
        clearTextViewport()
        scroll.setContentOffset(CGPoint(x:min(highX,max(lowX,snapshot.offset.x)),
                                        y:min(highY,max(lowY,snapshot.offset.y))),animated:false)
    }
    func clearTextViewport() {
        textViewportSnapshot=nil;textViewportRestorePending=false
    }

    /// Reveal only the obscured part of the selected object; no layout edits.
    func reveal(rect: CGRect, within viewport: CGRect, animated: Bool = true) {
        guard let scroll, !scroll.isTracking, !scroll.isDragging, !scroll.isDecelerating,
              !rect.isEmpty, !viewport.isEmpty else { return }
        let visible = viewport.insetBy(dx: 12, dy: 12)
        guard visible.height > 0,visible.width>0 else { return }
        func delta(_ lo:CGFloat,_ hi:CGFloat,_ visibleLo:CGFloat,_ visibleHi:CGFloat)->CGFloat {
            if hi-lo>visibleHi-visibleLo {return lo-visibleLo}
            if hi>visibleHi {return hi-visibleHi}
            if lo<visibleLo {return lo-visibleLo}
            return 0
        }
        let dx=delta(rect.minX,rect.maxX,visible.minX,visible.maxX)
        let dy=delta(rect.minY,rect.maxY,visible.minY,visible.maxY)
        guard abs(dx)>1 || abs(dy)>1 else{return}
        let inset=scroll.adjustedContentInset
        let lowX = -inset.left,lowY = -inset.top
        let highX=max(lowX,scroll.contentSize.width-scroll.bounds.width+inset.right)
        let highY=max(lowY,scroll.contentSize.height-scroll.bounds.height+inset.bottom)
        scroll.setContentOffset(CGPoint(x:min(highX,max(lowX,scroll.contentOffset.x+dx)),
                                        y:min(highY,max(lowY,scroll.contentOffset.y+dy))),animated:animated)
    }
    func cancelRebase() {
        pendingDelta = .zero
        scrollGeneration += 1
        flushScheduled = false
    }

    func preserveOrigin(delta: CGPoint) {
        guard scroll != nil, delta != .zero, delta.x.isFinite, delta.y.isFinite else { return }
        pendingDelta.x += delta.x; pendingDelta.y += delta.y
        guard !flushScheduled else { return }
        flushScheduled = true
        let generation = scrollGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.scrollGeneration == generation, let scroll = self.scroll else { return }
            self.flushScheduled = false
            let delta = self.pendingDelta
            self.pendingDelta = .zero
            scroll.layoutIfNeeded()
            let inset = scroll.adjustedContentInset
            let minX = -inset.left, minY = -inset.top
            let maxX = max(minX, scroll.contentSize.width - scroll.bounds.width + inset.right)
            let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
            let offset = scroll.contentOffset
            scroll.setContentOffset(CGPoint(x: min(maxX, max(minX, offset.x + delta.x)),
                                            y: min(maxY, max(minY, offset.y + delta.y))), animated: false)
        }
    }
}


// MARK: - One physical pair, one immutable paper-space transform.
enum PaperPairGeometry {
    enum Owner:Equatable {case viewport,object(UUID),group(Set<UUID>)}
    struct TextTarget {
        let id:UUID
        let firstInReach:Bool
        let secondInReach:Bool
    }
    static func owner(first:UUID?,second:UUID?,editable:Set<UUID>,group:Set<UUID>?,insideGroup:Bool,
                      selectedText:TextTarget?=nil)->Owner {
        if let group {return insideGroup && !group.isEmpty ? .group(group):.viewport}
        if let first,first==second,editable.contains(first) {return .object(first)}
        // Thin selected text needs room for two fingers. At least one touch
        // must hit the actual text and the other cannot hit a different layer.
        if let text=selectedText,editable.contains(text.id),text.firstInReach,text.secondInReach,
           (first==text.id && second==nil) || (second==text.id && first==nil) {return .object(text.id)}
        return .viewport
    }
    static func center(_ center:CGPoint,anchor:CGPoint,factor:Double,radians:Double,translation:CGSize)->CGPoint {
        let x=Double(center.x-anchor.x)*factor,y=Double(center.y-anchor.y)*factor
        return CGPoint(x:Double(anchor.x)+x*cos(radians)-y*sin(radians)+Double(translation.width),
                       y:Double(anchor.y)+x*sin(radians)+y*cos(radians)+Double(translation.height))
    }
    static func rotation(_ radians:Double)->Double {
        let deadzone=3.0*Double.pi/180
        return abs(radians)<=deadzone ? 0:radians-(radians>0 ? deadzone:-deadzone)
    }
    // Sticker geometry has two independent representations: base edge and
    // display scale. Dense layouts may already be at the display-scale floor.
    // Keep the existing scale bounds and use the legal base-edge range instead.
    static func minimumScaleFactor(_ item:PersonalLayer,paper:CGRect?=nil)->Double {
        if item.supportsFreeStickerSizing {return min(1,JournalFreeStickerImport.sizeRange(paper:paper).lowerBound/item.stickerLongestEdge)}
        if item.isSticker && item.directLayoutGroup != nil {
            let edge=item.templateStickerBaseEdge ?? 108.8
            return (0.5*0.25)/(edge*item.displayScale)
        }
        return 0.25/item.displayScale
    }

    static func maximumScaleFactor(_ item:PersonalLayer,paper:CGRect?=nil)->Double {
        if item.supportsFreeStickerSizing {return max(1,JournalFreeStickerImport.sizeRange(paper:paper).upperBound/item.stickerLongestEdge)}
        if item.isSticker && item.directLayoutGroup != nil {
            return (108.8*2.5)/((item.templateStickerBaseEdge ?? 108.8)*item.displayScale)
        }
        return 2.5/item.displayScale
    }

    static func transformed(_ source:PersonalPage,ids:Set<UUID>,anchor:CGPoint,factor:Double,rotation radians:Double,translation:CGSize,allowIndependentClipping:Bool?=nil,allowIndividualOverflow:Bool=false,allowGroupRotation:Bool=false)throws->PersonalPage {
        guard !ids.isEmpty,factor.isFinite,factor>0,radians.isFinite,
              [anchor.x,anchor.y,translation.width,translation.height].allSatisfy(\.isFinite) else{throw PersonalStorageError.invalid}
        let moving=source.items.filter{ids.contains($0.id) && $0.locked != true}
        guard moving.count==ids.count else{throw PersonalStorageError.invalid}
        let lower=moving.map{minimumScaleFactor($0,paper:source.fixedBounds)}.max() ?? 1
        var upper=moving.map{maximumScaleFactor($0,paper:source.fixedBounds)}.min() ?? 1
        let clipText=(allowIndependentClipping ?? true) && ids.count==1 && moving.first?.permitsTextPaperClipping == true
        let clipMedia=(allowIndependentClipping ?? allowIndividualOverflow) && ids.count==1 && moving.first?.supportsAuthoredMediaOverflow == true
        let angle=(ids.count==1 || allowGroupRotation) ? rotation(radians):0
        if abs(factor-1)<0.000001,angle==0,abs(translation.width)<0.000001,abs(translation.height)<0.000001 {return source}
        // Rotation may change the bounding box. Determine legal scale at the
        // requested angle before applying the common scale and anchor.
        let rotated=moving.map{item -> PersonalLayer in
            var next=item
            next.angle += angle*180/Double.pi
            let c=center(CGPoint(x:item.at.x*340,y:item.at.y*340),anchor:anchor,factor:1,radians:angle,translation:.zero)
            next.at=LayerPoint(x:c.x/340,y:c.y/340)
            return next
        }
        if let paper=source.fixedBounds,!clipText,!clipMedia {
            let b=PaperBoardGeometry.occupied(rotated)
            upper=min(upper,Double(paper.width/max(0.001,b.width)),Double(paper.height/max(0.001,b.height)))
        }
        guard lower<=upper else{throw PersonalStorageError.paperOverflow}
        let applied=min(upper,max(lower,factor))
        var next=source
        for i in next.items.indices where ids.contains(next.items[i].id) {
            let item=source.items[i]
            let c=center(CGPoint(x:item.at.x*340,y:item.at.y*340),anchor:anchor,factor:applied,radians:angle,translation:translation)
            next.items[i].at=LayerPoint(x:c.x/340,y:c.y/340)
            let desired=item.displayScale*applied
            if item.supportsFreeStickerSizing && !allowGroupRotation {
                let scaled=JournalFreeStickerImport.resized(item,to:item.stickerLongestEdge*applied,paper:source.fixedBounds)
                next.items[i].templateStickerBaseEdge=scaled.templateStickerBaseEdge
                next.items[i].scale=scaled.scale
            } else if item.isSticker && item.directLayoutGroup != nil && desired<0.25 {
                let edge=item.templateStickerBaseEdge ?? 108.8
                next.items[i].templateStickerBaseEdge=max(0.5,edge*desired/0.25)
                next.items[i].scale=0.25
            } else if item.isSticker && item.directLayoutGroup != nil && desired>2.5 {
                let edge=item.templateStickerBaseEdge ?? 108.8
                next.items[i].templateStickerBaseEdge=min(108.8,edge*desired/2.5)
                next.items[i].scale=2.5
            } else {
                next.items[i].scale=min(2.5,max(0.25,desired))
            }
            next.items[i].angle=(item.angle+angle*180/Double.pi).truncatingRemainder(dividingBy:360)
        }
        if let paper=source.fixedBounds,clipText {
            for i in next.items.indices where ids.contains(next.items[i].id) {
                let p=next.items[i].at
                next.items[i].at=LayerPoint(x:min(paper.maxX,max(paper.minX,p.x*340))/340,y:min(paper.maxY,max(paper.minY,p.y*340))/340)
            }
        } else if clipMedia {
            for i in next.items.indices where ids.contains(next.items[i].id) {
                next.items[i]=PaperBoardGeometry.authoredPlacement(next.items[i],in:source.fixedBounds)
            }
        } else if let paper=source.fixedBounds {
            let b=PaperBoardGeometry.occupied(next.items.filter{ids.contains($0.id)})
            let dx=min(paper.maxX-b.maxX,max(paper.minX-b.minX,0))
            let dy=min(paper.maxY-b.maxY,max(paper.minY-b.minY,0))
            for i in next.items.indices where ids.contains(next.items[i].id) {
                next.items[i].at.x += Double(dx/340);next.items[i].at.y += Double(dy/340)
                next.items[i]=PaperBoardGeometry.authoredPlacement(next.items[i],in:paper)
            }
        }
        // A strict group transform must contain its actual rendered geometry.
        // fitsPaper deliberately accepts legacy and authored individual overflow,
        // so it cannot be the only postcondition for a generated group transform.
        if let paper=source.fixedBounds,!clipText,!clipMedia {
            let bounds=PaperBoardGeometry.occupied(next.items.filter{ids.contains($0.id)})
            guard JournalRecipeGeometry.contains(paper,bounds) else{throw PersonalStorageError.paperOverflow}
        }
        JournalDirectLayout.updateOuterBounds(source:source,proposed:&next,ids:ids)
        guard next.fitsPaper,next.items.allSatisfy({PaperBoardGeometry.limit.contains($0.at.x) && PaperBoardGeometry.limit.contains($0.at.y)}) else{throw PersonalStorageError.paperOverflow}
        return next
    }
}

/// Clip the paper artwork, not the overlay controls. A rotated object may
/// cross the fixed paper edge, but its selection handles remain accessible.
struct JournalFixedArtworkClip:ViewModifier {
    let fixed:Bool
    @ViewBuilder func body(content:Content)->some View {
        if fixed {content.clipped().contentShape(Rectangle())} else {content}
    }
}
