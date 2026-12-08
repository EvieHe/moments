import XCTest
import UIKit
import ImageIO
@testable import MomentsPersonal

final class StickerArtRendererTests: XCTestCase {
    private func fixture() throws -> Data {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:96,height:72),format:format).image { r in
            UIColor(red:0.78,green:0.29,blue:0.14,alpha:1).setFill()
            r.cgContext.fillEllipse(in:CGRect(x:7,y:6,width:80,height:60))
            UIColor(red:0.18,green:0.56,blue:0.35,alpha:1).setFill()
            r.cgContext.fill(CGRect(x:35,y:16,width:15,height:25))
            r.cgContext.setBlendMode(.clear)
            r.cgContext.fillEllipse(in:CGRect(x:45,y:42,width:10,height:10))
        }
        return try XCTUnwrap(image.pngData())
    }
    private func decoded(_ data:Data)throws->(Int,Int,[UInt8]) {
        let image=try XCTUnwrap(UIImage(data:data)?.cgImage)
        let w=image.width,h=image.height
        var bytes=[UInt8](repeating:0,count:w*h*4)
        let ok=bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let c=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {return false}
            c.draw(image,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        XCTAssertTrue(ok)
        return (w,h,bytes)
    }
    func testNineRecipesKeepDimensionsAlphaAndOriginal() throws {
        let input=try fixture(),original=try decoded(input)
        var unique=Set<Data>()
        for style in StickerArtStyle.allCases {
            for tone in StickerArtTone.allCases {
                let recipe=StickerArtRecipe(style:style,tone:tone)
                let output=try StickerArtRenderer.renderSync(input,recipe:recipe,maxEdge:480)
                let rendered=try decoded(output)
                XCTAssertEqual(rendered.0,original.0);XCTAssertEqual(rendered.1,original.1)
                XCTAssertEqual(stride(from:3,to:rendered.2.count,by:4).map{rendered.2[$0]},
                               stride(from:3,to:original.2.count,by:4).map{original.2[$0]})
                XCTAssertNotEqual(rendered.2,original.2)
                XCTAssertEqual(output,try StickerArtRenderer.renderSync(input,recipe:recipe,maxEdge:480))
                unique.insert(output)
            }
        }
        XCTAssertEqual(unique.count,9)
        XCTAssertEqual(try decoded(input).2,original.2)
        XCTAssertThrowsError(try StickerArtRenderer.renderSync(Data(),recipe:.init(),maxEdge:480))
    }
}
