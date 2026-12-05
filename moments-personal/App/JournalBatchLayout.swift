import Foundation

/// Fixed 340pt logical page. Batch placement is planned as a whole rather
/// than repeatedly searching a finite radius around the same point.
enum JournalBatchLayout {
    static let width: CGFloat = 340
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12
    static func rows(count: Int, columns: Int) -> [Int] {
        guard count > 0, columns > 0 else { return [] }
        let rowCount = (count + columns - 1) / columns
        let base = count / rowCount, extra = count % rowCount
        return (0..<rowCount).map { $0 < extra ? base + 1 : base }
    }
    static func cellWidth(columns: Int) -> CGFloat {
        (width - 2 * margin - CGFloat(max(0, columns - 1)) * gap) / CGFloat(max(1, columns))
    }
    /// Input sizes have already been fitted to the cell width. Keep every
    /// row top-aligned, center partial rows, preserve source order and append
    /// below existing artwork. No placement/search budget changes later rows.
    static func frames(sizes: [CGSize], columns: Int, after bottom: CGFloat) -> [CGRect] {
        guard !sizes.isEmpty else { return [] }
        let columns = max(1, columns)
        let cell = cellWidth(columns: columns)
        let counts = rows(count: sizes.count, columns: columns)
        var top = max(18, bottom + 18)
        var cursor = 0
        var result: [CGRect] = []
        for count in counts {
            let row = sizes[cursor..<(cursor+count)]
            let rowWidth = CGFloat(count) * cell + CGFloat(count - 1) * gap
            let leading = (width - rowWidth) / 2
            for (index, size) in row.enumerated() {
                let center = leading + CGFloat(index) * (cell + gap) + cell / 2
                result.append(CGRect(x: center - size.width / 2, y: top,
                                     width: size.width, height: size.height))
            }
            top += (row.map(\.height).max() ?? 0) + gap
            cursor += count
        }
        return result
    }
}

enum StickerCollectionDensity {
    static let range = 2...6
    static func clamp(_ columns: Int) -> Int { min(range.upperBound, max(range.lowerBound, columns)) }
    static func next(_ columns: Int, magnification: CGFloat) -> Int {
        let current = clamp(columns)
        guard magnification.isFinite, magnification > 0 else { return current }
        if magnification > 1.20 { return clamp(current - 1) }
        if magnification < 0.82 { return clamp(current + 1) }
        return current
    }
    static func feedback(_ columns: Int, magnification: CGFloat) -> CGFloat {
        guard magnification.isFinite, magnification > 0 else { return 1 }
        let delta = (magnification - 1) * 0.4
        let limit: CGFloat = (columns == 2 && delta > 0 || columns == 6 && delta < 0) ? 0.035 : 0.14
        return 1 + min(limit, max(-limit, delta))
    }
}
