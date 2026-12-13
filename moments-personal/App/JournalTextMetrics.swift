import UIKit
import Foundation
import CoreText

/// Measure actual glyphs at the persisted logical font size, not character
/// counts. Thread-safe bounded cache prevents repeated shaping on board pan.
enum JournalTextMetrics {
    private static let cache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 384
        cache.totalCostLimit = 2 * 1024 * 1024
        return cache
    }()

    static func font(size: CGFloat, typeface: NoteTypeface, bold: Bool, italic: Bool = false, postScriptName: String? = nil) -> UIFont {
        let weight: UIFont.Weight = bold ? .semibold : .regular
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        let chosen: UIFont
        if let name=postScriptName,let custom=JournalFontCatalog.resolve(name,size:size) {
            let traits = bold ? custom.fontDescriptor.symbolicTraits.union(.traitBold) : custom.fontDescriptor.symbolicTraits
            chosen = custom.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor:$0,size:size) } ?? custom
        } else {
            let fallback=postScriptName.flatMap(JournalFontCatalog.fallbackTypeface(for:)) ?? typeface
            switch fallback {
            case .system: chosen=system
            case .serif:
                chosen=system.fontDescriptor.withDesign(.serif).map{UIFont(descriptor:$0,size:size)} ?? system
            case .mono: chosen=UIFont.monospacedSystemFont(ofSize:size,weight:weight)
            case .handwritten: chosen=UIFont(name:bold ? "Noteworthy-Bold":"Noteworthy-Light",size:size) ?? system
            }
        }
        if italic, let descriptor = chosen.fontDescriptor.withSymbolicTraits(chosen.fontDescriptor.symbolicTraits.union(.traitItalic)) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return chosen
    }

    struct ExplicitLine {
        let text:String
        let rect:CGRect
        // Measured once with layout; whitespace at the end is not background ink.
        let backgroundRect:CGRect?
    }
    struct ExplicitRun {
        let text:String
        let rect:CGRect
        let rotated:Bool
    }
    struct ExplicitLayout {
        let font:UIFont
        let size:CGSize
        let lines:[ExplicitLine]
        let runs:[ExplicitRun]
    }
    private final class ExplicitLayoutBox:NSObject {
        let value:ExplicitLayout
        init(_ value:ExplicitLayout){self.value=value}
    }
    private static let explicitCache:NSCache<NSString,ExplicitLayoutBox> = {
        let cache=NSCache<NSString,ExplicitLayoutBox>()
        cache.countLimit=96;cache.totalCostLimit=4*1024*1024
        return cache
    }()

    /// Measure and draw from one shared result. Explicit breaks are never
    /// inferred from the paper width. Vertical columns keep grapheme clusters.
    static func explicitLayout(_ layer:PersonalLayer)->ExplicitLayout {
        let text=layer.content ?? ""
        let key="\(layer.noteSize)|\(layer.typeface?.rawValue ?? "")|\(layer.fontPostScriptName ?? "")|\(layer.bold == true)|\(layer.italic == true)|\(layer.letterSpacing ?? 0)|\(layer.lineSpacing ?? 0)|\(layer.alignment?.rawValue ?? "")|\(layer.verticalText == true)|\(layer.reverseTextColumns == true)|\(text)" as NSString
        if let box=explicitCache.object(forKey:key){return box.value}
        let font=font(size:layer.noteSize,typeface:layer.typeface ?? .system,bold:layer.bold == true,italic:layer.italic == true,postScriptName:layer.fontPostScriptName)
        let strings=text.components(separatedBy:"\n")
        let kern=layer.letterSpacing ?? 0
        func measure(_ string:String)->CGFloat {
            max(0,ceil((string as NSString).size(withAttributes:[.font:font,.kern:kern]).width))
        }
        let value:ExplicitLayout
        if layer.verticalText == true {
            // Upright CJK/emoji; grouped Latin/numeric runs rotate as a unit.
            // Common CJK punctuation uses its vertical presentation form.
            let verticalPunctuation:[Character:String]=["，":"︐","、":"︑","。":"︒","：":"︓","；":"︔","！":"︕","？":"︖","（":"︵","）":"︶","【":"︻","】":"︼","《":"︽","》":"︾","〈":"︿","〉":"﹀","「":"﹁","」":"﹂","『":"﹃","』":"﹄","…":"︙","—":"︱"]
            func sideways(_ character:Character)->Bool {
                character.unicodeScalars.allSatisfy{scalar in
                    scalar.value<0x0250 && !CharacterSet.whitespacesAndNewlines.contains(scalar)
                }
            }
            struct Segment {
                let text:String
                let rotated:Bool
                let length:CGFloat
            }
            let columns=strings.map { string -> [Segment] in
                var result:[Segment]=[];var latin=""
                func flush() {
                    if !latin.isEmpty {result.append(Segment(text:latin,rotated:true,length:max(1,measure(latin))));latin=""}
                }
                for character in string {
                    if sideways(character) {latin.append(character)}
                    else {
                        flush()
                        result.append(Segment(text:verticalPunctuation[character] ?? String(character),rotated:false,length:max(1,font.lineHeight+kern)))
                    }
                }
                flush()
                return result
            }
            let lengths=columns.map{$0.reduce(CGFloat.zero){$0+$1.length}}
            let visibleLengths=columns.map { segments -> CGFloat in
                // Keep interior spaces, but do not let trailing blank cells
                // enlarge a colored label or create a label for an empty line.
                guard let last=segments.lastIndex(where:{!$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}) else{return 0}
                return segments[...last].reduce(CGFloat.zero){$0+$1.length}
            }
            let cell=max(font.lineHeight,columns.flatMap{$0}.filter{!$0.rotated}.map{measure($0.text)}.max() ?? 0)
            let advance=max(0,cell+(layer.lineSpacing ?? 0))
            let width=max(36,cell+CGFloat(max(0,columns.count-1))*advance+12)
            let height=max(40,(lengths.max() ?? 0)+12)
            var lines:[ExplicitLine]=[];var runs:[ExplicitRun]=[]
            for index in columns.indices {
                let column=layer.reverseTextColumns == true ? index:columns.count-1-index
                let x=(width-(cell+CGFloat(max(0,columns.count-1))*advance))/2+CGFloat(column)*advance
                let length=lengths[index]
                let y:CGFloat
                switch layer.alignment ?? .leading {
                case .leading:y=6
                case .center:y=(height-length)/2
                case .trailing:y=height-length-6
                }
                let rect=CGRect(x:x,y:y,width:cell,height:length)
                let visibleLength=visibleLengths[index]
                let background=visibleLength>0 ? CGRect(x:x,y:y,width:cell,height:visibleLength):nil
                lines.append(ExplicitLine(text:strings[index],rect:rect,backgroundRect:background))
                var position=y
                for segment in columns[index] {
                    let runWidth=segment.rotated ? cell:measure(segment.text)
                    let left=x+(cell-runWidth)/2
                    runs.append(ExplicitRun(text:segment.text,rect:CGRect(x:left,y:position,width:runWidth,height:segment.length),rotated:segment.rotated))
                    position+=segment.length
                }
            }
            value=ExplicitLayout(font:font,size:CGSize(width:width,height:height),lines:lines,runs:runs)
        } else {
            let widths=strings.map(measure)
            let width=max(36,(widths.max() ?? 0)+12)
            let advance=max(0,font.lineHeight+(layer.lineSpacing ?? 0))
            let height=max(40,ceil(font.lineHeight+CGFloat(max(0,strings.count-1))*advance)+12)
            let lines=strings.indices.map { index -> ExplicitLine in
                let w=widths[index]
                let x:CGFloat
                switch layer.alignment ?? .leading {
                case .leading:x=6
                case .center:x=(width-w)/2
                case .trailing:x=width-w-6
                }
                let rect=CGRect(x:x,y:6+CGFloat(index)*advance,width:w,height:font.lineHeight)
                let visible=String(strings[index].reversed().drop(while:{$0.isWhitespace}).reversed())
                let visibleWidth=min(w,measure(visible))
                let background=visibleWidth>0 && !visible.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? CGRect(x:rect.minX,y:rect.minY,width:visibleWidth,height:rect.height):nil
                return ExplicitLine(text:strings[index],rect:rect,backgroundRect:background)
            }
            value=ExplicitLayout(font:font,size:CGSize(width:width,height:height),lines:lines,runs:lines.map{ExplicitRun(text:$0.text,rect:$0.rect,rotated:false)})
        }
        explicitCache.setObject(ExplicitLayoutBox(value),forKey:key,cost:text.utf16.count*4+value.runs.count*128+256)
        return value
    }
    static func explicitSize(_ layer:PersonalLayer)->CGSize { explicitLayout(layer).size }

    static func width(text: String, size: CGFloat, typeface: NoteTypeface, bold: Bool,
                      italic: Bool = false, spacing: CGFloat = 0, postScriptName: String? = nil) -> CGFloat {
        let font = font(size: size, typeface: typeface, bold: bold, italic: italic, postScriptName: postScriptName)
        let longest = text.components(separatedBy: "\n").map {
            ($0 as NSString).size(withAttributes: [.font: font, .kern: spacing]).width
        }.max() ?? 0
        return min(280, max(text.isEmpty ? 100 : 36, ceil(longest) + 12))
    }

    static func height(text: String, width: CGFloat, size: CGFloat, typeface: NoteTypeface, bold: Bool,
                       italic: Bool = false, spacing: CGFloat = 0, lineSpacing: CGFloat = 0, postScriptName: String? = nil, compact: Bool = false) -> CGFloat {
        let key = "\(width)|\(size)|\(typeface.rawValue)|\(postScriptName ?? "")|\(bold)|\(italic)|\(spacing)|\(lineSpacing)|\(compact)|\(text)" as NSString
        if let value = cache.object(forKey: key) { return CGFloat(value.doubleValue) }
        let font = font(size: size, typeface: typeface, bold: bold, italic: italic, postScriptName: postScriptName)
        // Template folios use intentional explicit lines. Implicit wrapping
        // changes their occupied frame at different render scales, so keep
        // the height deterministic and fit glyphs to the planned width.
        if compact {
            let count=max(1,text.components(separatedBy:"\n").count)
            let height=ceil(max(1,font.lineHeight)*CGFloat(count)+max(0,lineSpacing)*CGFloat(count-1))+1
            cache.setObject(NSNumber(value:Double(height)),forKey:key,cost:key.length*2+80)
            return height
        }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = lineSpacing
        // A terminal newline represents an additional editable line.
        let measured = text.isEmpty || text.hasSuffix("\n") ? text + "\u{200B}" : text
        let bounds = (measured as NSString).boundingRect(with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font, .paragraphStyle: paragraph, .kern: spacing], context: nil)
        // Keep six points of breathing room on either side for the native
        // multiline input caret and font fallback. The same logical frame is
        // used by paper, cover, occupied bounds and export.
        let height = max(40,ceil(max(font.lineHeight,bounds.height))+12)
        cache.setObject(NSNumber(value: Double(height)), forKey: key, cost: key.length * 2 + 80)
        return height
    }
}

