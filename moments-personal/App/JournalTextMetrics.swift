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

    static func font(size: CGFloat, typeface: NoteTypeface, bold: Bool) -> UIFont {
        let weight: UIFont.Weight = bold ? .semibold : .regular
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        switch typeface {
        case .system: return font
        case .serif:
            return font.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? font
        case .mono: return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        }
    }

    static func height(text: String, width: CGFloat, size: CGFloat, typeface: NoteTypeface, bold: Bool) -> CGFloat {
        let key = "\(width)|\(size)|\(typeface.rawValue)|\(bold)|\(text)" as NSString
        if let value = cache.object(forKey: key) { return CGFloat(value.doubleValue) }
        let font = font(size: size, typeface: typeface, bold: bold)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        // A terminal newline represents an additional editable line.
        let measured = text.isEmpty || text.hasSuffix("\n") ? text + "\u{200B}" : text
        let bounds = (measured as NSString).boundingRect(with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font, .paragraphStyle: paragraph], context: nil)
        // Keep six points of breathing room on either side for the native
        // multiline input caret and font fallback. The same logical frame is
        // used by paper, cover, occupied bounds and export.
        let height = max(40, ceil(max(font.lineHeight, bounds.height)) + 12)
        cache.setObject(NSNumber(value: Double(height)), forKey: key, cost: key.length * 2 + 80)
        return height
    }
}
