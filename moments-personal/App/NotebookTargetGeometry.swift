import Foundation

/// Vertical target list scrolling is intentionally separate from board pan.
/// The same edge zone suppresses dwell to avoid selecting a moving row.
enum NotebookTargetGeometry {
    static func scrollVelocity(point: CGPoint, viewport: CGRect) -> CGFloat {
        guard !viewport.isNull, !viewport.isEmpty, viewport.contains(point),
              point.x.isFinite, point.y.isFinite else { return 0 }
        let margin = min(40, viewport.height / 5)
        guard margin > 0 else { return 0 }
        let top = max(0, 1 - (point.y - viewport.minY) / margin)
        let bottom = max(0, 1 - (viewport.maxY - point.y) / margin)
        return (bottom * bottom - top * top) * 360
    }
}
