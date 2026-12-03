import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class JournalMediaTests: XCTestCase {
    func testThumbnailTierCoalescesAndRetainsOriginal() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let source = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 600), format: format).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 1000, height: 600))
        }
        let data = try XCTUnwrap(source.pngData())
        try data.write(to: url)
        let loader = JournalThumbnailLoader()
        async let a = loader.image(url, tier: .small)
        async let b = loader.image(url, tier: .small)
        let pair = await (a, b)
        let first = try XCTUnwrap(pair.0)
        let second = try XCTUnwrap(pair.1)
        XCTAssertTrue(first === second)
        XCTAssertEqual(loader.decodeCount, 1)
        XCTAssertEqual(first.cgImage?.width, 160)
        let medium = await loader.image(url, tier: .medium)
        XCTAssertEqual(medium?.cgImage?.width, 512)
        XCTAssertEqual(loader.decodeCount, 2)
        XCTAssertEqual(try Data(contentsOf: url), data)
        loader.clear()
        XCTAssertNil(loader.cached(url, tier: .small))
    }

    func testContourIsPaddedAndReusedForSameGeometry() throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image { ctx in
            UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            ctx.cgContext.clear(CGRect(x: 10, y: 10, width: 20, height: 20))
        }
        let cache = StickerContourCache()
        let size = CGSize(width: 48, height: 48), fitted = CGRect(x: 4, y: 4, width: 40, height: 40)
        let first = try XCTUnwrap(cache.mask(image: image, size: size, fitted: fitted, radius: 3))
        let again = try XCTUnwrap(cache.mask(image: image, size: size, fitted: fitted, radius: 3))
        XCTAssertTrue(first === again)
        XCTAssertEqual(cache.renderCount, 1)
        let mask = try XCTUnwrap(first.cgImage)
        XCTAssertEqual(mask.width, 96); XCTAssertEqual(mask.height, 96)
        // Inspect actual alpha in a known RGBA buffer. Symmetrical fixture
        // means the CG coordinate orientation does not affect assertions.
        var pixels = [UInt8](repeating: 0, count: 96 * 96 * 4)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx = CGContext(data: bytes.baseAddress, width: 96, height: 96,
                                      bitsPerComponent: 8, bytesPerRow: 96 * 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(mask, in: CGRect(x: 0, y: 0, width: 96, height: 96))
            return true
        }
        XCTAssertTrue(rendered)
        func alpha(_ x: Int, _ y: Int) -> UInt8 { pixels[(y * 96 + x) * 4 + 3] }
        XCTAssertGreaterThan(alpha(4, 48), 180, "outer contour extends into padding")
        XCTAssertLessThan(alpha(0, 48), 20, "outer edge not clipped")
        XCTAssertLessThan(alpha(48, 48), 20, "large internal hole remains transparent")
        XCTAssertGreaterThan(alpha(30, 48), 180, "inside edge dilates into hole")
    }
}
