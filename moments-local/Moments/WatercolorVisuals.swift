import SwiftUI

// V1.1 visual-only components. All texture, paint and illustration layers are
// decorative, clipped to their proposed bounds, and never intercept input.
// No changes to ButtonStyle, gesture recognizers, routing or business states.
struct WatercolorEdge: Shape {
    var radius: CGFloat = 15
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        let r = max(0, min(radius, min(w, h) * 0.44))
        let jitter = min(1.4, min(w,h) * 0.025)
        var p = Path()
        p.move(to: CGPoint(x:x+r,y:y+jitter))
        p.addQuadCurve(to: CGPoint(x:x+w-r,y:y+jitter), control: CGPoint(x:x+w*0.49,y:y-jitter))
        p.addQuadCurve(to: CGPoint(x:x+w-jitter,y:y+r), control: CGPoint(x:x+w,y:y))
        p.addQuadCurve(to: CGPoint(x:x+w-jitter,y:y+h-r), control: CGPoint(x:x+w+jitter,y:y+h*0.48))
        p.addQuadCurve(to: CGPoint(x:x+w-r,y:y+h-jitter), control: CGPoint(x:x+w,y:y+h))
        p.addQuadCurve(to: CGPoint(x:x+r,y:y+h-jitter), control: CGPoint(x:x+w*0.53,y:y+h+jitter))
        p.addQuadCurve(to: CGPoint(x:x+jitter,y:y+h-r), control: CGPoint(x:x,y:y+h))
        p.addQuadCurve(to: CGPoint(x:x+jitter,y:y+r), control: CGPoint(x:x-jitter,y:y+h*0.51))
        p.addQuadCurve(to: CGPoint(x:x+r,y:y+jitter), control: CGPoint(x:x,y:y))
        p.closeSubpath()
        return p
    }
}

