import SwiftUI
import UIKit

/// The 340 logical point basis never changes when the visible board expands.
struct PaperBoardGeometry: Equatable {
    static let basis: CGFloat = 340
    static let limit: ClosedRange<Double> = -1000...1000
    static let initial = CGRect(x: 0, y: 0, width: 340, height: 340)
    let extent: CGRect
    let unit: CGFloat

    var size: CGSize { CGSize(width: extent.width * unit, height: extent.height * unit) }
    func local(_ point: LayerPoint) -> CGPoint {
        CGPoint(x: (point.x * Self.basis - extent.minX) * unit,
                y: (point.y * Self.basis - extent.minY) * unit)
    }
    func logical(_ point: CGPoint) -> LayerPoint {
        LayerPoint(x: Self.clamp((point.x / max(0.000001, unit) + extent.minX) / Self.basis),
                   y: Self.clamp((point.y / max(0.000001, unit) + extent.minY) / Self.basis))
    }
    func scrollDelta(to next: PaperBoardGeometry, keeping anchor: LayerPoint) -> CGPoint {
        let before = local(anchor), after = next.local(anchor)
        return CGPoint(x: after.x - before.x, y: after.y - before.y)
    }
    static func anchoredTranslation(center: CGPoint, anchor: CGPoint, scale: CGFloat,
                                    radians: Double, drag: CGSize) -> CGSize {
        let x = (center.x - anchor.x) * scale, y = (center.y - anchor.y) * scale
        return CGSize(width: anchor.x + x * cos(radians) - y * sin(radians) - center.x + drag.width,
                      height: anchor.y + x * sin(radians) + y * cos(radians) - center.y + drag.height)
    }
    static func clamp(_ n: Double) -> Double { min(limit.upperBound, max(limit.lowerBound, n)) }
    static func occupied(_ items: [PersonalLayer]) -> CGRect {
        items.reduce(CGRect.null) { rect, item in
            let size = item.rotatedSize(item.logicalSize())
            return rect.union(CGRect(x: item.at.x * basis - size.width / 2,
                                     y: item.at.y * basis - size.height / 2,
                                     width: size.width, height: size.height))
        }
    }
    static func fitted(_ items: [PersonalLayer]) -> CGRect {
        let occupied = occupied(items)
        return occupied.isNull ? initial : occupied.insetBy(dx: -24, dy: -24)
    }
    static func extent(_ items: [PersonalLayer], reserve: CGRect? = nil) -> CGRect {
        (reserve ?? initial).union(fitted(items))
    }
    static func fitZoom(extent: CGRect, viewport: CGSize, baseWidth: CGFloat) -> CGFloat {
        let base = max(1, baseWidth) / basis
        return min(4, max(0.00001, min(max(1, viewport.width - 50) / max(1, extent.width),
                                       max(1, viewport.height - 150) / max(1, extent.height)) / base))
    }
    static func logicalDrop(_ point: LayerPoint, canvas: CGRect, basisFrame: CGRect?) -> LayerPoint {
        guard let basisFrame, basisFrame.width > 0 else {
            return LayerPoint(x: point.x, y: point.y * canvas.height / max(1, canvas.width))
        }
        return LayerPoint(x: clamp((canvas.minX + point.x * canvas.width - basisFrame.minX) / basisFrame.width),
                          y: clamp((canvas.minY + point.y * canvas.height - basisFrame.minY) / basisFrame.width))
    }
}

/// Pan-triggered expansion, with native UIScrollView momentum. Do not grow
/// for programmatic fitting or keyboard-driven changes in content offset.
@MainActor
final class PaperBoardScroll: NSObject, ObservableObject {
    private weak var scroll: UIScrollView?
    var onGrow: ((CGFloat, CGFloat) -> Void)?
    private var lastGrowth: TimeInterval = 0
    private var pendingDelta = CGPoint.zero
    private var flushScheduled = false
    private var scrollGeneration = 0
    func connect(_ view: UIScrollView) {
        guard scroll !== view else { return }
        scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
        scroll = view
        scrollGeneration += 1
        pendingDelta = .zero
        flushScheduled = false
        view.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
    }
    @objc private func pan(_ recognizer: UIPanGestureRecognizer) {
        guard let scroll, recognizer.state == .changed else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastGrowth > 0.35 else { return }
        let speed = recognizer.velocity(in: scroll), inset = scroll.adjustedContentInset
        let minX = -inset.left, minY = -inset.top
        let maxX = max(minX, scroll.contentSize.width - scroll.bounds.width + inset.right)
        let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
        let dx: CGFloat = speed.x < -70 && scroll.contentOffset.x > maxX - 30 ? 1 :
            speed.x > 70 && scroll.contentOffset.x < minX + 12 ? -1 : 0
        let dy: CGFloat = speed.y < -70 && scroll.contentOffset.y > maxY - 30 ? 1 :
            speed.y > 70 && scroll.contentOffset.y < minY + 12 ? -1 : 0
        guard dx != 0 || dy != 0 else { return }
        lastGrowth = now
        onGrow?(dx, dy)
    }
    func cancelRebase() {
        pendingDelta = .zero
        scrollGeneration += 1
        flushScheduled = false
    }

    func preserveOrigin(delta: CGPoint) {
        guard scroll != nil, delta != .zero, delta.x.isFinite, delta.y.isFinite else { return }
        pendingDelta.x += delta.x; pendingDelta.y += delta.y
        guard !flushScheduled else { return }
        flushScheduled = true
        let generation = scrollGeneration
        DispatchQueue.main.async { [weak self] in
            guard let self, self.scrollGeneration == generation, let scroll = self.scroll else { return }
            self.flushScheduled = false
            let delta = self.pendingDelta
            self.pendingDelta = .zero
            scroll.layoutIfNeeded()
            let inset = scroll.adjustedContentInset
            let minX = -inset.left, minY = -inset.top
            let maxX = max(minX, scroll.contentSize.width - scroll.bounds.width + inset.right)
            let maxY = max(minY, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
            let offset = scroll.contentOffset
            scroll.setContentOffset(CGPoint(x: min(maxX, max(minX, offset.x + delta.x)),
                                            y: min(maxY, max(minY, offset.y + delta.y))), animated: false)
        }
    }
}
