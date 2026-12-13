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
        let origin: CGPoint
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
        let strings = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: .newlines)
        let kern = CGFloat(layer.letterSpacing ?? 0)
        struct LineInk {
            let bounds: CGRect
            var width: CGFloat { bounds.width }
        }
        var measured: [String: LineInk] = [:]
        func measure(_ string: String) -> LineInk {
            if let cached = measured[string] { return cached }
            let attributed = NSAttributedString(string: string, attributes: [.font: font, .kern: kern])
            let line = CTLineCreateWithAttributedString(attributed as CFAttributedString)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
            let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            // Extreme negative tracking can move an early glyph left of
            // the pen origin or leave an earlier glyph past the final pen.
            // Keep both the shaped ink and the advance in the common layout.
            let left = min(0, advance, ink.isNull ? 0 : ink.minX)
            let right = max(0, advance, ink.isNull ? 0 : ink.maxX)
            let top = min(0, font.ascender - ascent, ink.isNull ? 0 : font.ascender - ink.maxY)
            let bottom = max(font.lineHeight, font.ascender + descent, ink.isNull ? 0 : font.ascender - ink.minY)
            let bounds = CGRect(x: floor(left), y: floor(top), width: ceil(right) - floor(left),
                                height: ceil(bottom) - floor(top))
            let value = LineInk(bounds: bounds)
            measured[string] = value
            return value
        }
        func trimmedTail(_ string: String) -> String {
            String(string.reversed().drop(while: { $0.isWhitespace }).reversed())
        }
        func alignedOrigin(available: CGFloat, occupied: CGFloat) -> CGFloat {
            switch layer.alignment ?? .leading {
            case .leading: 6
            case .center: (available - occupied) / 2
            case .trailing: available - occupied - 6
            }
        }
        let value: ExplicitLayout
        if layer.verticalText == true {
            // Preserve complete graphemes. Latin/Greek/Cyrillic and digits
            // rotate as words, including combining marks and interior spaces.
            // Upright CJK punctuation uses its standard vertical glyphs.
            let verticalPunctuation: [Character: String] = [
                "，":"︐","、":"︑","。":"︒","：":"︓","；":"︔","！":"︕","？":"︖",
                "（":"︵","）":"︶","【":"︻","】":"︼","《":"︽","》":"︾","〈":"︿","〉":"﹀",
                "「":"﹁","」":"﹂","『":"﹃","』":"﹄","…":"︙","—":"︱",
                "〔":"︹","〕":"︺","［":"﹇","］":"﹈","｛":"︷","｝":"︸"
            ]
            func sideways(_ character: Character) -> Bool {
                guard let first = character.unicodeScalars.first,
                      !character.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation || $0.value == 0xFE0F || $0.value == 0x20E3 })
                else { return false }
                return first.value < 0x0250 || (0x0370...0x052F).contains(first.value) ||
                    (0x1E00...0x1EFF).contains(first.value)
            }
            struct Segment {
                let text: String
                let rotated: Bool
                let ink: LineInk
                let advance: CGFloat
            }
            let columns = strings.map { string -> [Segment] in
                var segments: [Segment] = []
                var word = ""
                var gap = ""
                func append(_ text: String, rotated: Bool) {
                    let ink = measure(text)
                    let advance = rotated ? ink.width : max(1, ink.bounds.height + kern)
                    segments.append(Segment(text: text, rotated: rotated, ink: ink, advance: advance))
                }
                func flush() {
                    if !word.isEmpty { append(word, rotated: true); word = "" }
                    for space in gap { append(String(space), rotated: false) }
                    gap = ""
                }
                for character in string {
                    if character.isWhitespace {
                        gap.append(character)
                    } else if sideways(character) {
                        if word.isEmpty { flush() }
                        word += gap
                        gap = ""
                        word.append(character)
                    } else {
                        flush()
                        append(verticalPunctuation[character] ?? String(character), rotated: false)
                    }
                }
                flush()
                return segments
            }
            func length(_ segments: ArraySlice<Segment>) -> CGFloat {
                var advance: CGFloat = 0
                var length: CGFloat = 0
                for segment in segments {
                    let ink = segment.rotated ? segment.ink.width : segment.ink.bounds.height
                    length = max(length, advance + ink)
                    advance += segment.advance
                }
                return max(length, advance)
            }
            let lengths = columns.map { length($0[...]) }
            let cell = columns.flatMap { $0 }.reduce(font.lineHeight) { widest, segment in
                max(widest, segment.rotated ? segment.ink.bounds.height : segment.ink.width)
            }
            let advance = max(0, cell + (layer.lineSpacing ?? 0))
            let columnsWidth = cell + CGFloat(max(0, columns.count - 1)) * advance
            let width = max(36, columnsWidth + 12)
            let height = max(40, (lengths.max() ?? 0) + 12)
            var lines: [ExplicitLine] = []
            var runs: [ExplicitRun] = []
            for index in columns.indices {
                let column = layer.reverseTextColumns == true ? index : columns.count - 1 - index
                let x = (width - columnsWidth) / 2 + CGFloat(column) * advance
                let y = alignedOrigin(available: height, occupied: lengths[index])
                let rect = CGRect(x: x, y: y, width: cell, height: lengths[index])
                let segments = columns[index]
                let lastVisible = segments.lastIndex { !$0.text.allSatisfy(\.isWhitespace) }
                let background = lastVisible.map { CGRect(x: x, y: y, width: cell, height: length(segments[...$0])) }
                lines.append(ExplicitLine(text: strings[index], rect: rect, backgroundRect: background))
                var position = y
                for segment in segments {
                    let bounds = segment.ink.bounds
                    let runWidth = segment.rotated ? bounds.height : bounds.width
                    let left = x + (cell - runWidth) / 2
                    let runRect = CGRect(x: left, y: position, width: runWidth,
                                         height: segment.rotated ? bounds.width : bounds.height)
                    let origin = segment.rotated
                        ? CGPoint(x: runRect.maxX + bounds.minY, y: runRect.minY - bounds.minX)
                        : CGPoint(x: runRect.minX - bounds.minX, y: runRect.minY - bounds.minY)
                    runs.append(ExplicitRun(text: segment.text, rect: runRect, rotated: segment.rotated, origin: origin))
                    position += segment.advance
                }
            }
            value = ExplicitLayout(font: font, size: CGSize(width: width, height: height), lines: lines, runs: runs)
        } else {
            let inks = strings.map(measure)
            let width = max(36, (inks.map(\.width).max() ?? 0) + 12)
            let advance = max(0, font.lineHeight + (layer.lineSpacing ?? 0))
            let top = inks.map { $0.bounds.minY }.min() ?? 0
            let bottom = inks.enumerated().map { CGFloat($0.offset) * advance + $0.element.bounds.maxY }.max() ?? font.lineHeight
            let height = max(40, bottom - top + 12)
            var lines: [ExplicitLine] = []
            var runs: [ExplicitRun] = []
            for (index, string) in strings.enumerated() {
                let ink = inks[index].bounds
                let x = alignedOrigin(available: width, occupied: ink.width)
                let origin = CGPoint(x: x - ink.minX, y: 6 - top + CGFloat(index) * advance)
                let rect = ink.offsetBy(dx: origin.x, dy: origin.y)
                let visible = trimmedTail(string)
                let background = visible.isEmpty ? nil : measure(visible).bounds.offsetBy(dx: origin.x, dy: origin.y)
                lines.append(ExplicitLine(text: string, rect: rect, backgroundRect: background))
                runs.append(ExplicitRun(text: string, rect: rect, rotated: false, origin: origin))
            }
            value = ExplicitLayout(font: font, size: CGSize(width: width, height: height), lines: lines, runs: runs)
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

    static let chinese: Set<String> = Set(names.filter { covers("时光手帐", font: $0) })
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
    static func covers(_ text: String, font name: String) -> Bool {
        guard let face = JournalFontCatalog.resolve(name, size: 16) else { return false }
        let scalars = text.unicodeScalars.filter {
            !CharacterSet.whitespacesAndNewlines.contains($0) &&
            !CharacterSet.controlCharacters.contains($0) &&
            !(0xFE00...0xFE0F).contains($0.value) &&
            !(0xE0100...0xE01EF).contains($0.value)
        }
        guard !scalars.isEmpty else { return true }
        let font = CTFontCreateWithName(face.fontName as CFString, 16, nil)
        return scalars.allSatisfy { scalar in
            let units = Array(String(scalar).utf16)
            var glyphs = Array(repeating: CGGlyph(0), count: units.count)
            // Core Text represents a supplementary-plane scalar with one
            // glyph and an empty low-surrogate slot.
            _ = CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count)
            return glyphs[0] != 0
        }
    }

    static let preferredChinese: [String] = {
        let prefixes=["PingFangSC-Regular","STSong","Songti","Kaiti","STKaiti","Yuanti","HiraginoSansGB","Heiti"]
        var result:[String]=[]
        for prefix in prefixes {
            if let name=names.first(where:{$0.hasPrefix(prefix) && chinese.contains($0)}),!result.contains(name) { result.append(name) }
        }
        if result.count < 4 { result += names.filter{chinese.contains($0) && !result.contains($0)}.prefix(4-result.count) }
        return Array(result.prefix(6))
    }()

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
