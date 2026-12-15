import Foundation

/// Reference-space geometry from Moments-Materials(1).html.
/// Presentation only: does not change date or notebook identity.
enum HomeVisualGeometry {
    static func rows(leading: Int, days: Int) -> Int {
        guard (0...6).contains(leading), (28...31).contains(days) else { return 0 }
        return (leading + days + 6) / 7
    }

    static func phase(_ progress: CGFloat, from lower: CGFloat, to upper: CGFloat) -> CGFloat {
        guard upper > lower, progress.isFinite else { return 0 }
        let t = max(0, min(1, (progress - lower) / (upper - lower)))
        return t * t * (3 - 2 * t)
    }

    /// HTML flight(): the reader backdrop reaches full strength at 45% of
    /// the flight, while navigation follows travel and chrome follows paper.
    static func readerBackdrop(_ progress: CGFloat) -> CGFloat {
        phase(progress, from: 0, to: 0.45)
    }

    static func readerChrome(_ progress: CGFloat) -> CGFloat {
        phase(progress, from: 0.37, to: 1)
    }

    static func dockOpacity(_ progress: CGFloat) -> CGFloat {
        1 - phase(progress, from: 0, to: 0.77)
    }

    struct CoverFlight {
        let travel: CGFloat
        let angle: Double
        let paperOpacity: Double
        let coverOpacity: Double
        let lift: CGFloat
        let tilt: Double
    }

    static func coverFlight(_ progress: CGFloat, referenceWidth: CGFloat) -> CoverFlight {
        let travel = phase(progress, from: 0, to: 0.77)
        let turn = phase(progress, from: 0.29, to: 0.92)
        let arc = sin(travel * .pi)
        return CoverFlight(travel: travel,
                           angle: -148 * Double(turn),
                           paperOpacity: Double(phase(progress, from: 0.37, to: 1)),
                           // SwiftUI rotation3DEffect does not hide the back face.
                           // Remove it as it passes edge-on, not at an arbitrary end frame.
                           coverOpacity: Double(1 - phase(turn, from: 89.0 / 148, to: 91.0 / 148)),
                           lift: -18 * max(0, referenceWidth) / 403 * arc,
                           tilt: -2 * Double(arc))
    }
}