/// Query the actual device inventory. Check glyph coverage without allowing
/// fallback fonts to masquerade as Chinese faces.
enum JournalDeviceFonts {
    static let names: [String] = UIFont.familyNames.flatMap { UIFont.fontNames(forFamilyName: $0) }
        .filter { !$0.hasPrefix(".") && !$0.localizedCaseInsensitiveContains("symbol") }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    static let chinese: Set<String> = Set(names.filter { name in
        let font = CTFontCreateWithName(name as CFString, 16, nil)
        let chars: [UniChar] = Array("时光手帐".utf16)
        var glyphs = Array(repeating: CGGlyph(0), count: chars.count)
        return CTFontGetGlyphsForCharacters(font, chars, &glyphs, chars.count) && glyphs.allSatisfy { $0 != 0 }
    })
    // Curated shelves include registered device faces plus the five
    // user-requested title identities. Requested faces use an explicitly
    // disclosed system substitute until their exact licensed files are supplied.
    enum Shelf:String,CaseIterable {case everyday="Everyday",vintage="Vintage",typewriter="Typewriter",handwritten="Handwritten",playful="Playful"}
    static func curated(_ shelf:Shelf)->[String] {
        let proposed:[String]
        switch shelf {
        case .everyday:proposed=["AvenirNext-Regular","HelveticaNeue","PingFangSC-Regular","STSongti-SC-Regular"]
        case .vintage:proposed=["Baskerville","Didot","Georgia","Cochin"]
        case .typewriter:proposed=["CourierNewPSMT","Courier","Menlo-Regular","AmericanTypewriter"]
        case .handwritten:proposed=["Noteworthy-Light","BradleyHandITCTT-Bold","Chalkduster","SnellRoundhand","KaitiSC-Regular"]
        case .playful:proposed=["MarkerFelt-Wide","ChalkboardSE-Regular","Papyrus"]
        }
        let available=proposed.filter{UIFont(name:$0,size:16) != nil}
        let requested=JournalFontCatalog.requested.filter{$0.shelf==shelf}.map(\.id)
        return Array(NSOrderedSet(array:requested+available).array.compactMap{$0 as? String})
    }
    static func covers(_ text:String,font name:String)->Bool {
        let font=CTFontCreateWithName(name as CFString,16,nil)
        let chars=Array(text.utf16)
        guard !chars.isEmpty else{return true}
        var glyphs=Array(repeating:CGGlyph(0),count:chars.count)
        return CTFontGetGlyphsForCharacters(font,chars,&glyphs,chars.count) && glyphs.allSatisfy{$0 != 0}
    }

