import Foundation

/// Normalized visible rectangle in upright original sticker pixels, top-left
/// coordinates. Placement-only metadata: never rewrites or stages a new asset.
struct TemplateStickerTrim: Codable, Equatable, Hashable, Sendable {
    let x,y,width,height:Double
    var valid:Bool {
        [x,y,width,height].allSatisfy(\.isFinite) && x>=0 && y>=0 &&
        width>0 && height>0 && x+width<=1.000000001 && y+height<=1.000000001
    }
    var full:Bool { x==0 && y==0 && width==1 && height==1 }
    func pixelRect(width w:Int,height h:Int)->CGRect {
        let left=max(0,min(w-1,Int(floor(x*Double(w)+1e-8))))
        let top=max(0,min(h-1,Int(floor(y*Double(h)+1e-8))))
        let right=max(left+1,min(w,Int(ceil((x+width)*Double(w)-1e-8))))
        let bottom=max(top+1,min(h,Int(ceil((y+height)*Double(h)-1e-8))))
        return CGRect(x:left,y:top,width:right-left,height:bottom-top)
    }
}

struct KitStickerVisibleGeometry: Equatable, Sendable {
    let aspect: Double
    let trim: TemplateStickerTrim?
    /// Fraction of actual nonzero pixels inside the tight visible rectangle.
    /// This is diagnostic; the planner still conservatively reserves AABBs.
    let coverage: Double
}

enum KitAlphaBounds {
    /// Exact scan of nonzero alpha, not a threshold on a downsampled preview.
    /// Preserve even faint antialiased edge pixels. Empty art is rejected.
    static func analyze(_ bytes:UnsafeBufferPointer<UInt8>,width:Int,height:Int) throws -> KitStickerVisibleGeometry {
        guard width>0,height>0,width<=8192,height<=8192,width*height<=32_000_000,
              bytes.count==width*height else { throw VectorKitError.invalidSticker }
        var left=width,top=height,right=0,bottom=0,count=0
        for y in 0..<height {
            for x in 0..<width where bytes[y*width+x] != 0 {
                left=min(left,x);right=max(right,x+1);top=min(top,y);bottom=max(bottom,y+1);count+=1
            }
        }
        guard count>0 else { throw VectorKitError.invalidSticker }
        let visibleWidth=right-left, visibleHeight=bottom-top
        // Existing editor supports 0.01...100 aspect. Pad a very thin subject
        // only when necessary; never discard real pixels to reach that limit.
        let requiredW=max(visibleWidth,Int(ceil(Double(visibleHeight)/100)))
        let requiredH=max(visibleHeight,Int(ceil(Double(visibleWidth)/100)))
        guard requiredW<=width,requiredH<=height else { throw VectorKitError.invalidSticker }
        left=max(0,min(width-requiredW,left-(requiredW-visibleWidth)/2))
        top=max(0,min(height-requiredH,top-(requiredH-visibleHeight)/2))
        right=left+requiredW;bottom=top+requiredH
        let crop=TemplateStickerTrim(x:Double(left)/Double(width),y:Double(top)/Double(height),
            width:Double(requiredW)/Double(width),height:Double(requiredH)/Double(height))
        let aspect=Double(requiredW)/Double(requiredH)
        guard crop.valid,(0.01...100).contains(aspect) else { throw VectorKitError.invalidSticker }
        return KitStickerVisibleGeometry(aspect:aspect,trim:crop.full ? nil:crop,
            coverage:Double(count)/Double(requiredW*requiredH))
    }
}
