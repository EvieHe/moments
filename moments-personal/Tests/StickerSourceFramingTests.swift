import XCTest
import UIKit
import SwiftUI
@testable import MomentsPersonal

@MainActor
final class StickerSourceFramingTests: XCTestCase {
    func testStickerPagerTracksDragAndSnapsOnePageOnly() {
        // Geometry is a function of the viewport and whether the panel is
        // open, never the active format, tool, progress or feedback string.
        for size in [CGSize(width:320,height:568),CGSize(width:375,height:667),
                     CGSize(width:390,height:844),CGSize(width:430,height:932)] {
            let open=StickerShareLayout.previewWidth(viewport:size,expanded:true)
            let closed=StickerShareLayout.previewWidth(viewport:size,expanded:false)
            XCTAssertGreaterThan(open,100)
            XCTAssertLessThanOrEqual(open,closed)
            XCTAssertLessThanOrEqual(closed,size.width*StickerShareLayout.widthFraction)
            XCTAssertTrue(open.isFinite)
            XCTAssertLessThanOrEqual(StickerShareLayout.studioHeight(viewportHeight:size.height),156)
        }
        let width: CGFloat = 320
        let left = CGSize(width: -90, height: 4)
        XCTAssertEqual(StickerPagerMotion.offset(translation: left, index: 0, count: 3, width: width), -90)
        XCTAssertEqual(StickerPagerMotion.destination(translation: left, predicted: left, index: 0, count: 3, width: width), 1)
        let short = CGSize(width: -24, height: 3)
        XCTAssertEqual(StickerPagerMotion.destination(translation: short, predicted: short, index: 1, count: 3, width: width), 1)
        XCTAssertEqual(StickerPagerMotion.destination(translation: short, predicted: CGSize(width: -180, height: 4), index: 1, count: 3, width: width), 2)
        let diagonal = CGSize(width: -100, height: 110)
        XCTAssertEqual(StickerPagerMotion.offset(translation: diagonal, index: 1, count: 3, width: width), 0)
        XCTAssertEqual(StickerPagerMotion.destination(translation: diagonal, predicted: diagonal, index: 1, count: 3, width: width), 1)
        let right = CGSize(width: 200, height: 0)
        XCTAssertEqual(StickerPagerMotion.offset(translation: right, index: 0, count: 3, width: width), 36, accuracy: 0.001)
        XCTAssertEqual(StickerPagerMotion.destination(translation: right, predicted: right, index: 0, count: 3, width: width), 0)
        XCTAssertEqual(StickerPagerMotion.destination(translation: left, predicted: left, index: 2, count: 3, width: width), 2)
        XCTAssertEqual(StickerPagerMotion.destination(translation: right, predicted: right, index: 1, count: 2, width: width), 0)
    }

    func testPortraitAndLandscapeCoverWindowAtAllZoomAndPanLimits() {
        let window = CGSize(width: 320, height: 180)
        for image in [CGSize(width: 400, height: 600), CGSize(width: 600, height: 400), CGSize(width: 600, height: 200)] {
            for zoom in [1.0, 1.5, 3.0] {
                for x in [-1.0, 0, 1] {
                    for y in [-1.0, 0, 1] {
                        let rect = StickerSourceFraming(zoom: zoom, x: x, y: y).imageFrame(in: window, image: image)
                        XCTAssertLessThanOrEqual(rect.minX, 0.001)
                        XCTAssertLessThanOrEqual(rect.minY, 0.001)
                        XCTAssertGreaterThanOrEqual(rect.maxX, window.width - 0.001)
                        XCTAssertGreaterThanOrEqual(rect.maxY, window.height - 0.001)
                        XCTAssertEqual(rect.width / rect.height, image.width / image.height, accuracy: 0.001)
                    }
                }
            }
        }
    }