    static var preferredChinese: [String] {
        let prefixes=["PingFangSC-Regular","STSong","Songti","Kaiti","STKaiti","Yuanti","HiraginoSansGB","Heiti"]
        var result:[String]=[]
        for prefix in prefixes {
            if let name=names.first(where:{$0.hasPrefix(prefix) && chinese.contains($0)}),!result.contains(name) { result.append(name) }
        }
        if result.count < 4 { result += names.filter{chinese.contains($0) && !result.contains($0)}.prefix(4-result.count) }
        return Array(result.prefix(6))
    }

}


/// The text handle has one stable center. A radial gesture never snaps a
/// previously unsnapped angle; an arc keeps scale independent of rotation.
enum JournalTextTransform {
    static func resolve(start:CGPoint,current:CGPoint,center:CGPoint,
                        scale:Double,angle:Double,previousAngle:Double?=nil)->(scale:Double,angle:Double,snapped:Bool)? {
        let x0=start.x-center.x,y0=start.y-center.y
        let x=current.x-center.x,y=current.y-center.y
        let initial=hypot(x0,y0),distance=hypot(x,y)
        guard initial.isFinite,distance.isFinite,initial>2,distance>2,scale.isFinite,angle.isFinite else{return nil}
        let delta=atan2(sin(atan2(y,x)-atan2(y0,x0)),cos(atan2(y,x)-atan2(y0,x0)))*180/Double.pi
        let principal=angle+Double(delta)
        // Unwrap against the last preview. Crossing ±180° must not jump
        // by 360° or lose an entire turn in the same drag.
        let reference=previousAngle.flatMap{$0.isFinite ? $0:nil} ?? angle
        let raw=principal+((reference-principal)/360).rounded()*360
        var rotation=raw
        var snapped=false
        if abs(raw-angle)>0.5 {
            let snap=(raw/90).rounded()*90
            let wasSnapped=previousAngle.map{abs($0-snap)<0.001} ?? false
            if abs(raw-snap)<(wasSnapped ? 4.5:3) {rotation=snap;snapped=true}
        }
        return (min(2.5,max(0.25,scale*Double(distance/initial))),rotation,snapped)
    }

    static func containedScale(_ proposed:Double,rotatedSize:CGSize,center:CGPoint,paper:CGRect)->Double? {
        let width=2*min(center.x-paper.minX,paper.maxX-center.x)
        let height=2*min(center.y-paper.minY,paper.maxY-center.y)
        guard rotatedSize.width>0,rotatedSize.height>0,width>0,height>0 else{return nil}
        let fitted=proposed*min(1,min(Double(width/rotatedSize.width),Double(height/rotatedSize.height)))
        return fitted>=0.25 ? fitted:nil
    }
}
