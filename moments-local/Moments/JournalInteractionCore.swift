import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// Shared by the iOS spike and the production capture path when the gate passes.
enum JournalDropTarget: Equatable {
    case page(String), newDate, collection
}

enum JournalDropIntent: Equatable {
    case automatic(String), precise(String, CGPoint), chooseDate, collect, cancel
}

struct JournalDropSession {
    enum Phase: Equatable { case dragging, opening, expanded, dates, ended }
    let id = UUID()
    private(set) var phase: Phase = .dragging
    private(set) var target: JournalDropTarget?
    private(set) var point: CGPoint = .zero
    private var anchor: CGPoint = .zero
    private var since: TimeInterval = 0
    private var movedInCanvas = false
    static let dwell: TimeInterval = 0.7
    static let tolerance: CGFloat = 12

    mutating func move(to point: CGPoint, over hit: JournalDropTarget?, at time: TimeInterval, canvas: CGPoint? = nil) {
        guard phase != .ended else { return }
        let moved = point != self.point
        self.point = point
        if phase == .expanded {
            if moved && canvas != nil { movedInCanvas = true }
            return
        }
        guard phase == .dragging || phase == .dates else { return }
        if hit != target || hypot(point.x - anchor.x, point.y - anchor.y) > Self.tolerance {
            target = hit
            anchor = point
            since = time
        }
    }

    mutating func tick(at time: TimeInterval) -> JournalDropTarget? {
        guard phase == .dragging || phase == .dates, time - since >= Self.dwell,
              let target, target != .collection else { return nil }
        switch target {
        case .newDate: phase = .dates; self.target = nil
        case .page: phase = .opening
        case .collection: return nil
        }
        return target
    }

    mutating func opened() {
        guard phase == .opening else { return }
        phase = .expanded
        movedInCanvas = false
    }

    mutating func release(over hit: JournalDropTarget?, canvas: CGPoint? = nil) -> JournalDropIntent {
        guard phase != .ended else { return .cancel }
        defer { phase = .ended }
        switch phase {
        case .opening:
            if hit == target, case .page(let day) = target { return .automatic(day) }
        case .expanded:
            if case .page(let day) = target {
                if movedInCanvas, let canvas { return .precise(day, canvas) }
                if !movedInCanvas, hit == target { return .automatic(day) }
            }
        case .dragging, .dates:
            switch hit {
            case .page(let day): return .automatic(day)
            case .newDate: return .chooseDate
            case .collection: return .collect
            case nil: break
            }
        case .ended: break
        }
        return .cancel
    }

    mutating func cancel() { phase = .ended }
}

struct JournalAutoPlacement {
    struct Result: Equatable { let rect: CGRect; let pageHeight: CGFloat }
    static let width: CGFloat = 360
    static let segment: CGFloat = 480
    static let maxHeight: CGFloat = 2880
    static let margin: CGFloat = 16
    static let gap: CGFloat = 12

    static func size(aspect: CGFloat, longEdge: CGFloat = 120) -> CGSize? {
        guard aspect.isFinite, aspect > 0, longEdge.isFinite, longEdge > 0, longEdge <= width - 2 * margin else { return nil }
        return aspect >= 1 ? CGSize(width: longEdge, height: longEdge / aspect)
            : CGSize(width: longEdge * aspect, height: longEdge)
    }

    static func preciseRect(at point: CGPoint, size: CGSize, pageHeight: CGFloat) -> CGRect? {
        guard CGRect(x: 0, y: 0, width: width, height: pageHeight).contains(point) else { return nil }
        return CGRect(x: min(width - size.width, max(0, point.x - size.width / 2)),
                      y: min(pageHeight - size.height, max(0, point.y - size.height / 2)),
                      width: size.width, height: size.height)
    }

    static func place(size: CGSize, pageHeight: CGFloat, occupied: [CGRect]) -> Result? {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              size.width <= width - 2 * margin, pageHeight.isFinite, pageHeight >= segment,
              pageHeight <= maxHeight, pageHeight.truncatingRemainder(dividingBy: segment) == 0,
              occupied.count < 200, occupied.allSatisfy({ !$0.isNull && !$0.isInfinite && !$0.isEmpty }) else { return nil }
        let padded = occupied.map { $0.insetBy(dx: -gap, dy: -gap) }
        var height = pageHeight
        while height <= maxHeight {
            var y = margin
            while y + size.height <= height - margin {
                var x = margin
                while x + size.width <= width - margin {
                    let candidate = CGRect(origin: CGPoint(x: x, y: y), size: size)
                    if !padded.contains(where: { $0.intersects(candidate) }) {
                        return Result(rect: candidate, pageHeight: height)
                    }
                    x += 8
                }
                y += 8
            }
            height += segment
        }
        return nil
    }
}
