import SwiftUI
import UIKit
import CoreText

/// Original ink bounds measured from the V1 SVG glyph outlines after all
/// source transforms. Width and height are source-space ink, not font points.
/// Font styles are native substitutions, not redistributed third-party fonts.
struct KitLabelTypography {
    enum Style { case regular, bold, boldItalic, serifBold, mono }
    let width:CGFloat
    let height:CGFloat
    let style:Style
    let centerY:CGFloat
    let editableWidth:CGFloat
    static let source:[String:Self] = {
        var result:[String:Self]=[:]
        func add(_ ids:String,_ w:CGFloat,_ h:CGFloat,_ style:Style,_ edit:CGFloat=236,_ y:CGFloat=60) {
            for id in ids.split(separator:" ") {
                result[String(id)]=Self(width:w,height:h,style:style,centerY:y,editableWidth:edit)
            }
        }
        add("a-02",236,42.25,.boldItalic)
        add("a-05",140.18,52,.boldItalic)
        add("a-08",100,21.40,.boldItalic,126)
        add("a-09",163.98,52,.boldItalic)
        add("a-13",236,27.81,.boldItalic)
        add("a-14",126.24,52,.boldItalic,226)
        add("a-15",236,46.01,.boldItalic)
        add("a-16",120.25,52,.boldItalic,226)
        add("a-33",148.33,52,.boldItalic)
        add("a-34",195.51,47,.boldItalic,236,59.5)
        add("a-35",236,46.75,.boldItalic)
        add("b-02",236,26.07,.serifBold)
        add("b-03",236,32.57,.boldItalic)
        add("b-04",236,44.36,.boldItalic)
        add("b-13",236,50.95,.boldItalic)
        add("b-14",236,45.54,.boldItalic)
        add("b-15",236,46.92,.boldItalic,236)
        add("b-16",236,42.06,.boldItalic)
        add("b-17",233.90,52,.boldItalic)
        add("b-18",108.52,52,.regular)
        add("b-19",107.66,52,.regular)
        add("b-20",106.48,52,.regular)
        add("b-21",108.01,52,.regular)
        add("b-22",106.92,52,.regular)
        add("b-23",109.54,52,.regular)
        add("c-10 d-19",226.68,52,.boldItalic)
        add("c-11 d-20",236.01,17.60,.boldItalic)
        add("c-12",236,21.21,.regular)
        add("c-16 d-32",236,40.59,.boldItalic)
        add("c-40-ui",179.16,52,.regular)
        add("c-41-ui",236,26.98,.regular)
        add("c-42-ui",198.61,52,.regular)
        add("c-43-ui",142.83,52,.regular)
        add("c-44-ui",225.65,52,.regular)
        add("c-45-ui",236,21.31,.regular)
        add("d-15",236,18.88,.serifBold)
        add("d-21",236,26.32,.regular)
        add("d-22",236,31.79,.regular)
        add("d-23",236.01,20.25,.regular)
        add("d-30",236,41.19,.boldItalic)
        add("e-06",220,52.61,.boldItalic,224)
        return result
    }()
    var font:UIFont {
        let weight:UIFont.Weight = style == .regular || style == .mono ? .regular:.bold
        let base=UIFont.systemFont(ofSize:100,weight:weight)
        switch style {
        case .boldItalic:
            if let descriptor=base.fontDescriptor.withSymbolicTraits(base.fontDescriptor.symbolicTraits.union(.traitItalic)) {
                return UIFont(descriptor:descriptor,size:100)
            }
        case .serifBold:
            if let descriptor=base.fontDescriptor.withDesign(.serif) { return UIFont(descriptor:descriptor,size:100) }
        case .mono: return UIFont.monospacedSystemFont(ofSize:100,weight:.regular)
        default: break
        }
        return base
    }

    func line(_ text:String,color:JournalRGB)->CTLine {
        let ink=UIColor(red:color.r,green:color.g,blue:color.b,alpha:1)
        let attributes:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:ink]
        return CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:attributes) as CFAttributedString)
    }
    func fitted(_ line:CTLine,isOriginal:Bool)->(bounds:CGRect,scale:CGFloat)? {
        let bounds=CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
        guard bounds.width>0,bounds.height>0,bounds.width.isFinite,bounds.height.isFinite else { return nil }
        let maxWidth=isOriginal ? width:editableWidth
        let scale=min(maxWidth/bounds.width,height/bounds.height)
        guard scale.isFinite,scale>0 else { return nil }
        return (bounds,scale)
    }
}

/// Draw live editable Unicode glyphs at the actual output resolution. Source
/// ink bounds constrain the original typography; edited strings can use the
/// full safe label width. No stretching, screenshot or bitmap font.
struct KitNativeLabel:View {
    let text:String
    let typography:KitLabelTypography
    let color:JournalRGB
    let isOriginal:Bool
    let unit:CGFloat
    let box:[Double]
    var body:some View {
        Canvas { context,_ in
            guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { return }
            let line=typography.line(text,color:color)
            guard let fit=typography.fitted(line,isOriginal:isOriginal) else { return }
            context.withCGContext { cg in
                cg.saveGState()
                defer { cg.restoreGState() }
                cg.translateBy(x:(150-box[0])*unit,y:(typography.centerY-box[1])*unit)
                cg.scaleBy(x:fit.scale*unit,y:-fit.scale*unit)
                cg.textMatrix = .identity
                cg.textPosition=CGPoint(x:-fit.bounds.midX,y:-fit.bounds.midY)
                CTLineDraw(line,cg)
            }
        }.accessibilityLabel(text)
    }
}
