import Foundation

/// Only authored, non-media layers may be embedded. Rebuild them on both
/// sides of the file boundary so a crafted template cannot bind a local photo.
extension PersonalLayer {
    func studioFixed(at point: LayerPoint) -> PersonalLayer? {
        guard isText || isDecoration, calendarHeaderRole == nil, calendarLabelDate == nil else {return nil}
        var v=PersonalLayer(sticker:"",at:point,angle:angle,scale:scale,locked:locked,kind:objectKind)
        if isText {
            v.content=content;v.primaryNote=false;v.textWidth=textWidth;v.fontSize=fontSize
            v.typeface=typeface;v.fontPostScriptName=fontPostScriptName
            v.ink=ink;v.alignment=alignment;v.bold=bold;v.autoTextWidth=autoTextWidth
            v.italic=italic;v.underlined=underlined;v.customInk=customInk
            v.highlight=highlight;v.textBackground=textBackground;v.textAppearance=textAppearance
            v.letterSpacing=letterSpacing;v.lineSpacing=lineSpacing
            v.templateCompactText=templateCompactText;v.compositionTextCurve=compositionTextCurve
            v.explicitTextLines=explicitTextLines;v.verticalText=verticalText;v.textMask=textMask
        } else {
            v.decoration=decoration;v.decorationMotion=decorationMotion
            v.decorationFreeRatio=decorationFreeRatio;v.elementMask=elementMask
        }
        v.objectOpacity=objectOpacity;v.flippedX=flippedX;v.flippedY=flippedY
        return v
    }
}

struct StudioPackage: Codable {
    var version=1
    var template: MomentTemplate
    var still: Data?
    var movie: Data?
    static let limit=128_000_000
    func validate() throws {
        guard version==template.motionExchangeVersion,template.valid else {throw PersonalStorageError.invalid}
        if let background=template.background {
            guard let still,PaperBackgroundAsset.validImage(still),
                  PersonalStore.digest(still)==background.still,
                  movie.map({PersonalStore.digest($0)}) == background.movie,
                  movie.map({PaperBackgroundAsset.validMovie($0)}) ?? true
            else {throw PersonalStorageError.invalid}
        } else if still != nil || movie != nil {throw PersonalStorageError.invalid}
    }
}

extension MomentTemplate {
    var requiresCoffeeMotionReader:Bool {winterLife == .winterwish || (fixed ?? []).contains{$0.decorationMotion?.requiresCoffeeMotionReader == true} || (foregroundOverrides ?? [:]).values.contains{$0.style.decorationMotion?.requiresCoffeeMotionReader == true}}
    var motionExchangeVersion:Int {requiresCoffeeMotionReader ? 4:requiresSystemMotionReader ? 3:requiresElementMaskReader ? 2:1}
    var requiresSystemMotionReader:Bool {winterLife == .winterwish || (fixed ?? []).contains{$0.decorationMotion?.isSystemPreset == true} || (foregroundOverrides ?? [:]).values.contains{$0.style.decorationMotion?.isSystemPreset == true}}
    var requiresElementMaskReader:Bool {
        (fixed ?? []).contains{$0.elementMask != nil} || (foregroundOverrides ?? [:]).values.contains{$0.style.elementMask != nil}
    }
    struct Stroke: Codable,Equatable {
        var points:[LayerPoint]
        var valid:Bool {
            (2...512).contains(points.count) && points.allSatisfy{(0...1).contains($0.x) && (0...1).contains($0.y)}
        }
    }
    var extrasValid:Bool {
        guard background?.valid ?? true, framing.map({$0.valid && background != nil}) ?? true,
              background == nil || color == nil,(strokes ?? []).count<=128,
              (strokes ?? []).allSatisfy(\.valid),(fixed ?? []).count<=80 else{return false}
        let gridCount = (fixed ?? []).filter(\.isLamplightGrid).count
        guard gridCount <= 1, gridCount == 0 || showsLamplightGrid else { return false }
        return (fixed ?? []).allSatisfy { layer in
            guard var clean=layer.studioFixed(at:layer.at) else{return false}
            clean.id=layer.id
            return layer == clean && layer.editorPropertiesValid && layer.angle.isFinite &&
                (0...1).contains(layer.at.x) && (0...1).contains(layer.at.y) &&
                (layer.content?.count ?? 0)<=10000 && (layer.decoration?.valid ?? true)
        }
    }
    func placeFixed(in page:inout PersonalPage, bounds:CGRect) throws {
        for item in fixed ?? [] {
            let point=LayerPoint(x:item.at.x,y:item.at.y*bounds.height/340)
            guard var layer=item.studioFixed(at:point) else{throw PersonalStorageError.invalid}
            if page.items.contains(where:{existing in
                guard var comparable=existing.studioFixed(at:existing.at) else{return false}
                comparable.id=layer.id
                return comparable==layer
            }) {continue}
            layer.studioOrnament=true
            page.items.append(layer)
        }
    }
}
