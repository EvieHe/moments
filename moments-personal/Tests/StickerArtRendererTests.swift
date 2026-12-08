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
    func testDurableArtCacheReopenCorruptionAndRecipeIsolation() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let png = try fixture()
        let first = StickerArtDiskCache()
        let key = "v2|1600|pastel|quiet|source"
        await first.write(directory: dir, key: key, png: png)
        let reopened = StickerArtDiskCache()
        let hit = await reopened.read(directory: dir, key: key)
        XCTAssertEqual(hit, png)
        let wrong = await reopened.read(directory: dir, key: "v3|1600|pastel|quiet|source")
        XCTAssertNil(wrong)
        let url = await reopened.location(directory: dir, key: key)
        try Data("corrupt".utf8).write(to: url, options: .atomic)
        let corrupt = await reopened.read(directory: dir, key: key)
        XCTAssertNil(corrupt)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        for i in 0..<52 {
            await reopened.write(directory: dir, key: "recipe-\(i)", png: png)
        }
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        XCTAssertLessThanOrEqual(files.count, 48)
    }
    /// Real, CC0 photographs, test bundle only. This uses the shipping Swift
    /// renderer; it does not claim that these full photos are Vision cutouts.
    @MainActor
    func testNativeRealPhotoArtEvidenceAndCacheTimings() async throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let bundle=Bundle(for:StickerArtRendererTests.self)
        let recipes=StickerArtStyle.allCases.flatMap { style in
            StickerArtTone.allCases.map { StickerArtRecipe(style:style,tone:$0) }
        }
        let info=ProcessInfo.processInfo
        var report=["algorithm=\(StickerArtRenderer.version); preview=\(StickerArtRenderer.previewEdge); saveCap=\(StickerArtRenderer.saveEdge)"]
        func attach(_ data:Data,_ name:String) {
            let item=XCTAttachment(data:data,uniformTypeIdentifier:"public.png")
            item.name=name;item.lifetime = .keepAlways;add(item)
        }
        var inputs:[Data]=[]
        var expected:[Data]=[]
        for name in ["coffee","chelsea"] {
            let url=try XCTUnwrap(bundle.url(forResource:name,withExtension:"png"))
            let input=try Data(contentsOf:url)
            let original=try XCTUnwrap(UIImage(data:input)?.cgImage)
            inputs.append(input)
            attach(input,"SA06-\(name)-original")
            var tiles:[(String,UIImage)]=[("Original",try XCTUnwrap(UIImage(data:input)))]
            for recipe in recipes {
                let start=info.systemUptime
                let data=try await StickerArtRenderer.render(input,recipe:recipe,maxEdge:StickerArtRenderer.previewEdge)
                let elapsed=info.systemUptime-start
                let image=try XCTUnwrap(UIImage(data:data))
                let raster=try XCTUnwrap(image.cgImage)
                XCTAssertLessThanOrEqual(max(raster.width,raster.height),StickerArtRenderer.previewEdge)
                XCTAssertNotEqual(data,input)
                let label=recipe.style.rawValue+" / "+recipe.tone.rawValue
                tiles.append((label,image))
                attach(data,"SA06-\(name)-\(label.replacingOccurrences(of:" / ",with:"-"))")
                report.append("\(name) \(label) preview \(raster.width)x\(raster.height) \(String(format:"%.3f",elapsed))s")
            }
            let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
            let contact=UIGraphicsImageRenderer(size:CGSize(width:1200,height:960),format:format).image { ctx in
                UIColor(white:0.97,alpha:1).setFill();ctx.fill(CGRect(x:0,y:0,width:1200,height:960))
                for (index,tile) in tiles.enumerated() {
                    let cell=CGRect(x:(index%4)*300,y:(index/4)*320,width:300,height:320)
                    let area=cell.insetBy(dx:12,dy:12)
                    let ratio=min(area.width/max(1,tile.1.size.width),(area.height-32)/max(1,tile.1.size.height))
                    let size=CGSize(width:tile.1.size.width*ratio,height:tile.1.size.height*ratio)
                    tile.1.draw(in:CGRect(x:cell.midX-size.width/2,y:area.minY+(area.height-32-size.height)/2,width:size.width,height:size.height))
                    (tile.0 as NSString).draw(in:CGRect(x:area.minX,y:cell.maxY-40,width:area.width,height:36),
                        withAttributes:[.font:UIFont.systemFont(ofSize:13,weight:.medium),.foregroundColor:UIColor.darkGray])
                }
            }
            attach(try XCTUnwrap(contact.pngData()),"SA06-\(name)-nine-recipes-contact-sheet")
            let start=info.systemUptime
            let full=try await StickerArtRenderer.render(input,recipe:.init(),maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:directory)
            let image=try XCTUnwrap(UIImage(data:full)?.cgImage)
            XCTAssertEqual(image.width,original.width);XCTAssertEqual(image.height,original.height)
            attach(full,"SA06-\(name)-source-resolution")
            expected.append(full)
            report.append("\(name) full \(image.width)x\(image.height) \(String(format:"%.3f",info.systemUptime-start))s")
            XCTAssertEqual(try Data(contentsOf:url),input)
        }
        // Repeated-use batch timings, not a claim of 30 distinct HD assets.
        for count in [1,6,30] {
            let start=info.systemUptime
            for i in 0..<count {
                let index=i%inputs.count
                let rendered=try await StickerArtRenderer.render(inputs[index],recipe:.init(),maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:directory)
                XCTAssertEqual(rendered,expected[index])
            }
            report.append("warm repeated batch \(count), 2 unique inputs: \(String(format:"%.3f",info.systemUptime-start))s")
        }
        let metrics=XCTAttachment(string:report.joined(separator:"\n"))
        metrics.name="SA06-native-photo-render-timings";metrics.lifetime = .keepAlways;add(metrics)
        print(report.joined(separator:"\n"))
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
