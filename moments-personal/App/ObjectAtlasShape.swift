import Foundation

/// A bounded silhouette sampled in full bitmap coordinates (including any
/// transparent margins). Does not crop, resample or modify persistent media.
struct ObjectAtlasShape: Sendable {
    static let side = 32
    let occupied: [Bool]
    let darkness: CGFloat
    let sourceLongEdge: CGFloat?
    init(occupied: [Bool], darkness: CGFloat, sourceLongEdge: CGFloat? = nil) {
        self.occupied=occupied; self.darkness=darkness; self.sourceLongEdge=sourceLongEdge
    }
    var valid: Bool {
        occupied.count == Self.side*Self.side && occupied.contains(true) &&
        darkness.isFinite && (0...1).contains(darkness) &&
        (sourceLongEdge.map { $0.isFinite && $0>0 } ?? true)
    }
    var coverage: CGFloat {
        CGFloat(occupied.filter { $0 }.count)/CGFloat(Self.side*Self.side)
    }
}

/// Rasterize rotated occupied source cells into a conservative padded local
/// bit mask. Grid cells are 1/80 of paper width; this is approximate alpha
/// collision, not a full-resolution contour guarantee.
struct ObjectAtlasFootprint {
    let minX: Int
    let minY: Int
    let rows: [UInt64]

    static func make(_ shape: ObjectAtlasShape, size: CGSize, rotation: Double,
                     cell: CGFloat, padding: CGFloat) -> Self? {
        guard shape.valid, cell>0, size.width>0, size.height>0 else { return nil }
        let a = rotation * Double.pi/180
        let c = CGFloat(cos(a)), s = CGFloat(sin(a))
        let side = CGFloat(ObjectAtlasShape.side)
        let dx = size.width/side, dy = size.height/side
        let hx = (abs(c)*dx+abs(s)*dy)/2+padding
        let hy = (abs(s)*dx+abs(c)*dy)/2+padding
        let halfW = (abs(c)*size.width+abs(s)*size.height)/2+padding
        let halfH = (abs(s)*size.width+abs(c)*size.height)/2+padding
        let x0 = Int(floor(-halfW/cell)), y0 = Int(floor(-halfH/cell))
        let x1 = Int(ceil(halfW/cell)), y1 = Int(ceil(halfH/cell))
        let width = x1-x0, height = y1-y0
        guard (1...64).contains(width), (1...160).contains(height) else { return nil }
        var rows = Array(repeating:UInt64(0),count:height)
        for i in shape.occupied.indices where shape.occupied[i] {
            let x = (CGFloat(i%ObjectAtlasShape.side)+0.5)*dx-size.width/2
            let y = (CGFloat(i/ObjectAtlasShape.side)+0.5)*dy-size.height/2
            let px = c*x-s*y, py = s*x+c*y
            let l = max(0,Int(floor((px-hx)/cell))-x0)
            let r = min(width,Int(ceil((px+hx)/cell))-x0)
            let t = max(0,Int(floor((py-hy)/cell))-y0)
            let b = min(height,Int(ceil((py+hy)/cell))-y0)
            guard l<r, t<b else { continue }
            let length = r-l
            let bits = length==64 ? UInt64.max : ((UInt64(1)<<length)-1)<<l
            for row in t..<b { rows[row] |= bits }
        }
        guard rows.contains(where:{$0 != 0}) else { return nil }
        return Self(minX:x0,minY:y0,rows:rows)
    }

    /// Centers are quantized to the same global grid. Compare only common
    /// rows; shift the second row into the first row's local coordinates.
    func intersects(_ other: Self, x: Int, y: Int, otherX: Int, otherY: Int) -> Bool {
        let shift = otherX+other.minX-x-minX
        guard abs(shift)<64 else { return false }
        let start = max(y+minY,otherY+other.minY)
        let end = min(y+minY+rows.count,otherY+other.minY+other.rows.count)
        guard start<end else { return false }
        for global in start..<end {
            let lhs = rows[global-y-minY]
            let rhs = other.rows[global-otherY-other.minY]
            let aligned = shift>=0 ? rhs<<shift : rhs>>(-shift)
            if lhs & aligned != 0 { return true }
        }
        return false
    }
}