struct WatercolorBackdrop: View {
    var body: some View {
        GeometryReader { proxy in
            Image("watercolor-ivory")
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .background(Paper.background)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum WatercolorTone {
    case paper, rose, selected, primary, sage, cream
    var color: Color {
        switch self {
        case .paper: return Paper.canvas.opacity(0.82)
        case .rose: return Color(red: 0.95, green: 0.85, blue: 0.81).opacity(0.65)
        case .selected: return Color(red: 0.92, green: 0.76, blue: 0.70).opacity(0.72)
        case .primary: return Color(red: 0.91, green: 0.72, blue: 0.66).opacity(0.78)
        case .sage: return Color(red: 0.89, green: 0.90, blue: 0.83).opacity(0.88)
        case .cream: return Color(red: 0.99, green: 0.94, blue: 0.85).opacity(0.82)
        }
    }
}

struct WatercolorSurface: View {
    var radius: CGFloat = 15
    var tone: WatercolorTone = .paper
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image("watercolor-control").resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                tone.color
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipShape(WatercolorEdge(radius: radius))
            .overlay {
                WatercolorEdge(radius: radius)
                    .stroke(Paper.paintBorder.opacity(0.80), lineWidth: 1.25)
                    .padding(0.8)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct WatercolorBorder: View {
    var radius: CGFloat = 16
    var overPhoto = false
    var body: some View {
        ZStack {
            WatercolorEdge(radius: radius)
                .stroke(overPhoto ? Paper.canvas.opacity(0.88) : Paper.paintBorder, lineWidth: 1.2)
            WatercolorEdge(radius: max(2,radius-2))
                .stroke(overPhoto ? Paper.paintBorder.opacity(0.8) : Paper.accent.opacity(0.18), lineWidth: 0.7)
                .padding(2.5)
        }
        .padding(0.7)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum MomentsArt {
    static let ribbon = "a14-rose-ribbon"
    static let envelope = "a12-sealed-envelope"
    static let gift = "a15-floral-gift-box"
    static let hands = "a08-holding-hands"
    static let cafe = "a07-cafe-for-two"
    static let time = "a17-lakeside-town"
    static func wish(_ theme: String) -> String {
        switch theme {
        case "户外": return "a04-picnic-basket"
        case "宅家": return "a03-french-cottage"
        case "美食": return "a02-breakfast-coffee"
        case "旅行": return "a11-travel-suitcase"
        default: return "a01-flower-vase"
        }
    }
    static func voucher(_ title: String) -> String {
        if title.contains("早餐") || title.contains("咖啡") || title.contains("美食") { return "a02-breakfast-coffee" }
        if title.contains("蛋糕") || title.contains("生日") { return "a16-strawberry-cake" }
        if title.contains("电影") { return "a13-floral-ticket" }
        if title.contains("旅行") { return "a11-travel-suitcase" }
        return ribbon
    }
}

struct WatercolorArt: View {
    let name: String
    var body: some View {
        Image(name).resizable().scaledToFit()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

extension View {
    func watercolorSurface(radius: CGFloat = 15, tone: WatercolorTone = .paper) -> some View {
        background { WatercolorSurface(radius: radius, tone: tone) }
    }
    func watercolorPrimary(radius: CGFloat = 17) -> some View {
        foregroundStyle(Paper.paintInk)
            .watercolorSurface(radius: radius, tone: .primary)
    }
    func watercolorSecondary(radius: CGFloat = 17) -> some View {
        foregroundStyle(Paper.paintInk)
            .watercolorSurface(radius: radius, tone: .paper)
    }
    func watercolorSelection(_ selected: Bool, radius: CGFloat = 14) -> some View {
        background {
            if selected { WatercolorSurface(radius: radius, tone: .selected) }
        }
    }
    func watercolorPage() -> some View {
        background { WatercolorBackdrop().ignoresSafeArea() }
    }
}


// V1.2 calendar paint: an intentionally asymmetric oval, drawn at the cell's
// proposed size. The state never changes the cell's hit-test geometry.
struct CalendarPaintShape: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.minX, y = rect.minY, w = rect.width, h = rect.height
        var p = Path()
        p.move(to: CGPoint(x: x + w * 0.49, y: y + h * 0.025))
        p.addCurve(to: CGPoint(x: x + w * 0.975, y: y + h * 0.47),
                   control1: CGPoint(x: x + w * 0.79, y: y - h * 0.015),
                   control2: CGPoint(x: x + w * 0.99, y: y + h * 0.20))
        p.addCurve(to: CGPoint(x: x + w * 0.53, y: y + h * 0.975),
                   control1: CGPoint(x: x + w * 0.98, y: y + h * 0.77),
                   control2: CGPoint(x: x + w * 0.80, y: y + h * 0.99))
        p.addCurve(to: CGPoint(x: x + w * 0.025, y: y + h * 0.52),
                   control1: CGPoint(x: x + w * 0.24, y: y + h * 1.0),
                   control2: CGPoint(x: x + w * 0.015, y: y + h * 0.81))
        p.addCurve(to: CGPoint(x: x + w * 0.49, y: y + h * 0.025),
                   control1: CGPoint(x: x + w * 0.01, y: y + h * 0.22),
                   control2: CGPoint(x: x + w * 0.25, y: y + h * 0.07))
        p.closeSubpath()
        return p
    }
}

struct CalendarPaintWash: View {
    var selected: Bool
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Image("watercolor-control")
                    .resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                (selected ? WatercolorTone.selected.color : WatercolorTone.paper.color)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipShape(CalendarPaintShape())
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CalendarInkRing: View {
    var selected: Bool
    var body: some View {
        ZStack {
            CalendarPaintShape()
                .stroke(Paper.accent.opacity(selected ? 0.88 : 0.58),
                        lineWidth: selected ? 1.4 : 1.05)
            CalendarPaintShape()
                .stroke(Paper.paintBorder.opacity(0.42), lineWidth: 0.55)
                .padding(2.2)
                .rotationEffect(.degrees(8))
        }
        .padding(0.8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
