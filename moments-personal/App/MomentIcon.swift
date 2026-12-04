import SwiftUI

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
        Group {
            if name == "square.grid.2x2" {
                // Original peeled sticker silhouette; not an asset-catalog dependency.
                Canvas { context, bounds in
                    let k = min(bounds.width, bounds.height) / 24
                    var outline = Path()
                    outline.move(to: CGPoint(x: 17*k, y: 3*k))
                    outline.addQuadCurve(to: CGPoint(x: 3*k, y: 13*k), control: CGPoint(x: 4*k, y: 1*k))
                    outline.addQuadCurve(to: CGPoint(x: 11*k, y: 21*k), control: CGPoint(x: 3*k, y: 21*k))
                    outline.addQuadCurve(to: CGPoint(x: 21*k, y: 11*k), control: CGPoint(x: 17*k, y: 20*k))
                    outline.addQuadCurve(to: CGPoint(x: 17*k, y: 3*k), control: CGPoint(x: 23*k, y: 5*k))
                    outline.closeSubpath()
                    if selected { context.fill(outline, with: .color(Color.primary.opacity(0.10))) }
                    context.stroke(outline, with: .foreground, style: StrokeStyle(lineWidth: 1.7*k, lineCap: .round, lineJoin: .round))
                    var peel = Path()
                    peel.move(to: CGPoint(x: 11*k, y: 21*k))
                    peel.addQuadCurve(to: CGPoint(x: 21*k, y: 11*k), control: CGPoint(x: 11*k, y: 11*k))
                    context.stroke(peel, with: .foreground, style: StrokeStyle(lineWidth: 1.7*k, lineCap: .round))
                }
            } else {
                Image(systemName: Self.fallbackSymbol(name))
                    .font(.system(size: size * 0.88, weight: selected ? .semibold : .regular, design: .rounded))
                    .imageScale(.medium)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
