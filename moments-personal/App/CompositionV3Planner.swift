import Foundation

/// Portable, deterministic composition geometry. No I/O, persistence or UIKit.
/// Rectangles are conservative collision bounds; alpha overlap is a later adapter.
enum CompositionV3Planner {
    enum Style: String, CaseIterable, Sendable {
        case collection, editorial, scatter, collage, flow, focus
    }
    enum Preset: String, CaseIterable, Sendable {
        case littleThings = "little-things", foodDiary = "food-diary", slowDays = "slow-days"
        case objectStory = "object-story", moodboard, dayByDay = "day-by-day", paperJourney = "paper-journey"
        var capacity: Int {
            switch self {
            case .littleThings: return 12
            case .foodDiary, .moodboard: return 6
            case .slowDays: return 3
            case .objectStory: return 14
            case .dayByDay, .paperJourney: return 5
            }
        }
        var style: Style {
            switch self {
            case .littleThings: return .collection
            case .foodDiary: return .editorial
            case .slowDays: return .scatter
            case .objectStory, .dayByDay, .paperJourney: return .flow
            case .moodboard: return .collage
            }
        }
    }
    enum Failure: Error { case invalidInput, insufficientSpace }
    struct Placement: Equatable {
        let index: Int
        let section: Int
        let frame: CGRect
        let scale: CGFloat
    }
    static let width: CGFloat = 340
    static let height: CGFloat = 340 * 4 / 3
    static func sectionCounts(_ count: Int, capacity: Int) -> [Int] {
        guard count > 0, capacity > 0 else { return [] }
        let pages = 1 + (count - 1) / capacity
        return (0..<pages).map { count / pages + ($0 < count % pages ? 1 : 0) }
    }
    /// Source dimensions are rotated bounding sizes at unit scale, not bitmap crops.
    /// Existing rotation and all appearance fields can therefore remain unchanged.
    static func plan(_ sizes: [CGSize], style: Style, preset: Preset? = nil,
                     avoiding fixed: [CGRect] = []) throws -> [Placement] {
        guard sizes.count <= 10_000, sizes.allSatisfy({ $0.width.isFinite && $0.height.isFinite && $0.width > 0 && $0.height > 0 }),
              fixed.allSatisfy({ !$0.isNull && !$0.isInfinite && $0.minX.isFinite && $0.minY.isFinite && $0.width.isFinite && $0.height.isFinite }) else { throw Failure.invalidInput }
        let effective = preset?.style ?? style
        let capacity = preset?.capacity ?? (effective == .scatter ? 6 : effective == .focus ? 5 : 12)
        let counts = sectionCounts(sizes.count, capacity: capacity)
        var placements: [Placement] = []
        var offset = 0
        var top: CGFloat = 0
        for (section, count) in counts.enumerated() {
            let slots = slots(count, style: effective, preset: preset)
            guard slots.count == count else { throw Failure.insufficientSpace }
            // Fit without stretching or clipping; keep the store's scale bounds.
            let local = try slots.enumerated().map { i, slot -> Placement in
                let size = sizes[offset+i]
                let scale = min(2.5, slot.width / size.width, slot.height / size.height)
                guard scale >= 0.25 else { throw Failure.insufficientSpace }
                let w = size.width * scale, h = size.height * scale
                return Placement(index: offset+i, section: section,
                    frame: CGRect(x: slot.midX-w/2, y: slot.midY-h/2, width: w, height: h), scale: scale)
            }
            // Preserve locked, text and manual-decoration geometry. Only move the
            // section when its planned art would intersect a fixed object.
            for _ in 0...fixed.count {
                let hits = fixed.filter { obstacle in local.contains { $0.frame.offsetBy(dx:0,dy:top).insetBy(dx:-2,dy:-2).intersects(obstacle) } }
                guard !hits.isEmpty else { break }
                top = max(top+4, (hits.map(\.maxY).max() ?? top)+24)
            }
            for p in local {
                let frame = p.frame.offsetBy(dx:0,dy:top)
                guard frame.minX >= 0, frame.maxX <= width+0.001, frame.maxY <= 339_976,
                      !fixed.contains(where: { frame.insetBy(dx:-2,dy:-2).intersects($0) }) else { throw Failure.insufficientSpace }
                placements.append(.init(index:p.index, section:section, frame:frame, scale:p.scale))
            }
            top += height+16
            offset += count
        }
        return placements
    }
    private static func slots(_ n: Int, style: Style, preset: Preset?) -> [CGRect] {
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
            CGRect(x:(x-w/2)*width,y:(y-h/2)*height,width:w*width,height:h*height)
        }
        // The approved V3 standard-count anchors, fitted conservatively to
        // nonoverlapping cells. Do not substitute this for alpha-mask fidelity.
        if preset == .slowDays && n == 3 { return [box(0.25,0.25,0.38,0.22),box(0.74,0.49,0.29,0.30),box(0.28,0.77,0.39,0.32)] }
        if preset == .foodDiary && n == 5 { return [box(0.26,0.29,0.38,0.22),box(0.72,0.30,0.42,0.22),box(0.44,0.52,0.32,0.20),box(0.29,0.76,0.39,0.22),box(0.75,0.76,0.29,0.22)] }
        if preset == .littleThings && n == 9 { return (0..<9).map { box(0.23+CGFloat($0%3)*0.27,0.29+CGFloat($0/3)*0.22,0.24,0.20) } }
        if preset == .dayByDay || preset == .paperJourney {
            let voyage = preset == .paperJourney
            let start: CGFloat = voyage ? 0.15 : 0.23
            let end: CGFloat = voyage ? 0.66 : 0.79
            let step = n > 1 ? (end-start)/CGFloat(n-1) : 0
            return (0..<n).map { i in box(i%2==0 ? (voyage ? 0.30 : 0.36) : (voyage ? 0.70 : 0.66),n==1 ? (start+end)/2 : start+CGFloat(i)*step,voyage ? 0.17 : 0.18,voyage ? 0.095 : 0.115) }
        }
        if n == 1 { return [box(0.5,0.49,0.68,0.60)] }
        if style == .focus || (style == .editorial && n <= 4) {
            let hero = box(0.50,0.33,0.72,0.42)
            let cell = 0.84 / CGFloat(n-1)
            return [hero]+(0..<(n-1)).map { box(0.08+cell*(CGFloat($0)+0.5),0.75,cell-0.02,0.27) }
        }
        if style == .scatter && n <= 3 {
            return Array([box(0.27,0.25,0.39,0.30),box(0.73,0.52,0.36,0.30),box(0.27,0.77,0.39,0.26)].prefix(n))
        }
        let cols = n <= 4 ? 2 : (n <= 12 ? 3 : 4)
        let rows = 1+(n-1)/cols
        let rowCounts = sectionCounts(n, capacity: cols)
        let margin: CGFloat = style == .collage ? 0.12 : 0.065
        let start: CGFloat = preset == nil ? 0.08 : 0.16
        let end: CGFloat = 0.90
        let rowH = (end-start)/CGFloat(rows)
        var result: [CGRect] = []
        for (row,count) in rowCounts.enumerated() {
            let cell = (1-2*margin)/CGFloat(count)
            var x = margin
            for col in 0..<count {
                let weight: CGFloat = (style == .editorial || style == .collage || style == .flow) && count > 1 ? (col == row%count ? 1.24 : 1-0.24/CGFloat(count-1)) : 1
                let w = cell*weight
                let gap: CGFloat = style == .collage ? 0.012 : 0.025
                let dy: CGFloat = style == .flow || style == .scatter ? (col%2==0 ? -0.035 : 0.035)*rowH : 0
                result.append(box(x+w/2,start+rowH*(CGFloat(row)+0.5)+dy,w-gap,rowH*(style == .collage ? 0.94 : 0.83)))
                x += w
            }
        }
        return result
    }
}
