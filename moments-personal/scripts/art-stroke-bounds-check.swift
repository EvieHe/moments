import Foundation
var checked=0,original=0,optimized=0
var seed:UInt64=0x7a69bafc7341
func next()->Float {seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Float(seed & 0xffffff)/16777216}
for _ in 0..<1600 {
    let major:Float=1.5+next()*130, minor:Float=max(1,major*(0.15+next()*0.85))
    let theta=next()*2*Float.pi,c=cos(theta),s=sin(theta),pad=Int(ceil(major+2))
    let bounds=StickerArtStrokeBounds(major:major,minor:minor,cosine:c,sine:s,pad:pad)
    var expected:[Int]=[],actual:[Int]=[]
    for dy in -pad...pad {
        let row=bounds.row(dy)
        original += 2*pad+1
        optimized += row?.count ?? 0
        for dx in -pad...pad {
            let u=(c*Float(dx)+s*Float(dy))/major,v=(-s*Float(dx)+c*Float(dy))/minor
            if u*u+v*v<1.16 { expected.append((dy+pad)*(2*pad+1)+dx+pad); precondition(row?.contains(dx)==true) }
        }
        if let row {for dx in row {
            let u=(c*Float(dx)+s*Float(dy))/major,v=(-s*Float(dx)+c*Float(dy))/minor
            if u*u+v*v<1.16 { actual.append((dy+pad)*(2*pad+1)+dx+pad) }
        }}
    }
    precondition(expected==actual); checked += 1
}
print("PASS: \(checked) brush cases; exact accepted pixel order; scanned \(optimized)/\(original) candidates (\(Double(optimized)/Double(original)*100)%)")
