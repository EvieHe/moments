import SwiftUI
import UIKit

/// Bundled vectors: no network or runtime SVG dependency.
struct MomentIcon: View {
    let name: String
    var selected: Bool
    var size: CGFloat
    init(_ name: String, selected: Bool = false, size: CGFloat = 22) {
        self.name = name; self.selected = selected; self.size = size
    }
    static let names: Set<String> = ["calendar", "calendar-selected", "book.closed", "book.closed-selected", "camera", "photo", "magnifyingglass", "slider.horizontal.3", "photo.on.rectangle", "lock", "trash", "chevron.left", "chevron.right", "pencil", "doc.plaintext", "photo.badge.exclamationmark", "square.grid.2x2", "square.grid.2x2-selected", "plus", "checkmark", "checkmark.circle.fill", "ellipsis", "arrow.uturn.backward", "arrow.uturn.forward", "rotate.right", "circle.dashed", "text.cursor", "minus.magnifyingglass", "plus.magnifyingglass", "arrow.up.left.and.arrow.down.right", "brand"]
    static let selectable: Set<String> = ["calendar", "book.closed", "square.grid.2x2"]
    static func assetName(_ name: String, selected: Bool = false) -> String {
        "moments-" + name.replacingOccurrences(of: ".", with: "-") + (selected && selectable.contains(name) ? "-selected" : "")
    }
    static func fallbackSymbol(_ name: String) -> String {
        if name == "brand" { return "book.closed" }
        if name.hasSuffix("-selected") { return String(name.dropLast("-selected".count)) }
        return name
    }
    var body: some View {
        let asset = Self.assetName(name, selected: selected)
        if let image = UIImage(named: asset) ?? UIImage(named: Self.assetName(name)) {
            Image(uiImage: image)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: Self.fallbackSymbol(name))
                .font(.system(size: size * 0.88, weight: selected ? .semibold : .regular, design: .rounded))
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}
