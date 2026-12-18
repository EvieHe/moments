import Foundation

enum NotebookBrowsePresentation:String,CaseIterable {
    case cards, fullScreen
}

/// Geometry is shared by the native scroll and the paper preview. No change
/// to stored artwork, page IDs, or the editor's gesture/transaction ownership.
enum NotebookBrowseGeometry {
    static let paperFraction: CGFloat = 0.706
    static func stride(_ width: CGFloat, reduced: Bool = false,presentation:NotebookBrowsePresentation = .cards) -> CGFloat {
        max(1, width * (presentation == .fullScreen ? 1:(reduced ? 0.755 : 0.658)))
    }
    /// The focused and incoming fixed sheets must have identical vertical
    /// placement while paging. Legacy scrollable paper keeps its top anchor.
    static func readerTop(height:CGFloat,paper:CGFloat,fixed:Bool) -> CGFloat {
        guard fixed,height.isFinite,paper.isFinite,paper>0 else { return 16 }
        let free=height-paper
        return max(16,min(free/2,free-41))
    }

    static func paperRect(in viewport: CGRect, extent: CGSize, pageCount:Int = 2,presentation:NotebookBrowsePresentation = .cards) -> CGRect {
        let size = paperSize(in: viewport.size, extent: extent, pageCount:pageCount,presentation:presentation)
        return CGRect(x: viewport.midX - size.width / 2, y: viewport.midY - size.height / 2,
                      width: size.width, height: size.height)
    }
    // Expand the safe-area coordinate space without moving its origin.
    // Flight geometry and the rail use the same physical screen rectangle.
    static func screenViewport(in bounds:CGRect,top:CGFloat,bottom:CGFloat,leading:CGFloat=0,trailing:CGFloat=0)->CGRect {
        CGRect(x:bounds.minX-leading,y:bounds.minY-top,
            width:max(1,bounds.width+leading+trailing),height:max(1,bounds.height+top+bottom))
    }

    // Reserve a stable footer before mounting the pager. Measured frames take
    // precedence. This fallback also handles opening a never-mounted page.
    static func viewport(in bounds: CGRect, stripHeight: CGFloat) -> CGRect {
        let top: CGFloat = 44 + 10
        let bottom: CGFloat = 52 + 10 + stripHeight
        return CGRect(x: bounds.minX, y: bounds.minY + top,
                      width: bounds.width, height: max(1, bounds.height - top - bottom))
    }
    static func paperSize(in viewport: CGSize, extent: CGSize, pageCount:Int = 2,presentation:NotebookBrowsePresentation = .cards) -> CGSize {
        let ratio = max(0.01, extent.width / max(1, extent.height))
        // A lone page needs no adjacent-page exposure. Restore its generous
        // reading width without changing the multi-page rail or aspect ratio.
        let fraction:CGFloat = presentation == .fullScreen ? 1:(pageCount == 1 ? 0.90:paperFraction)
        let verticalInset:CGFloat = presentation == .fullScreen ? 0:16
        let w = min(max(1, viewport.width * fraction), max(1, viewport.height - verticalInset) * ratio)
        return CGSize(width: w, height: w / ratio)
    }
    struct Projection {
        let offset: CGFloat
        let degrees: Double
        let scale: CGFloat
        let opacity: Double
        let depth: Double
        let light: CGFloat
        var perspectiveScale: CGFloat { 1000 / (1000 + 48 * light) }
    }
    static func projection(distance d: CGFloat, width: CGFloat, reduced: Bool,
                           focusWidth:CGFloat?=nil,pageWidth:CGFloat?=nil,
                           reading:CGFloat=0,reveal:CGFloat=1,presentation:NotebookBrowsePresentation = .cards) -> Projection {
        if presentation == .fullScreen {
            return Projection(offset:0,degrees:0,scale:1,opacity:abs(d)<1.5 ? 1:0,depth:-Double(abs(d)),light:0)
        }
        let a = abs(d), sign: CGFloat = d < 0 ? -1 : 1
        let u = min(a, 1)
        let read = min(1,max(0,reading))
        let appear = min(1,max(0,reveal))
        let e = sin(u * .pi / 2)*(1-read)
        let focus = max(1, focusWidth ?? width * paperFraction)
        let paper = max(1, pageWidth ?? width * paperFraction)
        // Equal-size sheets turn deeply. A much narrower adjacent portrait
        // stays more face-on so its exposed edge remains a useful tap target.
        let match = HomeVisualGeometry.phase(min(1,paper / focus), from: 0.75, to: 1)
        let angle = 20 + 28 * match
        let projected = paper * (0.83 - 0.21 * match)
        let rail = max(width * 0.48, (focus + projected) * 0.5 + width * 0.044)
        let pitch = rail + (width * 0.999 - rail) * read
        let shoulder = 0.052 * sin(.pi * u) * (1-read)
        let target = sign * (pitch * (u + shoulder) + max(0, a-1) * width * 0.24) * appear
        let edge = min(1, max(0, 3.05 - a))
        let fade = (1 - 0.22 * e) * edge * (a < 0.001 ? 1 : appear)
        return Projection(offset: reduced ? 0 : target - d * stride(width),
                          degrees: reduced ? 0 : Double(-sign * angle * e),
                          scale: reduced ? 1 : 1 - 0.17 * e,
                          opacity: reduced ? Double(edge) : Double(fade),
                          depth: -Double(a), light: reduced ? 0 : e)
    }

