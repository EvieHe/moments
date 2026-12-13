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
    }
    struct ExplicitLayout {
        let font:UIFont
        let size:CGSize
        let lines:[ExplicitLine]
    }

    /// Measure and draw from the same logical line geometry, without wrapping.
    static func explicitLayout(_ layer:PersonalLayer)->ExplicitLayout {
        let font=font(size:layer.noteSize,typeface:layer.typeface ?? .system,bold:layer.bold == true,italic:layer.italic == true,postScriptName:layer.fontPostScriptName)
        let strings=(layer.content ?? "").components(separatedBy:"\n")
        let kern=layer.letterSpacing ?? 0
        let widths=strings.map { max(0,ceil(($0 as NSString).size(withAttributes:[.font:font,.kern:kern]).width)) }
        let width=max(36,(widths.max() ?? 0)+12)
        let advance=max(0,font.lineHeight+(layer.lineSpacing ?? 0))
        let height=max(40,ceil(font.lineHeight+Double(max(0,strings.count-1))*advance)+12)
        let lines=strings.indices.map { index -> ExplicitLine in
            let w=widths[index]
            let x:CGFloat
            switch layer.alignment ?? .leading {
            case .leading:x=6
            case .center:x=(width-w)/2
            case .trailing:x=width-w-6
            }
            return ExplicitLine(text:strings[index],rect:CGRect(x:x,y:6+CGFloat(index)*advance,width:w,height:font.lineHeight))
        }
        return ExplicitLayout(font:font,size:CGSize(width:width,height:height),lines:lines)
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
