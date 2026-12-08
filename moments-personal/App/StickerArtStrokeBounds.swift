import Foundation

/// Conservative integer row bounds for the existing rotated elliptical brush.
/// The caller retains the exact Float d<1.16 test and the old pad, so rejecting
/// outside pixels cannot change pigment, alpha, or random-number consumption.
struct StickerArtStrokeBounds {
    private let a: Double
    private let b: Double
    private let residual: Double
    private let pad: Int

    init(major: Float, minor: Float, cosine: Float, sine: Float, pad: Int) {
        let c=Double(cosine),s=Double(sine)
        let u=1/(Double(major)*Double(major)),v=1/(Double(minor)*Double(minor))
        a=c*c*u+s*s*v
        b=c*s*(u-v)
        residual=max(0,c*c*v+s*s*u-b*b/a)
        self.pad=pad
    }

    func row(_ dy: Int) -> ClosedRange<Int>? {
        guard abs(dy)<=pad else {return nil}
        // Expand the mathematical boundary for Float roundoff; the original
        // predicate below this conservative filter is still authoritative.
        let y=Double(dy)
        let remaining=1.16001-residual*y*y
        guard remaining>=0 else {return nil}
        let center = -b*y/a
        let radius=sqrt(remaining/a)
        let left=max(-pad,Int(floor(center-radius))-1)
        let right=min(pad,Int(ceil(center+radius))+1)
        return left<=right ? left...right:nil
    }
}
