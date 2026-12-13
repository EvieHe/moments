import SwiftUI
import UIKit
import CoreText

/// Native text layers created by a template reserve exact explicit-line
/// geometry. Draw each Unicode CTLine with the same logical font and fit
/// the actual glyph bounds to its row. Never allow implicit wrapping or
/// vertical overflow into neighboring decoration rules.
struct JournalCompactTextArt:View {
    let layer:PersonalLayer
    let unit:CGFloat
    var rendersBackground=true
    struct InkLine {
        let line:CTLine
        let bounds:CGRect
        let factor:CGFloat
        let rect:CGRect
    }
    static func inkLines(layer:PersonalLayer,size:CGSize,unit:CGFloat)->[InkLine] {
        guard size.width>0,size.height>0,unit>0 else { return [] }
        let strings=(layer.content ?? "").components(separatedBy:"\n")
        let scaledUnit=unit*layer.displayScale
        let font=JournalTextMetrics.font(size:layer.noteSize*scaledUnit,typeface:layer.typeface ?? .system,
            bold:layer.bold==true,italic:layer.italic==true,postScriptName:layer.fontPostScriptName)
        let gap=min(max(0,(layer.lineSpacing ?? 0)*scaledUnit),size.height/CGFloat(max(1,strings.count))*0.5)
        let rowHeight=max(0,(size.height-gap*CGFloat(max(0,strings.count-1)))/CGFloat(max(1,strings.count)))
        var attributes:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:UIColor(layer.noteColor),
            .kern:(layer.letterSpacing ?? 0)*scaledUnit]
        if layer.underlined==true { attributes[.underlineStyle]=NSUnderlineStyle.single.rawValue }
        return strings.enumerated().compactMap { index,text in
            guard !text.trimmingCharacters(in:.whitespaces).isEmpty else { return nil }
            let line=CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attributes) as CFAttributedString)
            let bounds=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
            guard bounds.width>0,bounds.height>0,bounds.width.isFinite,bounds.height.isFinite,rowHeight>0 else { return nil }
            let factor=min(1,size.width/bounds.width,rowHeight/bounds.height)
            guard factor>0,factor.isFinite else { return nil }
            let width=bounds.width*factor,height=bounds.height*factor
            let x:CGFloat
            switch layer.alignment ?? .leading {
            case .leading: x=0
            case .center: x=(size.width-width)/2
            case .trailing: x=size.width-width
            }
            let y = CGFloat(index) * (rowHeight + gap) + (rowHeight - height) / CGFloat(2)
            return InkLine(line:line,bounds:bounds,factor:factor,rect:CGRect(x:x,y:y,width:width,height:height))
        }
    }
    var body:some View {
        Canvas { context,size in
            for ink in Self.inkLines(layer:layer,size:size,unit:unit) {
                if let highlight=layer.highlight {
                    context.fill(Path(ink.rect),with:.color(highlight.color.opacity(0.35)))
                }
                context.withCGContext { cg in
                    cg.saveGState();defer { cg.restoreGState() }
                    cg.translateBy(x:ink.rect.minX,y:ink.rect.maxY)
                    cg.scaleBy(x:ink.factor,y:-ink.factor)
                    cg.textMatrix = .identity
                    cg.textPosition=CGPoint(x:-ink.bounds.minX,y:-ink.bounds.minY)
                    CTLineDraw(ink.line,cg)
                    if layer.struckThrough == true {
                        let thickness=max(0.7,ink.bounds.height*0.055)
                        cg.setFillColor(UIColor(layer.noteColor).cgColor)
                        cg.fill(CGRect(x:0,y:(ink.bounds.height-thickness)/2,width:ink.bounds.width,height:thickness))
                    }
                }
            }
        }
        .background(rendersBackground ? layer.textBackground?.color ?? .clear : .clear)
        .clipped()
        .accessibilityLabel(layer.content ?? "")
    }
}
