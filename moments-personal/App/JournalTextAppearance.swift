import SwiftUI
import UIKit

struct JournalTextAppearance:Codable,Equatable {
    var stroke:Double=0
    var strokeColor:JournalRGB?=nil
    var shadow:Double=0
    var corner:Double=0
    var padding:Double=0
    var opacity:Double=1
    // Optional fields preserve legacy Codable manifests.
    var glyphOpacity:Double?=nil
    var strokeOpacity:Double?=nil
    var strokeEnabled:Bool?=nil
    var shadowColor:JournalRGB?=nil
    var shadowOpacity:Double?=nil
    var shadowDistance:Double?=nil
    var shadowAngle:Double?=nil
    var shadowEnabled:Bool?=nil
    var glowColor:JournalRGB?=nil
    var glowOpacity:Double?=nil
    var glowWidth:Double?=nil
    var glowBlur:Double?=nil
    var glowEnabled:Bool?=nil
    var backgroundEnabled:Bool?=nil
    var valid:Bool {
        stroke.isFinite && (0...3).contains(stroke) && (strokeColor?.valid ?? true) &&
        shadow.isFinite && (0...8).contains(shadow) &&
        corner.isFinite && (0...24).contains(corner) &&
        padding.isFinite && (0...16).contains(padding) &&
        opacity.isFinite && (0...1).contains(opacity) &&
        [glyphOpacity,strokeOpacity,shadowOpacity,glowOpacity].allSatisfy { $0.map { $0.isFinite && (0...1).contains($0) } ?? true } &&
        [shadowDistance,glowWidth,glowBlur].allSatisfy { $0.map { $0.isFinite && (0...24).contains($0) } ?? true } &&
        (shadowAngle.map { $0.isFinite && (0...360).contains($0) } ?? true) &&
        (shadowColor?.valid ?? true) && (glowColor?.valid ?? true)
    }
    var nonNeutral:Self?{self == .init() ? nil:self}
    var hasStroke: Bool { strokeEnabled ?? (stroke > 0) }
    var activeStroke:Double { hasStroke ? stroke : 0 }
    var activeShadow:Double { shadowEnabled == false ? 0:shadow }
    var hasShadow:Bool { shadowEnabled ?? (shadow>0) }
    var activeGlow:Double { glowEnabled == true ? glowSpread+glowRadius*2:0 }
    var extent:Double { max(max(activeStroke,hasShadow ? activeShadow*2+(shadowDistance ?? 0):0),activeGlow)+(backgroundEnabled == false ? 0:padding) }
    // Explicit text needs room for the outlined glyph *and* its shadow.
    // Keep the legacy extent unchanged for old template geometry.
    var explicitExtent:Double {
        let outline=activeStroke
        let shadow=hasShadow ? outline+activeShadow*3+(shadowDistance ?? 0):0
        let glow=glowEnabled == true ? glowSpread+glowRadius*3:0
        return max(extent,max(max(outline,shadow),max(glow,backgroundEnabled == false ? 0:padding)))
    }
    /// A hard shadow still draws at radius zero. Explicitly enabled glow
    /// with either dimension zero keeps the other dimension independently.
    var glowSpread: Double { glowWidth ?? 2 }
    var glowRadius: Double { glowBlur ?? 3 }

    var shadowOffset:CGSize {
        let radians=(shadowAngle ?? 90)*Double.pi/180
        let distance=shadowDistance ?? shadow/2
        return CGSize(width:cos(radians)*distance,height:sin(radians)*distance)
    }
}

extension PersonalLayer {
    var textEffects:JournalTextAppearance {textAppearance ?? .init()}
    mutating func changeTextEffects(_ change:(inout JournalTextAppearance)->Void) {
        guard isText else{return}
        var value=textEffects;change(&value)
        if value.valid {textAppearance=value.nonNeutral}
    }
}

/// A recipe owns appearance only. The layer's layout, transform, identity
/// and brush history are independent of the selected preset.
enum JournalTextPreset: String, CaseIterable {
    case plain = "Plain"
    case editorial = "Editorial"
    case date = "Date"
    case handwritten = "Handwritten"
    case paperLabel = "Paper label"
    case photoTitle = "Photo title"
    case softLabel = "Soft label"

    func apply(to layer: PersonalLayer) -> PersonalLayer {
        var styled = layer
        styled.typeface = switch self {
        case .plain, .photoTitle: .system
        case .editorial, .paperLabel, .softLabel: .serif
        case .date: .mono
        case .handwritten: .handwritten
        }
        styled.fontPostScriptName = nil
        styled.ink = .black
        styled.customInk = self == .photoTitle || self == .softLabel ? JournalRGB(r: 1, g: 0.98, b: 0.94) : nil
        styled.bold = self == .editorial
        styled.italic = self == .handwritten
        styled.underlined = false
        styled.struckThrough = false
        styled.textBackground = switch self {
        case .paperLabel: JournalRGB(r: 0.92, g: 0.87, b: 0.76)
        case .softLabel: JournalRGB(r: 0.42, g: 0.48, b: 0.37)
        default: nil
        }
        styled.highlight = nil
        styled.textAppearance = nil
        if self == .paperLabel || self == .softLabel {
            let size = styled.noteSize
            styled.changeTextEffects {
                $0.backgroundEnabled = true
                $0.padding = min(8, size * 0.25)
                $0.corner = self == .softLabel ? min(24, size * 0.7) : min(8, size * 0.25)
            }
        }
        if self == .photoTitle {
            styled.changeTextEffects {
                $0.shadowEnabled = true
                $0.shadow = 3
                $0.shadowOpacity = 0.4
            }
        }
        return styled
    }

    func preview(of layer: PersonalLayer, sample: String) -> PersonalLayer {
        var preview = apply(to: layer)
        // A short specimen keeps the card legible even when the original
        // text is very long, vertical, or completely erased on the paper.
        preview.content = String(sample.prefix(16))
        preview.textMask = nil
        preview.verticalText = false
        preview.lineSpacing = nil
        preview.letterSpacing = nil
        return preview
    }
}

