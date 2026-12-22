import Foundation

/// Shared size policy for photo frames and editable decoration geometry.
enum EditorR6Sizing {
    struct Size: Equatable {
        let width: Double
        let height: Double
    }

    static func resize(current: Size, width: Double? = nil, height: Double? = nil,
                       locked: Bool, limits: ClosedRange<Double> = 12...680) -> Size? {
        guard current.width.isFinite, current.height.isFinite,
              current.width > 0, current.height > 0,
              limits.lowerBound.isFinite, limits.upperBound.isFinite,
              limits.lowerBound > 0,
              width?.isFinite ?? true, height?.isFinite ?? true else { return nil }
        func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
            min(high, max(low, value))
        }
        if locked {
            let ratio = current.width / current.height
            guard ratio.isFinite, ratio > 0 else { return nil }
            let low = max(limits.lowerBound, limits.lowerBound * ratio)
            let high = min(limits.upperBound, limits.upperBound * ratio)
            guard low <= high else { return nil }
            let target = width ?? height.map { $0 * ratio } ?? current.width
            guard target.isFinite else { return nil }
            let w = clamp(target, low, high)
            return Size(width: w, height: clamp(w / ratio, limits.lowerBound, limits.upperBound))
        }
        return Size(width: clamp(width ?? current.width, limits.lowerBound, limits.upperBound),
                    height: clamp(height ?? current.height, limits.lowerBound, limits.upperBound))
    }
}
