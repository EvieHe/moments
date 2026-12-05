import UIKit
import Foundation

/// Measure actual glyphs at the persisted logical font size, not character
/// counts. Thread-safe bounded cache prevents repeated shaping on board pan.
enum JournalTextMetrics {
    private static let cache: NSCache<NSString, NSNumber> = {
        let cache = NSCache<NSString, NSNumber>()
        cache.countLimit = 384
        cache.totalCostLimit = 2 * 1024 * 1024
        return cache
    }()

    static func font(size: CGFloat, typeface: NoteTypeface, bold: Bool, italic: Bool = false) -> UIFont {
        let weight: UIFont.Weight = bold ? .semibold : .regular
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        let chosen: UIFont
        switch typeface {
        case .system: chosen = font
        case .serif:
            chosen = font.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? font
        case .mono: chosen = UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case .handwritten: chosen = UIFont(name: bold ? "Noteworthy-Bold" : "Noteworthy-Light", size: size) ?? font
        }
        if italic, let descriptor = chosen.fontDescriptor.withSymbolicTraits(chosen.fontDescriptor.symbolicTraits.union(.traitItalic)) {
            return UIFont(descriptor: descriptor, size: size)
        }
        return chosen
    }

    static func width(text: String, size: CGFloat, typeface: NoteTypeface, bold: Bool,
                      italic: Bool = false, spacing: CGFloat = 0) -> CGFloat {
        let font = font(size: size, typeface: typeface, bold: bold, italic: italic)
        let longest = text.components(separatedBy: "\n").map {
            ($0 as NSString).size(withAttributes: [.font: font, .kern: spacing]).width
        }.max() ?? 0
        return min(280, max(text.isEmpty ? 100 : 36, ceil(longest) + 12))
    }

    static func height(text: String, width: CGFloat, size: CGFloat, typeface: NoteTypeface, bold: Bool,
                       italic: Bool = false, spacing: CGFloat = 0, lineSpacing: CGFloat = 0) -> CGFloat {
        let key = "\(width)|\(size)|\(typeface.rawValue)|\(bold)|\(italic)|\(spacing)|\(lineSpacing)|\(text)" as NSString
        if let value = cache.object(forKey: key) { return CGFloat(value.doubleValue) }
        let font = font(size: size, typeface: typeface, bold: bold, italic: italic)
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
        let height = max(40, ceil(max(font.lineHeight, bounds.height)) + 12)
        cache.setObject(NSNumber(value: Double(height)), forKey: key, cost: key.length * 2 + 80)
        return height
    }
}