/// All displayed typography shares the same background and geometric margins.
/// Editing keeps the original text field and its insertion cursor.
struct JournalTextBackground:ViewModifier {
    let layer:PersonalLayer
    let unit:CGFloat
    var showArtwork=false
    var grade:ArtStudioColorGrade?=nil
    func body(content:Content)->some View {
        let style=layer.textEffects
        let factor=unit*layer.displayScale
        let color=style.backgroundEnabled == false ? Color.clear:layer.textBackground?.color ?? .clear
        let background=grade?.transformedColor(color) ?? color
        content
            .padding((style.backgroundEnabled == false ? 0:style.padding)*factor)
            .background {
                if !showArtwork {
                    RoundedRectangle(cornerRadius:style.corner*factor)
                        .fill(background.opacity(style.opacity))
                }
            }
            .padding((style.extent-(style.backgroundEnabled == false ? 0:style.padding))*factor)
    }
}
struct JournalStyledText:View {
    let layer:PersonalLayer
    let unit:CGFloat
    private var factor:CGFloat {unit*layer.displayScale}
    private var effects:JournalTextAppearance {layer.textEffects}
    private func glyph(_ color:Color)->some View {
        Text(layer.content ?? "")
            .underline(layer.underlined == true)
            .strikethrough(layer.struckThrough == true)
            .tracking((layer.letterSpacing ?? 0)*factor)
            .font(layer.noteFont(size:layer.noteSize*factor))
            .foregroundStyle(color)
            .lineSpacing((layer.lineSpacing ?? 0)*factor)
            .multilineTextAlignment(layer.noteTextAlignment)
            .fixedSize(horizontal:layer.explicitTextLines == true,vertical:true)
            .frame(maxWidth:.infinity,alignment:layer.noteTextAlignment == .leading ? .leading:layer.noteTextAlignment == .trailing ? .trailing:.center)
    }
    var body:some View {
        ZStack {
            if effects.activeStroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph((effects.strokeColor?.color ?? .white).opacity(effects.strokeOpacity ?? 1))
                        .offset(x:cos(angle)*effects.activeStroke*factor,y:sin(angle)*effects.activeStroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer.noteColor.opacity(effects.glyphOpacity ?? 1))
        }
        .shadow(color:effects.activeGlow>0 ? (effects.glowColor?.color ?? .white).opacity(effects.glowOpacity ?? 0.6):.clear,radius:effects.activeGlow*factor/2)
        .shadow(color:effects.hasShadow ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
        .background(layer.highlight?.color.opacity(0.35) ?? .clear)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}

struct JournalSpecialStyledText:View {
    let layer:PersonalLayer
    let unit:CGFloat
    private var factor:CGFloat {unit*layer.displayScale}
    private var effects:JournalTextAppearance {layer.textEffects}
    @ViewBuilder private func glyph(_ value:PersonalLayer)->some View {
        if value.compositionTextCurve != nil {
            CompositionArcTextArt(layer:value,unit:unit,rendersBackground:false)
        } else {
            JournalCompactTextArt(layer:value,unit:unit,rendersBackground:false)
        }
    }
    private var outline:PersonalLayer {
        var next=layer
        next.customInk=effects.strokeColor ?? JournalRGB(r:1,g:1,b:1)
        return next
    }
    var body:some View {
        ZStack {
            if effects.activeStroke>0 {
                ForEach(0..<8,id:\.self){index in
                    let angle=Double(index)*Double.pi/4
                    glyph(outline).opacity(effects.strokeOpacity ?? 1)
                        .offset(x:CGFloat(Foundation.cos(angle))*effects.activeStroke*factor,
                                y:CGFloat(Foundation.sin(angle))*effects.activeStroke*factor)
                        .accessibilityHidden(true)
                }
            }
            glyph(layer).opacity(effects.glyphOpacity ?? 1)
        }
        .shadow(color:effects.activeGlow>0 ? (effects.glowColor?.color ?? .white).opacity(effects.glowOpacity ?? 0.6):.clear,radius:effects.activeGlow*factor/2)
        .shadow(color:effects.hasShadow ? (effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28):.clear,radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,y:effects.shadowOffset.height*factor)
        .modifier(JournalTextBackground(layer:layer,unit:unit))
    }
}


/// Build the silhouette of aligned text rows (or columns) before rounding.
/// This avoids both double alpha and sharp re-entrant corners between rows.
enum JournalTextBackgroundGeometry {
    static func path(rectangles:[CGRect],radius:CGFloat,vertical:Bool)->CGPath {
        let rects=rectangles.filter{!$0.isEmpty && !$0.isNull}.map { r in
            vertical ? CGRect(x:r.minY,y:r.minX,width:r.height,height:r.width):r
        }
        let result=CGMutablePath()
        // Bound the work for unusually long notes. The fallback is still a
        // single union fill; typical titles/notes use the rounded silhouette.
        if rects.count>128 {
            for r in rects {
                let corner=min(max(0,radius),min(r.width,r.height)/2)
                result.addRoundedRect(in:r,cornerWidth:corner,cornerHeight:corner)
            }
        } else {
            let ys=Array(Set(rects.flatMap{[$0.minY,$0.maxY]})).sorted()
            var slabs:[CGRect]=[]
            func flush() {
                guard let first=slabs.first,let last=slabs.last else{return}
                var vertices:[CGPoint]=[CGPoint(x:first.minX,y:first.minY)]
                var edge=first.minX
                for slab in slabs {
                    if abs(edge-slab.minX)>0.0001 {
                        vertices.append(CGPoint(x:edge,y:slab.minY))
                        vertices.append(CGPoint(x:slab.minX,y:slab.minY))
                    }
                    edge=slab.minX
                }
                vertices.append(CGPoint(x:last.minX,y:last.maxY))
                vertices.append(CGPoint(x:last.maxX,y:last.maxY))
                edge=last.maxX
                for slab in slabs.reversed() {
                    if abs(edge-slab.maxX)>0.0001 {
                        vertices.append(CGPoint(x:edge,y:slab.maxY))
                        vertices.append(CGPoint(x:slab.maxX,y:slab.maxY))
                    }
                    edge=slab.maxX
                }
                vertices.append(CGPoint(x:first.maxX,y:first.minY))
                addRounded(vertices,to:result,radius:radius)
                slabs.removeAll(keepingCapacity:true)
            }
            if ys.count>1 {
                for i in 0..<(ys.count-1) {
                    let y=ys[i],bottom=ys[i+1]
                    guard bottom-y>0.0001 else{continue}
                    let middle=(y+bottom)/2
                    let active=rects.filter{$0.minY<=middle && $0.maxY>=middle}
                    guard let left=active.map(\.minX).min(),let right=active.map(\.maxX).max() else {flush();continue}
                    let next=CGRect(x:left,y:y,width:right-left,height:bottom-y)
                    if let last=slabs.last {
                        // Do not join two labels that only touch at a point,
                        // or whose horizontal intervals do not meet.
                        if min(last.maxX,next.maxX)-max(last.minX,next.minX)<=0.0001 {
                            flush()
                        } else if abs(last.minX-next.minX)<0.0001 && abs(last.maxX-next.maxX)<0.0001 {
                            slabs[slabs.count-1]=last.union(next)
                            continue
                        }
                    }
                    slabs.append(next)
                }
            }
            flush()
        }
        guard vertical else{return result}
        var transpose=CGAffineTransform(a:0,b:1,c:1,d:0,tx:0,ty:0)
        return result.copy(using:&transpose) ?? result
    }
    private static func addRounded(_ rawVertices:[CGPoint],to path:CGMutablePath,radius:CGFloat) {
        // A sweep may emit coincident or straight-through vertices.
        // Remove them so a tiny intermediate edge cannot limit a real corner.
        var vertices:[CGPoint]=[]
        for p in rawVertices {
            if let last=vertices.last,hypot(p.x-last.x,p.y-last.y)<0.0001 {continue}
            vertices.append(p)
        }
        if let first=vertices.first,let last=vertices.last,vertices.count>1,
           hypot(first.x-last.x,first.y-last.y)<0.0001 {vertices.removeLast()}
        guard vertices.count>=3 else{return}
        let source=vertices
        vertices=source.indices.compactMap { index in
            let p=source[(index+source.count-1)%source.count]
            let c=source[index],n=source[(index+1)%source.count]
            let a=CGPoint(x:c.x-p.x,y:c.y-p.y),b=CGPoint(x:n.x-c.x,y:n.y-c.y)
            let cross=a.x*b.y-a.y*b.x,dot=a.x*b.x+a.y*b.y
            return abs(cross)<0.0001 && dot>=0 ? nil:c
        }
        guard vertices.count>=3 else{return}
        func point(_ from:CGPoint,toward to:CGPoint,distance:CGFloat)->CGPoint {
            let length=hypot(to.x-from.x,to.y-from.y)
            guard length>0.0001 else{return from}
            return CGPoint(x:from.x+(to.x-from.x)*distance/length,y:from.y+(to.y-from.y)*distance/length)
        }
        for i in vertices.indices {
            let current=vertices[i],previous=vertices[(i+vertices.count-1)%vertices.count],next=vertices[(i+1)%vertices.count]
            let r=min(max(0,radius),min(hypot(current.x-previous.x,current.y-previous.y),hypot(current.x-next.x,current.y-next.y))/2)
            let start=point(current,toward:previous,distance:r),end=point(current,toward:next,distance:r)
            if i==0 {path.move(to:start)} else {path.addLine(to:start)}
            path.addQuadCurve(to:end,control:current)
        }
        path.closeSubpath()
    }
}

/// Explicit-line text shares its measured glyph layout with the object's bounds.
/// Effects are composed locally, before the common non-destructive text mask.
struct JournalExplicitTextArt:View {
    let layer:PersonalLayer
    let unit:CGFloat

    private func drawGlyphs(in context:GraphicsContext,layout:JournalTextMetrics.ExplicitLayout,
                            factor:CGFloat,fill:UIColor,stroke:UIColor?=nil,width:Double=0,
                            outlineOnly:Bool=false) {
        let effects=layer.textEffects
        context.withCGContext { cg in
            cg.saveGState()
            cg.scaleBy(x:factor,y:factor)
            cg.translateBy(x:effects.explicitExtent,y:effects.explicitExtent)
            UIGraphicsPushContext(cg)
            defer { UIGraphicsPopContext();cg.restoreGState() }
            var attributes:[NSAttributedString.Key:Any]=[
                .font:layout.font,.kern:layer.letterSpacing ?? 0,
                .foregroundColor:fill,
                .underlineStyle:layer.underlined == true ? NSUnderlineStyle.single.rawValue:0,
                .strikethroughStyle:layer.struckThrough == true ? NSUnderlineStyle.single.rawValue:0
            ]
            if let stroke,width>0 {
                attributes[.strokeColor]=stroke
                attributes[.strokeWidth]=(outlineOnly ? 100.0:-100.0)*width/max(1,Double(layout.font.pointSize))
                if outlineOnly {attributes[.underlineStyle]=0;attributes[.strikethroughStyle]=0}
            }
            for run in layout.runs where !run.text.isEmpty {
                if run.rotated {
                    cg.saveGState()
                    cg.translateBy(x:run.origin.x,y:run.origin.y)
                    cg.rotate(by:.pi/2)
                    (run.text as NSString).draw(at:.zero,withAttributes:attributes)
                    cg.restoreGState()
                } else {
                    (run.text as NSString).draw(at:run.origin,withAttributes:attributes)
                }
            }
        }
    }

    var body:some View {
        let factor=unit*layer.displayScale
        let effects=layer.textEffects
        let layout=JournalTextMetrics.explicitLayout(layer)
        Canvas { context,_ in
            context.withCGContext { cg in
                cg.saveGState()
                cg.scaleBy(x:factor,y:factor)
                cg.translateBy(x:effects.explicitExtent,y:effects.explicitExtent)
                defer {cg.restoreGState()}
                if effects.backgroundEnabled != false,let color=layer.textBackground {
                    let rectangles=layout.lines.compactMap { $0.backgroundRect?.insetBy(dx:-effects.padding,dy:-effects.padding) }
                    cg.addPath(JournalTextBackgroundGeometry.path(rectangles:rectangles,radius:effects.corner,vertical:layer.verticalText == true))
                    cg.setFillColor(UIColor(color.color).withAlphaComponent(effects.opacity).cgColor)
                    cg.fillPath()
                }
                if let highlight=layer.highlight {
                    cg.setFillColor(UIColor(highlight.color).withAlphaComponent(0.35).cgColor)
                    for line in layout.lines where !line.text.isEmpty {cg.fill(line.rect)}
                }
            }
            // Effects use an opaque glyph silhouette, not the already
            // attenuated fill. Draw only the shadow so the source glyph
            // cannot double-blend or change independent opacity controls.
            if effects.hasShadow,(effects.shadowOpacity ?? 0.28)>0 {
                var shadow=context
                shadow.addFilter(.shadow(color:(effects.shadowColor?.color ?? .black).opacity(effects.shadowOpacity ?? 0.28),
                    radius:effects.activeShadow*factor/2,x:effects.shadowOffset.width*factor,
                    y:effects.shadowOffset.height*factor,options:.shadowOnly))
                shadow.drawLayer { source in
                    drawGlyphs(in:source,layout:layout,factor:factor,fill:.white,
                        stroke:.white,width:effects.activeStroke)
                }
            }
            if effects.activeGlow>0,(effects.glowOpacity ?? 0.6)>0 {
                context.drawLayer { glow in
                    var effect=glow
                    effect.addFilter(.shadow(color:(effects.glowColor?.color ?? .white).opacity(effects.glowOpacity ?? 0.6),
                        radius:effects.glowRadius*factor,options:.shadowOnly))
                    effect.drawLayer { source in
                        drawGlyphs(in:source,layout:layout,factor:factor,fill:.white,
                            stroke:.white,width:effects.glowSpread)
                    }
                    // Outer glow must not turn transparent glyph interiors
                    // into a second opaque text fill.
                    glow.blendMode = .destinationOut
                    glow.drawLayer { source in
                        drawGlyphs(in:source,layout:layout,factor:factor,fill:.white)
                    }
                }
            }
            let ink=UIColor(layer.noteColor).withAlphaComponent(effects.glyphOpacity ?? 1)
            let outline=UIColor(effects.strokeColor?.color ?? .white).withAlphaComponent(effects.strokeOpacity ?? 1)
            if effects.activeStroke>0 {
                drawGlyphs(in:context,layout:layout,factor:factor,fill:.clear,
                    stroke:outline,width:effects.activeStroke,outlineOnly:true)
            }
            drawGlyphs(in:context,layout:layout,factor:factor,fill:ink)
        }
        .frame(width:(layout.size.width+effects.explicitExtent*2)*factor,height:(layout.size.height+effects.explicitExtent*2)*factor)
        .accessibilityElement(children:.ignore)
        .accessibilityLabel(layer.content ?? "")
        .accessibilityAddTraits(.isStaticText)
    }
}

/// One non-destructive brush command in the element's unscaled, unrotated
/// center-relative logical coordinate system. It is a value, not shared art.
struct JournalTextMaskStroke:Codable,Equatable {
    var points:[LayerPoint]
    var radius:Double
    var hardness:Double
    var restore:Bool
    static let maxPoints=2048
    static let maxStrokes=1024
    // Keep the previous worst-case point budget (256 × 2048). Typical
    // short strokes get more room without quadrupling manifest size.
    static let maxTotalPoints=256*2048
    static func remainingPoints(_ strokes:[Self])->Int {
        max(0,maxTotalPoints-strokes.reduce(0){$0+$1.points.count})
    }
    static func canStart(_ strokes:[Self])->Bool {
        strokes.count<maxStrokes && remainingPoints(strokes)>=16
    }
    static func validHistory(_ strokes:[Self])->Bool {
        strokes.count<=maxStrokes &&
        strokes.reduce(0){$0+$1.points.count}<=maxTotalPoints &&
        strokes.allSatisfy(\.valid)
    }
    func drawFeather(radius: CGFloat, _ draw: (CGFloat, Double) -> Void) {
        if hardness >= 0.999 {
            draw(radius * 2, 1)
            return
        }
        // Each nested ring adds 1/16 total coverage over the wider rings.
        // Both renderers must use the exact same widths and coverage.
        for ring in 0..<16 {
            let progress = Double(ring + 1) / 16
            let width = max(0.04, radius * 2 * (1 - (1 - hardness) * progress))
            draw(width, 1 / Double(16 - ring))
        }
    }

    /// A hard restore that covers every corner restores the entire current
    /// element, regardless of the previous strokes. Keep history unchanged:
    /// a later text/style change may enlarge the canvas and reveal old masks.
    func restoresEntireCanvas(size:CGSize,factor:CGFloat)->Bool {
        guard restore,hardness >= 0.999,valid,factor.isFinite,factor>0,
              size.width.isFinite,size.height.isFinite,size.width>0,size.height>0 else{return false}
        let halfWidth=Double(size.width/factor)/2
        let halfHeight=Double(size.height/factor)/2
        // One render-point of safety avoids a partially antialiased edge.
        let innerRadius=radius-Double(1/factor)
        guard innerRadius>0 else{return false}
        return points.contains { point in
            hypot(abs(point.x)+halfWidth,abs(point.y)+halfHeight)<=innerRadius
        }
    }

    var valid:Bool {
        !points.isEmpty && points.count<=Self.maxPoints &&
        radius.isFinite && (0.1...500).contains(radius) &&
        hardness.isFinite && (0...1).contains(hardness) &&
        points.allSatisfy { $0.x.isFinite && $0.y.isFinite && abs($0.x)<=20_000 && abs($0.y)<=20_000 }
    }
    @discardableResult mutating func append(_ point:LayerPoint, force:Bool=false,pointLimit:Int=Self.maxPoints)->Bool {
        guard point.x.isFinite,point.y.isFinite,abs(point.x)<=20_000,abs(point.y)<=20_000 else{return false}
        if let last=points.last {
            let distance=hypot(last.x-point.x,last.y-point.y)
            if distance==0 || (!force && distance<max(0.1,radius*0.12)) {return false}
        }
        let limit=min(Self.maxPoints,max(3,pointLimit))
        if points.count>=limit {
            // Only remove non-neighboring interior samples with the lowest
            // geometric error; retain both endpoints and preferentially
            // preserve corners instead of dropping every other point.
            var candidates:[(Int,Double)]=[]
            for index in stride(from:1,to:points.count-1,by:2) {
                let a=points[index-1],b=points[index],c=points[index+1]
                let dx=c.x-a.x,dy=c.y-a.y
                let length=dx*dx+dy*dy
                let projection=(b.x-a.x)*dx+(b.y-a.y)*dy
                let t:Double=length>0 ? min(1,max(0,projection/length)):0
                let ex=b.x-a.x-t*dx,ey=b.y-a.y-t*dy
                candidates.append((index,hypot(ex,ey)))
            }
            candidates.sort { $0.1 == $1.1 ? $0.0<$1.0 : $0.1<$1.1 }
            let remove=Set(candidates.prefix(max(1,candidates.count/2)).map{$0.0})
            points=points.enumerated().compactMap{remove.contains($0.offset) ? nil:$0.element}
        }
        points.append(point)
        return true
    }
}

// Geometry is cached in element-local coordinates, so moving, scaling and
// changing text does not rebuild every recorded polyline. Exact point checks
// make the hash an optimization only, never a source of mask identity.
private enum JournalTextMaskGeometryCache {
    final class Entry {
        let points:[LayerPoint]
        let path:Path
        let bounds:CGRect
        let first:CGPoint
        init(_ points:[LayerPoint]) {
            self.points=points
            let first=CGPoint(x:points[0].x,y:points[0].y)
            self.first=first
            var path=Path()
            path.move(to:first)
            var minX=first.x,maxX=first.x,minY=first.y,maxY=first.y
            for point in points.dropFirst() {
                let p=CGPoint(x:point.x,y:point.y)
                path.addLine(to:p)
                minX=min(minX,p.x);maxX=max(maxX,p.x)
                minY=min(minY,p.y);maxY=max(maxY,p.y)
            }
            self.path=path
            bounds=CGRect(x:minX,y:minY,width:maxX-minX,height:maxY-minY)
        }
    }
    private static let cache:NSCache<NSNumber,Entry> = {
        let cache=NSCache<NSNumber,Entry>()
        cache.countLimit=512;cache.totalCostLimit=8*1024*1024
        return cache
    }()
    static func geometry(_ stroke:JournalTextMaskStroke)->Entry? {
        guard stroke.valid else{return nil}
        var h=Hasher()
        for p in stroke.points {h.combine(p.x);h.combine(p.y)}
        let key=NSNumber(value:h.finalize())
        if let entry=cache.object(forKey:key),entry.points==stroke.points{return entry}
        let entry=Entry(stroke.points)
        cache.setObject(entry,forKey:key,cost:stroke.points.count*48+128)
        return entry
    }
}

/// Screen-only raster of the immutable history before the current stroke.
/// The stored strokes remain the source of truth. Export/reader rendering
/// keeps the original vector path; a failed or oversized cache falls back.
/// Cached pixels and the exact prefix are both bounded by NSCache cost.
enum JournalTextMaskPrefixCache {
    private final class Entry:NSObject {
        let strokes:[JournalTextMaskStroke]
        let size:CGSize
        let factor:CGFloat
        let image:CGImage
        init(strokes:[JournalTextMaskStroke],size:CGSize,factor:CGFloat,image:CGImage) {
            self.strokes=strokes;self.size=size;self.factor=factor;self.image=image
        }
    }
    private static let cache:NSCache<NSString,Entry> = {
        let cache=NSCache<NSString,Entry>()
        cache.countLimit=4;cache.totalCostLimit=24*1024*1024
        return cache
    }()
    static func image(strokes:[JournalTextMaskStroke],size:CGSize,factor:CGFloat,displayScale:CGFloat)->CGImage? {
        guard strokes.count>=8, size.width.isFinite,size.height.isFinite,
              size.width>0,size.height>0,factor.isFinite,factor>0,
              displayScale.isFinite,displayScale>0 else{return nil}
        let scale=min(3,max(1,displayScale))
        let pixelWidth=ceil(size.width*scale),pixelHeight=ceil(size.height*scale)
        guard pixelWidth<=2048,pixelHeight<=2048,pixelWidth*pixelHeight<=1_500_000 else{return nil}
        let width=Int(pixelWidth),height=Int(pixelHeight)
        // A cache key is only a lookup hint. Exact ordered command equality
        // still guards both complete and incrementally extended masks.
        func key(_ commands:[JournalTextMaskStroke])->NSString {
            var hash=Hasher()
            hash.combine(commands.count)
            for stroke in [commands.first,commands.last].compactMap({$0}) {
                hash.combine(stroke.radius);hash.combine(stroke.hardness);hash.combine(stroke.restore)
                for point in stroke.points {hash.combine(point.x);hash.combine(point.y)}
            }
            return "\(width)x\(height)|\(size.width)|\(size.height)|\(factor)|\(hash.finalize())" as NSString
        }
        let cacheKey=key(strokes)
        if let entry=cache.object(forKey:cacheKey),entry.size==size,entry.factor==factor,entry.strokes==strokes{return entry.image}
        guard let cg=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        var commands=strokes[...]
        // The previous brush prefix is normally already rasterized. Copy its
        // pixels before installing the top-left coordinate transform and
        // replay only the next immutable command. Undo/edit/resize falls
        // back to full replay if exact history or dimensions do not match.
        var reused=false
        if strokes.count>8 {
            let prefix=Array(strokes.dropLast())
            if let entry=cache.object(forKey:key(prefix)),entry.size==size,entry.factor==factor,entry.strokes==prefix {
                cg.setBlendMode(.copy)
                cg.draw(entry.image,in:CGRect(x:0,y:0,width:width,height:height))
                cg.setBlendMode(.normal)
                commands=strokes.suffix(1)
                reused=true
            }
        }
        cg.translateBy(x:0,y:CGFloat(height))
        cg.scaleBy(x:CGFloat(width)/size.width,y:-CGFloat(height)/size.height)
        if !reused {
            cg.setFillColor(UIColor.white.cgColor)
            cg.fill(CGRect(origin:.zero,size:size))
        }
        let transform=CGAffineTransform(a:factor,b:0,c:0,d:factor,tx:size.width/2,ty:size.height/2)
        let visible=CGRect(origin:.zero,size:size)
        for stroke in commands {
            guard let geometry=JournalTextMaskGeometryCache.geometry(stroke) else{continue}
            let radius=stroke.radius*factor
            guard geometry.bounds.applying(transform).insetBy(dx:-radius-1,dy:-radius-1).intersects(visible) else{continue}
            let path=geometry.path.applying(transform).cgPath
            let first=geometry.first.applying(transform)
            cg.saveGState()
            cg.setBlendMode(stroke.restore ? .normal:.destinationOut)
            func draw(_ width:CGFloat,_ alpha:Double) {
                let color=CGColor(gray:1,alpha:alpha)
                if geometry.points.count>1 {
                    cg.setStrokeColor(color);cg.setLineWidth(width)
                    cg.setLineCap(.round);cg.setLineJoin(.round)
                    cg.addPath(path);cg.strokePath()
                } else {
                    cg.setFillColor(color)
                    cg.fillEllipse(in:CGRect(x:first.x-width/2,y:first.y-width/2,width:width,height:width))
                }
            }
            if stroke.hardness >= 0.999 {
                stroke.drawFeather(radius: radius, draw)
            } else {
                // Apply the soft brush as one operation to mask history.
                cg.beginTransparencyLayer(auxiliaryInfo: nil)
                cg.setBlendMode(.normal)
                stroke.drawFeather(radius: radius, draw)
                cg.endTransparencyLayer()
            }
            cg.restoreGState()
        }
        guard let image=cg.makeImage() else{return nil}
        let cost=width*height*4+strokes.reduce(0){$0+$1.points.count*32+128}
        if cost<=8*1024*1024 {
            cache.setObject(Entry(strokes:strokes,size:size,factor:factor,image:image),forKey:cacheKey,cost:cost)
        }
        return image
    }
}

struct JournalTextAlphaMask:View {
    let strokes:[JournalTextMaskStroke]
    let factor:CGFloat
    var cacheHistory=false
    @Environment(\.displayScale) private var displayScale
    var body:some View {
        Canvas { context,size in
            context.drawLayer { canvas in
                var commands=strokes[...]
                let visible=CGRect(origin:.zero,size:size)
                if cacheHistory,strokes.count>=9,
                   let image=JournalTextMaskPrefixCache.image(strokes:Array(strokes.dropLast()),size:size,factor:factor,displayScale:displayScale) {
                    canvas.draw(Image(decorative:image,scale:1),in:visible)
                    commands=strokes.suffix(1)
                } else {
                    canvas.fill(Path(visible),with:.color(.white))
                }
                let transform=CGAffineTransform(a:factor,b:0,c:0,d:factor,tx:size.width/2,ty:size.height/2)
                for stroke in commands {
                    guard let geometry=JournalTextMaskGeometryCache.geometry(stroke) else{continue}
                    let radius=stroke.radius*factor
                    // Cull only for this render; keep off-bounds paths in the
                    // model for future text edits or a larger background.
                    let bounds=geometry.bounds.applying(transform).insetBy(dx:-radius-1,dy:-radius-1)
                    guard bounds.intersects(visible) else{continue}
                    canvas.blendMode=stroke.restore ? .normal:.destinationOut
                    let first=geometry.first.applying(transform)
                    let path=geometry.path.applying(transform)
                    // One isolated brush alpha per stroke. Repeated samples
                    // inside a single stroke do not turn a soft edge opaque.
                    canvas.drawLayer { brush in
                        brush.blendMode = .normal
                        func draw(width:CGFloat,alpha:Double) {
                            let color=Color.white.opacity(alpha)
                            if geometry.points.count>1 {
                                brush.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
                            } else {
                                brush.fill(Path(ellipseIn:CGRect(x:first.x-width/2,y:first.y-width/2,width:width,height:width)),with:.color(color))
                            }
                        }
                        stroke.drawFeather(radius: radius) { width, alpha in
                            draw(width: width, alpha: alpha)
                        }
                    }
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

extension PersonalLayer {
    var eraserHistory:[JournalTextMaskStroke]? {
        get {if isText {return textMask};if isSticker {return stickerMask};return elementMask}
        set {if isText {textMask=newValue} else if isSticker {stickerMask=newValue} else if supportsElementMask {elementMask=newValue}}
    }
    func eraserFactor(unit:CGFloat)->CGFloat {
        if isSticker || supportsElementMask {
            let size=logicalSize()
            return unit*max(size.width,size.height)/108.8
        }
        return unit*displayScale
    }
    func eraserLocalPoint(_ point:CGPoint,center:CGPoint,unit:CGFloat)->LayerPoint {
        let factor=max(0.001,eraserFactor(unit:unit))
        let radians: Double = Double(angle) * .pi / 180.0
        let x = Double((point.x - center.x) / factor)
        let y = Double((point.y - center.y) / factor)
        let cosAngle: Double = cos(radians)
        let sinAngle: Double = sin(radians)
        let localX = x * cosAngle + y * sinAngle
        let localY = -x * sinAngle + y * cosAngle
        return LayerPoint(x:isSticker && flippedX == true ? -localX:localX,
                          y:isSticker && flippedY == true ? -localY:localY)
    }
}

struct JournalTextMaskModifier:ViewModifier {
    let layer:PersonalLayer
    let unit:CGFloat
    var cacheHistory=false
    @ViewBuilder func body(content:Content)->some View {
        let size=layer.logicalSize()
        let canvas=CGSize(width:size.width*unit,height:size.height*unit)
        let factor=layer.eraserFactor(unit:unit)
        if let strokes=layer.eraserHistory,!strokes.isEmpty,
           strokes.last?.restoresEntireCanvas(size:canvas,factor:factor) != true {
            content.mask(JournalTextAlphaMask(strokes:strokes,factor:factor,cacheHistory:cacheHistory)
                .scaleEffect(x:layer.isSticker && layer.flippedX == true ? -1:1,y:layer.isSticker && layer.flippedY == true ? -1:1))
        } else {content}
    }
}

/// Brush feedback is transient screen geometry, not a second mask or history.
enum JournalEraserFeedback {
    static func point(_ point:LayerPoint,target:PersonalLayer,center:CGPoint,unit:CGFloat)->CGPoint {
        let factor=max(0.001,target.eraserFactor(unit:unit))
        let x=point.x*(target.isSticker && target.flippedX == true ? -1:1)
        let y=point.y*(target.isSticker && target.flippedY == true ? -1:1)
        let a=target.angle * .pi / 180
        return CGPoint(x:center.x+factor*(x*cos(a)-y*sin(a)),
                       y:center.y+factor*(x*sin(a)+y*cos(a)))
    }
    static func radius(diameter:CGFloat,factor:CGFloat)->Double {
        max(0.1,min(500,diameter/(2*max(0.001,factor))))
    }
    static func lensFrame(visible:CGRect,cursor:CGPoint)->CGRect {
        let side=min(108,min(visible.width,visible.height)*0.44)
        guard side>=44 else{return .zero}
        let left=CGRect(x:visible.minX+8,y:visible.minY+8,width:side,height:side)
        let right=CGRect(x:visible.maxX-side-8,y:left.minY,width:side,height:side)
        return left.insetBy(dx:-20,dy:-20).contains(cursor) ? right:left
    }
}

/// One bounded in-memory snapshot per physical stroke, before feedback is
/// painted. Capture the actual hosting window (never another scene), clipped
/// to the visible paper. No image is written to the store or exported.
@MainActor private final class JournalEraserCaptureSource:ObservableObject {
    weak var view:UIView?
    struct Sample {
        let image:UIImage
        let localRect:CGRect
    }
    private func visibleWindowRect(view:UIView,window:UIWindow)->CGRect {
        var visible=view.convert(view.bounds,to:window).intersection(window.bounds)
        var ancestor=view.superview
        while let parent=ancestor {
            if parent.clipsToBounds {visible=visible.intersection(parent.convert(parent.bounds,to:window))}
            ancestor=parent.superview
        }
        return visible
    }
    func visibleLocalRect()->CGRect? {
        guard let view,let window=view.window else{return nil}
        let visible=visibleWindowRect(view:view,window:window)
        guard !visible.isNull,!visible.isEmpty else{return nil}
        return view.convert(visible,from:window)
    }
    func capture()->Sample? {
        guard let view,let window=view.window,!view.bounds.isEmpty else{return nil}
        let visible=visibleWindowRect(view:view,window:window)
        guard !visible.isNull,visible.width>=44,visible.height>=44 else{return nil}
        let local=view.convert(visible,from:window)
        guard local.width>0,local.height>0 else{return nil}
        let format=UIGraphicsImageRendererFormat()
        format.scale=min(window.screen.scale,2)
        format.opaque=true
        var success=false
        let image=UIGraphicsImageRenderer(size:visible.size,format:format).image { context in
            context.cgContext.translateBy(x:-visible.minX,y:-visible.minY)
            success=window.drawHierarchy(in:window.bounds,afterScreenUpdates:false)
        }
        return success ? Sample(image:image,localRect:local):nil
    }
}

private struct JournalEraserCaptureProbe:UIViewRepresentable {
    let source:JournalEraserCaptureSource
    func makeUIView(context:Context)->UIView {
        let view=UIView()
        view.isUserInteractionEnabled=false
        view.backgroundColor = .clear
        source.view=view
        return view
    }
    func updateUIView(_ uiView:UIView,context:Context) {source.view=uiView}
}

private struct JournalEraserTrail:View {
    let points:[CGPoint]
    let diameter:CGFloat
    let restore:Bool
    var body:some View {
        Canvas { context,_ in
            guard let first=points.first else{return}
            let color=restore ? Color(red:0.32,green:0.66,blue:0.48):Color(red:0.96,green:0.48,blue:0.27)
            var path=Path()
            path.move(to:first)
            for point in points.dropFirst(){path.addLine(to:point)}
            if points.count==1 {
                context.fill(Path(ellipseIn:CGRect(x:first.x-diameter/2,y:first.y-diameter/2,width:diameter,height:diameter)),with:.color(color.opacity(0.55)))
            } else {
                context.stroke(path,with:.color(color.opacity(0.55)),style:StrokeStyle(lineWidth:diameter,lineCap:.round,lineJoin:.round))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct JournalEraserLens:View {
    let sample:JournalEraserCaptureSource.Sample
    let cursor:CGPoint
    let points:[CGPoint]
    let diameter:CGFloat
    let restore:Bool
    let frame:CGRect
    var body:some View {
        let zoom:CGFloat=3
        let side=frame.width
        let origin=CGPoint(x:side/2-cursor.x*zoom,y:side/2-cursor.y*zoom)
        let local=sample.localRect
        ZStack {
            Color(uiColor:.systemBackground)
            Image(uiImage:sample.image).resizable()
                .frame(width:local.width*zoom,height:local.height*zoom)
                .position(x:origin.x+local.midX*zoom,y:origin.y+local.midY*zoom)
            JournalEraserTrail(points:points.map{CGPoint(x:origin.x+$0.x*zoom,y:origin.y+$0.y*zoom)},diameter:diameter*zoom,restore:restore)
            Circle().fill(.white).frame(width:6,height:6)
            Circle().strokeBorder(.white,lineWidth:1).frame(width:diameter*zoom,height:diameter*zoom)
        }
        .frame(width:side,height:side)
        .clipShape(RoundedRectangle(cornerRadius:9))
        .overlay {RoundedRectangle(cornerRadius:9).strokeBorder(.white.opacity(0.9),lineWidth:1)}
        .shadow(color:.black.opacity(0.15),radius:4,y:2)
        .position(x:frame.midX,y:frame.midY)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Interactive brush overlay lives above the entire paper but only sends
/// local alpha operations for the specified immutable target.
struct JournalTextEraseSurface:View {
    let target:PersonalLayer
    let center:CGPoint
    let unit:CGFloat
    let diameter:Double
    let hardness:Double
    let restore:Bool
    let ownsBrushInput: Bool
    var showsSizePreview=false
    let canDraw:()->Bool
    let preview:(PersonalLayer,PersonalLayer)->Void
    let finish:()->Void
    let cancel:()->Void
    let limit:()->Void
    @State private var active:JournalTextMaskStroke?
    @State private var baseline:PersonalLayer?
    @State private var cursor:CGPoint?
    @StateObject private var captureSource=JournalEraserCaptureSource()
    @State private var sample:JournalEraserCaptureSource.Sample?
    @State private var sizePreviewCenter:CGPoint?
    @State private var strokePointLimit=JournalTextMaskStroke.maxPoints
    @State private var rejectedGesture=false
    @State private var gestureID: UUID?
    @GestureState private var tracking=false

    private func local(_ point:CGPoint)->LayerPoint {
        target.eraserLocalPoint(point,center:center,unit:unit)
    }
    private func clear() {
        active=nil;baseline=nil;cursor=nil;sample=nil
        strokePointLimit=JournalTextMaskStroke.maxPoints;rejectedGesture=false
        gestureID = nil
    }
    private func reject() {
        if active != nil { cancel() }
        active = nil
        baseline = nil
        cursor = nil
        sample = nil
        rejectedGesture = true
    }
    private var feedbackPoints:[CGPoint] {
        (active?.points ?? []).map {JournalEraserFeedback.point($0,target:baseline ?? target,center:center,unit:unit)}
    }
    private var feedbackDiameter:CGFloat {
        let factor=max(0.001,(baseline ?? target).eraserFactor(unit:unit))
        return (active?.radius ?? JournalEraserFeedback.radius(diameter:diameter,factor:factor))*2*factor
    }
    private func brushRing(_ diameter:CGFloat,tip:Bool)->some View {
        Circle().fill(.white.opacity(0.08))
            .overlay {Circle().strokeBorder(.white,lineWidth:1.5)}
            .overlay {Circle().strokeBorder(.black.opacity(0.5),lineWidth:0.5).padding(2)}
            .overlay {if hardness<0.98 {Circle().strokeBorder(.white.opacity(0.65),style:StrokeStyle(lineWidth:0.8,dash:[2,2])).padding(diameter*(1-hardness)/2)}}
            .overlay {if tip {Circle().fill(.white).frame(width:min(6,diameter/2),height:min(6,diameter/2))}}
            .frame(width:diameter,height:diameter).allowsHitTesting(false)
    }
    var body:some View {
        Rectangle().fill(.clear).contentShape(Rectangle())
            .background {JournalEraserCaptureProbe(source:captureSource).allowsHitTesting(false)}
            .overlay {
                GeometryReader { geometry in
                    if let cursor,active != nil {
                        JournalEraserTrail(points:feedbackPoints,diameter:feedbackDiameter,restore:active?.restore ?? restore)
                        brushRing(feedbackDiameter,tip:true).position(cursor)
                        if let sample {
                            let frame=JournalEraserFeedback.lensFrame(visible:sample.localRect,cursor:cursor)
                            if !frame.isEmpty {
                                JournalEraserLens(sample:sample,cursor:cursor,points:feedbackPoints,diameter:feedbackDiameter,restore:active?.restore ?? restore,frame:frame)
                            }
                        }
                    } else if showsSizePreview {
                        brushRing(feedbackDiameter,tip:false).position(sizePreviewCenter ?? CGPoint(x:geometry.size.width/2,y:geometry.size.height/2))
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .highPriorityGesture(DragGesture(minimumDistance:0,coordinateSpace:.local)
                .updating($tracking){_,state,transaction in state=true;transaction.animation=nil}
                .onChanged { value in
                    // Never restart a rejected single-finger gesture after
                    // a second finger takes ownership, or repeat limit toasts.
                    if gestureID == nil { gestureID = UUID() }
                    guard !rejectedGesture else { return }
                    guard canDraw() else { reject(); return }
                    if baseline==nil {
                        let history=target.eraserHistory ?? []
                        guard JournalTextMaskStroke.canStart(history) else {
                            rejectedGesture=true;limit();return
                        }
                        strokePointLimit=JournalTextMaskStroke.remainingPoints(history)
                        baseline=target
                        sample=captureSource.capture()
                        active=JournalTextMaskStroke(points:[],radius:JournalEraserFeedback.radius(diameter:diameter,factor:target.eraserFactor(unit:unit)),hardness:hardness,restore:restore)
                    }
                    guard let baseline,var stroke=active else{return}
                    guard baseline==target else{reject();return}
                    cursor=value.location
                    guard stroke.append(local(value.location),pointLimit:strokePointLimit) else{return}
                    active=stroke
                }.onEnded { value in
                    if let baseline,var stroke=active {
                        if canDraw(),baseline==target {
                            _ = stroke.append(local(value.location),force:true,pointLimit:strokePointLimit)
                            if stroke.valid {
                                var next=baseline;next.eraserHistory=(baseline.eraserHistory ?? [])+[stroke]
                                preview(next,baseline)
                                finish()
                            } else {cancel()}
                        }else{cancel()}
                    }
                    clear()
                })
            .onChange(of: showsSizePreview) { _,showing in
                if showing,let rect=captureSource.visibleLocalRect() {sizePreviewCenter=CGPoint(x:rect.midX,y:rect.midY)}
                else {sizePreviewCenter=nil}
            }
            .onChange(of: ownsBrushInput) { _, ownsInput in
                if !ownsInput && gestureID != nil { reject() }
            }
            .onChange(of: tracking) { was, now in
                if was && !now, let gestureID {
                    Task { @MainActor in
                        await Task.yield()
                        if !tracking && self.gestureID == gestureID {
                            if active != nil { cancel() }
                            clear()
                        }
                    }
                }
            }
            .onDisappear {if active != nil {cancel()};clear()}
            .accessibilityLabel(target.isText ? "Text eraser canvas":target.isSticker ? "Sticker eraser canvas":target.isPhoto ? "Photo eraser canvas":"Decoration eraser canvas")
            .accessibilityIdentifier(target.isText ? "text-eraser-canvas":target.isSticker ? "sticker-eraser-canvas":target.isPhoto ? "photo-eraser-canvas":"decoration-eraser-canvas")
    }
}