    static func artworkRadius(presentation:NotebookBrowsePresentation,shelfFlight:Bool)->CGFloat {
        if presentation == .fullScreen {return shelfFlight ? 0.8:1.8}
        return shelfFlight ? 1.5:3.4
    }

    // Release near the destination should not spend another whole swipe
    // duration travelling a handful of points. Both directions use one curve.
    static func settleDuration(offset:CGFloat,target:CGFloat,width:CGFloat)->Double {
        guard width.isFinite,width>0,offset.isFinite,target.isFinite else{return 0.22}
        let fraction=min(1,abs(target-offset)/width)
        return 0.105+0.175*Double(sqrt(fraction))
    }

    static func visibleIndices(position:CGFloat,count:Int)->Range<Int> {
        guard count>0,position.isFinite else{return 0..<0}
        let center=min(CGFloat(count-1),max(0,position))
        let lo=max(0,Int(floor(center))-5),hi=min(count,Int(ceil(center))+6)
        return lo..<hi
    }
    static func shouldMount(distance:CGFloat)->Bool { distance.isFinite && abs(distance)<3.05 }

    // Re-grabbing must not jump by the recognition threshold. The base
    // compensates for translation accumulated before gesture recognition.
    static func regrabBase(presentation:CGFloat,translation:CGFloat,travel:CGFloat=1)->CGFloat {
        presentation-translation/max(0.001,travel)
    }
    static func returnProgress(base:CGFloat,translation:CGFloat,travel:CGFloat=270)->CGFloat {
        min(1,max(0,base+translation/max(1,travel)))
    }
    static func shouldFinishReturn(progress:CGFloat,translation:CGSize,projected:CGSize)->Bool {
        let predicted=returnProgress(base:progress,translation:projected.height-translation.height)
        // A short gesture starting near the fully open state must not dismiss
        // even when a fast release produces a very large velocity projection.
        if progress>0.80 && -translation.height<44 {return false}
        if translation.height>12 && predicted>0.55 {return false}
        return progress<=0.58 || (translation.height < -20 && predicted<0.56) || readerReturn(translation:translation,projected:projected)
    }

    static func readerReturn(translation: CGSize, projected: CGSize) -> Bool {
        let up = -translation.height
        return up > abs(translation.width) * 1.4 &&
            (up >= 92 || (up >= 44 && -projected.height >= 190))
    }
}

/// Continuous damped spring. One state per browser, never per sticker.
/// Driving force is scroll velocity, not a new animation on page selection.
struct NotebookStickerSpring {
    var displacement: CGFloat = 0
    var velocity: CGFloat = 0

    /// Bounded underdamped spring in screen points. Velocity is the native
    /// scroll velocity, not page selection; zero input preserves the recoil.
    mutating func step(scrollVelocity: CGFloat, dt: CGFloat) {
        guard scrollVelocity.isFinite, dt.isFinite, dt > 0 else { return }
        let duration = min(dt, 0.05)
        let count = max(1, Int(ceil(duration / (1.0 / 120.0))))
        let h = duration / CGFloat(count)
        let target = 9 * tanh(-scrollVelocity / 750)
        for _ in 0..<count {
            velocity += (190 * (target - displacement) - 15 * velocity) * h
            displacement += velocity * h
            // At a physical limit discard only the outward velocity.
            if abs(displacement) > 10 {
                displacement = min(10, max(-10, displacement))
                if displacement * velocity > 0 { velocity = 0 }
            }
        }
        if abs(target) < 0.01 && abs(displacement) < 0.045 && abs(velocity) < 0.55 {
            displacement = 0; velocity = 0
        }
    }
    var settled: Bool { displacement == 0 && velocity == 0 }

    /// The same pose for CA's prepared layers and SwiftUI's live fallback.
    /// Loose stickers lag more; a photo's lower weight gives a heavier feel.
    static func offset(_ d: CGFloat, weight: CGFloat) -> CGSize {
        CGSize(width: d * weight * 1.05, height: -abs(d) * weight * 0.10)
    }
    static func rotation(_ d: CGFloat, weight: CGFloat, order: Int) -> Double {
        let variation = 0.46 + CGFloat(max(0,order) % 3) * 0.055
        return Double(-d * weight * variation)
    }
}

/// Page indices, never file paths or dates. Keep the working set independent
/// of notebook length and round only when committing a scrub.
enum NotebookStripGeometry {
    static let pitch: CGFloat = 27
    static func height(viewport: CGSize, count: Int, density: Int) -> CGFloat {
        count > 1 && density == 1 && viewport.height >= 510 && viewport.width >= 280 ? 46 : 0
    }

    static func position(from start: CGFloat, translation: CGFloat, count: Int) -> CGFloat {
        guard count > 0, start.isFinite, translation.isFinite else { return 0 }
        return min(CGFloat(count-1),max(0,start - translation / pitch))
    }

    static func range(around position: CGFloat, count: Int) -> Range<Int> {
        guard count > 0, position.isFinite else { return 0..<0 }
        let middle = Int(min(CGFloat(count-1),max(0,position)).rounded())
        return max(0,middle-6)..<min(count,middle+7)
    }
}