    func testCompositeRendererHasNoWhiteDividerAndUsesExactCanvas() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let sticker = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 80), format: format).image { c in
            UIColor.red.setFill()
            c.cgContext.fillEllipse(in: CGRect(x: 6, y: 6, width: 48, height: 68))
        }
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 160), format: format).image { c in
            UIColor.blue.setFill()
            c.cgContext.fill(CGRect(x: 0, y: 0, width: 100, height: 160))
        }
        let renderer = ImageRenderer(content: StickerShareArtwork(image: sticker, original: photo, caption: "",
            framing: .initial, width: StickerShareLayout.canvasWidth))
        renderer.scale = 3
        let rendered = try XCTUnwrap(renderer.uiImage?.cgImage)
        XCTAssertEqual(rendered.width, 960)
        XCTAssertEqual(Double(rendered.height), Double(StickerShareLayout.canvasHeight(composite: true) * 3), accuracy: 1)
        let seam = Int((StickerShareLayout.topRatio * StickerShareLayout.canvasWidth * 3).rounded())
        func pixel(_ x: Int, _ y: Int) throws -> [UInt8] {
            let crop = try XCTUnwrap(rendered.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
            var bytes = [UInt8](repeating: 0, count: 4)
            bytes.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                    bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                context?.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return bytes
        }
        for y in (seam - 3)...(seam + 3) {
            let rgba = try pixel(120, y)
            XCTAssertEqual(rgba[3], 255)
            XCTAssertFalse(rgba[0] > 245 && rgba[1] > 245 && rgba[2] > 245, "Unexpected white seam at \(y)")
        }
    }

    func testSharePlacementClampedAndResolutionIndependent() {
        for w in [220.0,320,390,400] {
            let area = CGSize(width:w,height:w*0.78)
            for zoom in [0.4,1,1.25] {
                let initial = StickerSharePlacement(zoom:zoom,x:0,y:0)
                let p = initial.adjusted(in:area,delta:CGSize(width:999,height:-999),multiplier:2)
                let rect = p.frame(in:area)
                XCTAssertGreaterThanOrEqual(rect.minX, w*0.04-0.001)
                XCTAssertLessThanOrEqual(rect.maxX,w*0.96+0.001)
                XCTAssertGreaterThanOrEqual(rect.minY,area.height*0.03-0.001)
                let bigger = p.frame(in:CGSize(width:w*3,height:area.height*3))
                XCTAssertEqual(bigger.minX,rect.minX*3,accuracy:0.001)
                XCTAssertEqual(bigger.width,rect.width*3,accuracy:0.001)
            }
        }
    }

    func testShareExportRetainsRawHighResolutionAndTransparentCorners() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale=1; format.opaque=false
        let sticker = UIGraphicsImageRenderer(size:CGSize(width:1800,height:1000),format:format).image { ctx in
            UIColor.red.setFill(); ctx.cgContext.fillEllipse(in:CGRect(x:40,y:40,width:1720,height:920))
        }
        let bytes = try XCTUnwrap(sticker.pngData())
        let raw=try StickerShareExport.rawPNG(bytes)
        // Raw export preserves every allowed pixel/color chunk, while private
        // and encoder-only ancillary chunks must not leave the device.
        XCTAssertEqual(raw,try WorkPackageCodec.canonicalEncodedPNG(bytes))
        XCTAssertTrue(WorkPackageCodec.pixelOnlyPNG(raw))
        if WorkPackageCodec.pixelOnlyPNG(bytes) {XCTAssertEqual(raw,bytes)}
        let full=try StickerShareExport.decode(raw)
        let original=try StickerShareExport.decode(bytes)
        XCTAssertEqual(full.cgImage?.width,1800)
        XCTAssertEqual(full.cgImage?.height,1000)
        func pixels(_ image:UIImage)throws->Data {
            let source=try XCTUnwrap(image.cgImage)
            var data=Data(count:source.width*source.height*4)
            let ok=data.withUnsafeMutableBytes{(buffer:UnsafeMutableRawBufferPointer)->Bool in
                guard let ctx=CGContext(data:buffer.baseAddress,width:source.width,height:source.height,
                    bitsPerComponent:8,bytesPerRow:source.width*4,space:CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return false}
                ctx.draw(source,in:CGRect(x:0,y:0,width:source.width,height:source.height))
                return true
            }
            XCTAssertTrue(ok)
            return data
        }
        XCTAssertEqual(try pixels(full),try pixels(original))
        let png = try StickerShareExport.card(image:full,original:nil,caption:"",framing:.initial,
            placement:.initial,style:StickerShareStyle(),pixelWidth:1080)
        let cg = try XCTUnwrap(UIImage(data:png)?.cgImage)
        XCTAssertEqual(cg.width,1080); XCTAssertEqual(cg.height,1080)
        func alpha(_ x:Int,_ y:Int) throws -> UInt8 {
            let sample = try XCTUnwrap(cg.cropping(to:CGRect(x:x,y:y,width:1,height:1)))
            var rgba=[UInt8](repeating:0,count:4)
            rgba.withUnsafeMutableBytes { buffer in
                CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(sample,in:CGRect(x:0,y:0,width:1,height:1))
            }
            return rgba[3]
        }
        XCTAssertEqual(try alpha(0,0),0)
        XCTAssertEqual(try alpha(cg.width-1,0),0)
        XCTAssertEqual(try alpha(0,cg.height-1),0)
        XCTAssertEqual(try alpha(cg.width-1,cg.height-1),0)
        XCTAssertEqual(try alpha(cg.width/2,cg.height/2),255)
    }

    func testFramingIsResolutionIndependentAndClamped() {
        let image = CGSize(width: 400, height: 600)
        let window = CGSize(width: 320, height: 180)
        let crop = StickerSourceFraming.initial.adjusted(in: window, image: image,
            delta: CGSize(width: 999, height: -999), multiplier: 9)
        XCTAssertTrue(crop.valid)
        XCTAssertEqual(crop.zoom, 3)
        XCTAssertEqual(crop.x, 1)
        XCTAssertEqual(crop.y, -1)
        let a = crop.imageFrame(in: window, image: image)
        let b = crop.imageFrame(in: CGSize(width: 960, height: 540), image: image)
        XCTAssertEqual(a.minX * 3, b.minX, accuracy: 0.001)
        XCTAssertEqual(a.minY * 3, b.minY, accuracy: 0.001)
        XCTAssertEqual(a.width * 3, b.width, accuracy: 0.001)
        XCTAssertEqual(a.height * 3, b.height, accuracy: 0.001)
        XCTAssertEqual(StickerShareLayout.topRatio / StickerShareLayout.compositeHeightRatio, 0.581, accuracy: 0.002)
    }
}
