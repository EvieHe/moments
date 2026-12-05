import Foundation

enum NotebookDensity {
    static func next(_ current: Int, magnification: CGFloat) -> Int {
        let current = min(4, max(1, current))
        guard magnification.isFinite, magnification > 0 else { return current }
        if magnification < 0.82 { return min(4, current + 1) }
        if magnification > 1.20 { return max(1, current - 1) }
        return current
    }

    /// A bounded preview during the pinch; the real layout changes once
    /// at release, without mutating the paper or its editor zoom.
    static func feedbackScale(_ current: Int, magnification: CGFloat) -> CGFloat {
        guard magnification.isFinite, magnification > 0 else { return 1 }
        let delta = (magnification - 1) * 0.45
        let limit: CGFloat = (current == 1 && delta > 0 || current == 4 && delta < 0) ? 0.035 : 0.16
        return 1 + min(limit, max(-limit, delta))
    }

    static func focalKey(_ frames: [String: CGRect], point: CGPoint, viewport: CGRect) -> String? {
        guard point.x.isFinite, point.y.isFinite, !viewport.isEmpty, !viewport.isNull else { return nil }
        func score(_ frame: CGRect) -> (CGFloat, CGFloat) {
            let visible = frame.intersection(viewport)
            let dx = max(0, max(visible.minX - point.x, point.x - visible.maxX))
            let dy = max(0, max(visible.minY - point.y, point.y - visible.maxY))
            return (hypot(dx, dy), hypot(point.x - visible.midX, point.y - visible.midY))
        }
        return frames.filter { !$0.value.isEmpty && !$0.value.isNull && $0.value.intersects(viewport) }.min { a, b in
            let da = score(a.value), db = score(b.value)
            if da.0 != db.0 { return da.0 < db.0 }
            if da.1 != db.1 { return da.1 < db.1 }
            return a.key < b.key
        }?.key
    }

    /// Estimate actual raster pixels of a thumbnail object, not the paper's
    /// logical design width. Small objects share the bounded 160px cache.
    static func usesSmallPreview(logicalSize: CGSize, boardUnit: CGFloat, displayScale: CGFloat) -> Bool {
        let pixels = max(logicalSize.width, logicalSize.height) * boardUnit * displayScale
        return pixels.isFinite && pixels > 0 && pixels <= 160
    }
}
