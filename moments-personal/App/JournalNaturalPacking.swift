import Foundation

/// Compose ordered natural-size rectangles into rows. The frames depend on
/// each subject's aspect ratio; there are no fixed slots or crop windows.
enum JournalNaturalPacking {
    enum Composition: String, CaseIterable, Identifiable {
        case orderly, airy, featured, scattered
        var id: String { rawValue }
    }

    static func frames(for sizes: [CGSize], in area: CGRect, composition: Composition) -> [CGRect] {
        guard !sizes.isEmpty, sizes.count <= 12,
              area.width.isFinite, area.height.isFinite, area.width > 0, area.height > 0,
              sizes.allSatisfy({ $0.width.isFinite && $0.height.isFinite && $0.width > 0 && $0.height > 0 })
        else { return [] }
        let aspects = sizes.map { $0.width / $0.height }
        let gap = min(composition == .airy ? 16.0 : 10.0, area.width / 15, area.height / 15)
        let columns = max(1, min(sizes.count, Int(sqrt(Double(sizes.count) * area.width / area.height).rounded())))
        let rows = rowRanges(count: sizes.count, columns: columns, composition: composition)
        let rowHeights = rows.map { row -> CGFloat in
            let available = area.width - gap * CGFloat(row.count - 1)
            let maximum = available / aspects[row].reduce(0, +)
            let preferred = area.height / CGFloat(rows.count) * 0.92
            return min(maximum, preferred)
        }
        let verticalGap = gap * CGFloat(rows.count - 1)
        let totalHeight = rowHeights.reduce(0, +)
        let scale = min(1, (area.height - verticalGap) / totalHeight)
        guard scale.isFinite, scale > 0 else { return [] }
        var top = area.midY - (totalHeight * scale + verticalGap) / 2
        var result: [CGRect] = []
        for (index, row) in rows.enumerated() {
            let height = rowHeights[index] * scale
            let width = aspects[row].reduce(0, +) * height + gap * CGFloat(row.count - 1)
            let alignment: CGFloat = switch composition {
            case .airy: index.isMultiple(of: 2) ? 0.18 : 0.82
            case .scattered: index.isMultiple(of: 2) ? 0.68 : 0.32
            default: 0.5
            }
            var left = area.minX + (area.width - width) * alignment
            for item in row {
                let itemWidth = height * aspects[item]
                result.append(CGRect(x: left, y: top, width: itemWidth, height: height))
                left += itemWidth + gap
            }
            top += height + gap
        }
        return result
    }

    private static func rowRanges(count: Int, columns: Int, composition: Composition) -> [Range<Int>] {
        var rows: [Range<Int>] = []
        var start = 0
        if composition == .featured && count > 1 {
            rows.append(0..<1)
            start = 1
        }
        while start < count {
            let width = composition == .airy && rows.count.isMultiple(of: 2) ? max(1, columns - 1) : columns
            let end = min(count, start + width)
            rows.append(start..<end)
            start = end
        }
        return rows
    }
}
