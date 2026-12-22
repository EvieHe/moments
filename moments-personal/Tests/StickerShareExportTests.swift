import XCTest
import UIKit
import ImageIO
@testable import MomentsPersonal

@MainActor
final class StickerShareExportTests:XCTestCase {
    private func png(_ size:CGSize)throws->Data {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        return try XCTUnwrap(UIGraphicsImageRenderer(size:size,format:format).image {context in
            UIColor.systemTeal.setFill()
            context.cgContext.fill(CGRect(origin:.zero,size:size))
        }.pngData())
    }

    private func pixelSize(_ data:Data)throws->CGSize {
        let source=try XCTUnwrap(CGImageSourceCreateWithData(data as CFData,nil))
        let properties=try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any])
        let width=try XCTUnwrap(properties[kCGImagePropertyPixelWidth] as? NSNumber).intValue
        let height=try XCTUnwrap(properties[kCGImagePropertyPixelHeight] as? NSNumber).intValue
        return CGSize(width:width,height:height)
    }

    func testOriginalPixelSafetyLimitRequiresAnExplicitChoice() {
        XCTAssertTrue(StickerShareExport.canDecodeOriginalPixels(width:6000,height:4000))
        XCTAssertFalse(StickerShareExport.canDecodeOriginalPixels(width:6000,height:4001))
        XCTAssertFalse(StickerShareExport.canDecodeOriginalPixels(width:0,height:100))
        XCTAssertFalse(StickerShareExport.canDecodeOriginalPixels(width:100,height:0))
    }

    func testUnstyledPNGPreservesOriginalPixels() throws {
        let source=try png(CGSize(width:321,height:187))
        let exported=try StickerShareExport.singleStickerPNG(source,style:.transparent)
        XCTAssertEqual(try pixelSize(exported),CGSize(width:321,height:187))
    }

    func testExplicitDownsampleHonorsMaximumAndNeverUpscales() throws {
        let source=try png(CGSize(width:1200,height:600))
        let reduced=try StickerShareExport.singleStickerPNGDownsampled(source,style:.transparent,maximum:256)
        XCTAssertEqual(try pixelSize(reduced),CGSize(width:256,height:128))
        let small=try png(CGSize(width:100,height:50))
        let unchanged=try StickerShareExport.singleStickerPNGDownsampled(small,style:.transparent,maximum:256)
        XCTAssertEqual(try pixelSize(unchanged),CGSize(width:100,height:50))
    }
}
