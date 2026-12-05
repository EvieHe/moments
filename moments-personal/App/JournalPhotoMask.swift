import SwiftUI
import UIKit

extension JournalRGB {
    var color: Color { Color(red: r, green: g, blue: b) }
    init?(color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        self.init(r: Double(r), g: Double(g), b: Double(b))
        guard valid else { return nil }
    }
}

struct JournalPhotoMask: Shape {
    let shape: JournalPhotoShape
    var fraction: Double?
    var legacyRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        switch shape {
        case .original, .square:
            let radius = fraction.map { EditorV3Geometry.radius($0, size: rect.size) } ?? legacyRadius
            return Path(roundedRect: rect, cornerRadius: radius)
        case .circle: return Path(ellipseIn: rect)
        case .star:
            var path = Path()
            for index in 0..<10 {
                let angle = Double(index) * .pi / 5 - .pi / 2
                let radius = index.isMultiple(of: 2) ? 0.5 : 0.235
                let point = CGPoint(x: rect.midX + cos(angle)*rect.width*radius,
                                    y: rect.midY + sin(angle)*rect.height*radius)
                if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            return path
        case .stamp:
            // Regular inset semicircular scallops around all four sides.
            var path = Path()
            let corners = [CGPoint(x: rect.minX,y:rect.minY), CGPoint(x:rect.maxX,y:rect.minY),
                CGPoint(x:rect.maxX,y:rect.maxY), CGPoint(x:rect.minX,y:rect.maxY)]
            path.move(to: corners[0])
            for i in 0..<4 {
                let a = corners[i], b = corners[(i+1)%4]
                let dx = (b.x-a.x)/8, dy = (b.y-a.y)/8
                for j in 0..<8 {
                    let start = CGPoint(x:a.x+CGFloat(j)*dx,y:a.y+CGFloat(j)*dy)
                    let end = CGPoint(x:start.x+dx,y:start.y+dy)
                    path.addQuadCurve(to: end, control: CGPoint(x:(start.x+end.x)/2-dy*0.75,
                        y:(start.y+end.y)/2+dx*0.75))
                }
            }
            path.closeSubpath()
            return path
        }
    }
}
