import Foundation

/// Normalized placement within a share hero's safe area. Source media is immutable.
struct StickerSharePlacement: Codable, Equatable {
    var zoom: Double = 1
    var x: Double = 0
    var y: Double = 0
    // Absent in older saved preferences: preserve their original normalized sizing.
    var baseWidthFraction: Double? = nil
    static let initial = Self(baseWidthFraction: 0.34)
    private var widthFraction: Double { baseWidthFraction ?? 0.65 }
    private var heightFraction: Double { baseWidthFraction == nil ? 0.72 : 0.65 }
    var valid: Bool { zoom.isFinite && x.isFinite && y.isFinite && (0.4...1.25).contains(zoom) && (-1...1).contains(x) && (-1...1).contains(y) && (baseWidthFraction.map { $0.isFinite && (0.1...0.65).contains($0) } ?? true) }

    func frame(in area: CGSize) -> CGRect {
        guard area.width.isFinite, area.height.isFinite, area.width > 0, area.height > 0,
              zoom.isFinite, x.isFinite, y.isFinite else { return .zero }
        let z = min(1.25, max(0.4, zoom))
        let w = area.width * widthFraction * z, h = area.height * heightFraction * z
        let mx = (area.width * 0.92 - w) / 2, my = (area.height * 0.94 - h) / 2
        return CGRect(x: (area.width - w)/2 + min(1,max(-1,x))*mx,
                      y: (area.height - h)/2 + min(1,max(-1,y))*my, width:w,height:h)
    }

    func adjusted(in area: CGSize, delta: CGSize = .zero, multiplier: CGFloat = 1, anchor: CGPoint? = nil) -> Self {
        let old = frame(in: area)
        guard old.width > 0, old.height > 0, multiplier.isFinite, multiplier > 0,
              delta.width.isFinite, delta.height.isFinite else { return self }
        let a = anchor ?? CGPoint(x: area.width/2,y: area.height/2)
        guard a.x.isFinite, a.y.isFinite else { return self }
        let next = min(1.25, max(0.4, zoom * multiplier))
        let r = next / min(1.25,max(0.4,zoom))
        let w = old.width*r, h = old.height*r
        let mx = (area.width*0.92-w)/2, my = (area.height*0.94-h)/2
        let cx = a.x+(old.midX-a.x)*r+delta.width-area.width/2
        let cy = a.y+(old.midY-a.y)*r+delta.height-area.height/2
        return Self(zoom:next,x:mx > 0 ? min(1,max(-1,cx/mx)) : 0,
                    y:my > 0 ? min(1,max(-1,cy/my)) : 0, baseWidthFraction:baseWidthFraction)
    }
}
