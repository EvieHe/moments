import Foundation

enum NotebookDensity {
    static func next(_ current: Int, magnification: CGFloat) -> Int {
        if magnification < 0.82 { return min(4, current + 1) }
        if magnification > 1.20 { return max(1, current - 1) }
        return current
    }

    static func focalKey(_ frames: [String: CGRect], point: CGPoint, viewport: CGRect) -> String? {
        frames.filter { $0.value.intersects(viewport) }.min { a, b in
            let da = hypot(a.value.midX - point.x, a.value.midY - point.y)
            let db = hypot(b.value.midX - point.x, b.value.midY - point.y)
            return da == db ? a.key < b.key : da < db
        }?.key
    }
}
