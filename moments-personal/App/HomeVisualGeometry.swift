import Foundation

/// Reference-space geometry from Moments-Materials(1).html.
/// Presentation only: does not change date or notebook identity.
enum HomeVisualGeometry {
    /// One shared duration for both directions; geometry remains reversible.
    static let notebookFlightDuration: Double = 0.44

    struct ShelfPose {
        var scale:CGFloat
        var lift:CGFloat
        var opacity:Double

        func frame(_ bounds:CGRect)->CGRect {
            let width=bounds.width*scale
            return CGRect(x:bounds.midX-width/2,y:bounds.minY+lift,width:width,height:bounds.height*scale)
        }
    }

    /// A common top anchor for the scrolling cover and its detached flight.
    static func shelfPose(top:CGFloat,height:CGFloat,enabled:Bool)->ShelfPose {
        let t:CGFloat = enabled && height>1 ? phase(top/height,from:0.57,to:1) : 0
        return ShelfPose(scale:1-0.055*t,lift:16*t,opacity:Double(1-0.22*t))
    }

    /// Only an unoccupied visible region may dismiss the browse/read surface.
    static func isBlank(_ point: CGPoint, viewport: CGRect, occupied: [CGRect], tolerance: CGFloat = 6) -> Bool {
        guard !viewport.isEmpty, viewport.contains(point), !occupied.isEmpty else { return false }
        return !occupied.contains { !$0.isEmpty && $0.insetBy(dx: -tolerance, dy: -tolerance).contains(point) }
    }
    static func readerReturnLift(_ progress: CGFloat) -> CGFloat {
        guard progress.isFinite else { return 0 }
        return -32 * sin(min(1,max(0,progress))*CGFloat.pi)
    }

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

    /// Shared time coordinate for every non-representative daily sticker.
    /// Invert the reference CSS cubic-bezier(.2,.76,.22,1), rather than
    /// starting an independent animation when a lazy tile is mounted.
    static func dailyEntranceProgress(elapsed: TimeInterval) -> CGFloat {
        guard elapsed.isFinite else { return 1 }
        let x = max(0,min(1,elapsed/0.45))
        guard x > 0, x < 1 else { return CGFloat(x) }
        func cubic(_ t: Double, _ p1: Double, _ p2: Double) -> Double {
            let u = 1-t
            return 3*u*u*t*p1 + 3*u*t*t*p2 + t*t*t
        }
        var lo=0.0,hi=1.0
        for _ in 0..<20 {
            let mid=(lo+hi)/2
            if cubic(mid,0.2,0.22)<x {lo=mid} else {hi=mid}
        }
        return CGFloat(cubic((lo+hi)/2,0.76,1))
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
        // Travel and the hinge start overlapping early rather than
        // making the book first enlarge and only then open.
        let turn = phase(progress, from: 0.16, to: 0.89)
        let arc = sin(travel * .pi)
        return CoverFlight(travel: travel,
                           angle: -148 * Double(turn),
                           paperOpacity: Double(phase(progress, from: 0.22, to: 0.84)),
                           // SwiftUI rotation3DEffect does not hide the back face.
                           // Remove it as it passes edge-on, not at an arbitrary end frame.
                           coverOpacity: Double(1 - phase(turn, from: 89.0 / 148, to: 91.0 / 148)),
                           lift: -CGFloat(18) * max(CGFloat(0), referenceWidth) / CGFloat(403) * arc,
                           tilt: -2 * Double(arc))
    }
}
