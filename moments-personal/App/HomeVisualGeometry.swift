import Foundation

/// Shared sRGB control tones. Contrast uses the actual composited colour
/// even when a translucent capsule lies over a very light/dark image.
enum MomentGlassTone {
    struct RGB {
        let r:Double,g:Double,b:Double
        init(_ r:Double,_ g:Double,_ b:Double){self.r=r;self.g=g;self.b=b}
        var luminance:Double {
            func linear(_ value:Double)->Double {value<=0.04045 ? value/12.92:pow((value+0.055)/1.055,2.4)}
            return 0.2126*linear(r)+0.7152*linear(g)+0.0722*linear(b)
        }
        func over(_ backdrop:RGB,opacity:Double)->RGB {
            .init(r*opacity+backdrop.r*(1-opacity),g*opacity+backdrop.g*(1-opacity),b*opacity+backdrop.b*(1-opacity))
        }
        func contrast(_ other:RGB)->Double {
            (max(luminance,other.luminance)+0.05)/(min(luminance,other.luminance)+0.05)
        }
    }
    static let ink=RGB(24.0/255,46.0/255,45.0/255)
    // Selection is a luminous lens, not an inverted dark button.
    // Keep the material family consistent on light and dark scenery.
    static let deep=RGB(17.0/255,37.0/255,35.0/255)
    static let light=RGB(232.0/255,241.0/255,236.0/255)
    static let lens=RGB(252.0/255,254.0/255,250.0/255)
    static let white=RGB(1,1,1)
    static let black=RGB(0,0,0)
    static let inactiveOpacity=0.70
    static let selectedOpacity=0.92
    static func foreground(selected:Bool,darkSurface:Bool)->RGB {
        selected ? deep:ink
    }
    static func background(selected:Bool,darkSurface:Bool)->RGB {
        selected ? lens:light
    }
}

/// Shared home and notebook presentation metrics.
/// Presentation only: does not change date or notebook identity.
enum HomeVisualGeometry {
    /// One shared duration for both directions; geometry remains reversible.
    static let notebookFlightDuration: Double = 0.42

    /// Keep the shelf out of the first fold on taller screens without
    /// compressing the calendar or daily ribbon on compact devices.
    static func firstScreenMinimumHeight(_ viewport:CGFloat)->CGFloat {
        guard viewport.isFinite,viewport>=650 else{return 0}
        return max(0,viewport-86)
    }

    static func notebookFlightRemainingDuration(from:CGFloat,to:CGFloat)->Double {
        let distance=Double(min(1,max(0,abs(to-from))))
        return 0.12+(notebookFlightDuration-0.12)*distance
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

    // Match the seven weekday columns without relying on locale-specific
    // firstWeekday settings. Addition by calendar day preserves DST boundaries.
    static func week(containing date: Date, calendar: Calendar) -> [Date?] {
        let offset = calendar.component(.weekday, from: date) - 1
        let firstDay = calendar.startOfDay(for: date)
        return (0..<7).map { calendar.date(byAdding: .day, value: $0-offset, to: firstDay) }
    }

    static func calendarCellHeight(width: CGFloat) -> CGFloat {
        min(55, max(44, width * 0.115))
    }
    static func calendarGridHeight(rows: Int, width: CGFloat, joined: Bool) -> CGFloat {
        22 + 5 + CGFloat(rows) * calendarCellHeight(width:width)
            + CGFloat(max(0,rows - 1)) * (joined ? 0 : 3) + 16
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

    /// A soft binding on the shelf. Paper uses a smaller radius than its cover.
    /// The width is in screen points, not logical artwork coordinates.
    static func cardCornerRadius(width:CGFloat)->CGFloat {
        guard width.isFinite,width>0 else{return 0}
        return min(width/2,min(30,max(12,width*0.125)))
    }

    static func paperRadius(width: CGFloat, reading: CGFloat = 0) -> CGFloat {
        guard width.isFinite, width > 0 else { return 0 }
        let q = min(1, max(0, reading))
        let rail = cardCornerRadius(width:width)
        let reader = cardCornerRadius(width:width)
        return rail + (reader - rail) * q
    }

    /// Approved Material Lab B: a 2–4pt neutral page block, never
    /// the thick, beige physical simulation. Shared by shelf and flight.
    struct NotebookBindingGeometry {
        let frontSize:CGSize
        let edge:CGFloat
        let spine:CGFloat
        let radius:CGFloat
    }
    static func notebookBinding(size:CGSize)->NotebookBindingGeometry {
        let w=size.width.isFinite ? max(1,size.width):1
        let h=size.height.isFinite ? max(1,size.height):1
        let edge=min(max(0,min(w,h)-1),min(4,max(2,w*0.025)))
        let front=CGSize(width:w-edge,height:h-edge)
        let spine=min(front.width*0.16,min(12,max(3,front.width*0.075)))
        return .init(frontSize:front,edge:edge,spine:spine,
                     radius:min(cardCornerRadius(width:front.width),front.height/2))
    }

    struct CoverFlight {
        let travel: CGFloat
        let angle: Double
        let paperOpacity: Double
        let coverOpacity: Double
        let lift: CGFloat
        let tilt: Double
        let progress: CGFloat

        // Reverse along the same path. A book low on the shelf must first
        // follow an upward drag, even though its final destination is below.
        func centerY(from shelf: CGFloat, to rail: CGFloat) -> CGFloat {
            let delta = shelf - rail
            let arc = sin(progress * CGFloat.pi)
            let weight = HomeVisualGeometry.phase(delta, from: 0, to: 180)
            let remainder = 1 - travel
            let y = rail + delta * remainder * (1 - weight * travel)
            return y + lift - (14 + 24 * weight) * arc
        }
    }

    static func coverFlight(_ progress: CGFloat, referenceWidth: CGFloat) -> CoverFlight {
        let p = progress.isFinite ? min(1, max(0, progress)) : 0
        let travel = phase(p, from: 0, to: 1)
        let bend: CGFloat = p == 0 || p == 1 ? 0 : sin(p * .pi)
        let arc = sin(phase(p, from: 0, to: 0.77) * CGFloat.pi)
        return CoverFlight(travel: travel,
                           angle: -25 * Double(bend),
                           paperOpacity: Double(phase(p, from: 0.11, to: 0.33)),
                           coverOpacity: Double(1 - phase(p, from: 0.59, to: 0.84)),
                           lift: -CGFloat(10) * max(CGFloat.zero, referenceWidth) / CGFloat(403) * arc,
                           tilt: -Double(arc),
                           progress: p)
    }
}
