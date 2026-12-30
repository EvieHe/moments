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
    /// Licensed real photographs, test bundle only. This uses the shipping
    /// Swift renderer; full photographs/crops are not Vision cutouts.
    @MainActor
    func testNativeRealPhotoArtEvidenceAndCacheTimings() async throws {
        let directory=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:directory)}
        let bundle=Bundle(for:StickerArtRendererTests.self)
        let recipes=StickerArtStyle.legacyCases.flatMap { style in
            StickerArtTone.legacyCases.map { StickerArtRecipe(style:style,tone:$0) }
        }
        let info=ProcessInfo.processInfo
        var report=["algorithm=\(StickerArtRenderer.version); preview=\(StickerArtRenderer.previewEdge); saveCap=\(StickerArtRenderer.saveEdge)"]
        func attach(_ data:Data,_ name:String) {
            let item=XCTAttachment(data:data,uniformTypeIdentifier:"public.png")
            item.name=name;item.lifetime = .keepAlways;add(item)
        }
        var inputs:[Data]=[]
        var expected:[Data]=[]
        for (name,file,ext) in [("coffee","coffee","png"),("chelsea","chelsea","png"),
                                ("flower","flower","jpg"),("spacesuit-fabric","astronaut","png")] {
            let url=try XCTUnwrap(bundle.url(forResource:file,withExtension:ext))
            let sourceBytes=try Data(contentsOf:url)
            var input=sourceBytes
            if name=="spacesuit-fabric" {
                let full=try XCTUnwrap(UIImage(data:sourceBytes)?.cgImage)
                let crop=try XCTUnwrap(full.cropping(to:CGRect(x:80,y:290,width:360,height:200)))
                input=try XCTUnwrap(UIImage(cgImage:crop).pngData())
            } else if ext=="jpg" {
                input=try XCTUnwrap(UIImage(data:sourceBytes)?.pngData())
            }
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
            // Public test fixtures only. Emit a bounded review image in logs
            // as well as the full native attachment for remote visual review.
            let preview=UIGraphicsImageRenderer(size:CGSize(width:720,height:576),format:format).image { _ in
                contact.draw(in:CGRect(x:0,y:0,width:720,height:576))
            }
            let jpeg=try XCTUnwrap(preview.jpegData(compressionQuality:0.76))
            let encoded=Array(jpeg.base64EncodedString().utf8),chunk=1000
            let chunks=(encoded.count+chunk-1)/chunk
            for index in 0..<chunks {
                let part=(index*chunk)..<min(encoded.count,(index+1)*chunk)
                print("MOMENTS_VISUAL|SA06-\(name)-contact|\(index)|\(chunks)|"+String(decoding:encoded[part],as:UTF8.self))
            }
            let start=info.systemUptime
            let full=try await StickerArtRenderer.render(input,recipe:.init(),maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:directory)
            let image=try XCTUnwrap(UIImage(data:full)?.cgImage)
            XCTAssertEqual(image.width,original.width);XCTAssertEqual(image.height,original.height)
            attach(full,"SA06-\(name)-source-resolution")
            expected.append(full)
            report.append("\(name) full \(image.width)x\(image.height) \(String(format:"%.3f",info.systemUptime-start))s")
            XCTAssertEqual(try Data(contentsOf:url),sourceBytes)
        }
        // Repeated-use batch timings, not a claim of 30 distinct HD assets.
        for count in [1,6,30] {
            let start=info.systemUptime
            for i in 0..<count {
                let index=i%inputs.count
                let rendered=try await StickerArtRenderer.render(inputs[index],recipe:.init(),maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:directory)
                XCTAssertEqual(rendered,expected[index])
            }
            report.append("warm repeated batch \(count), \(inputs.count) unique inputs: \(String(format:"%.3f",info.systemUptime-start))s")
        }
        let metrics=XCTAttachment(string:report.joined(separator:"\n"))
        metrics.name="SA06-native-photo-render-timings";metrics.lifetime = .keepAlways;add(metrics)
        print(report.joined(separator:"\n"))
    }

    @MainActor
    func testPhotographicDistinctBatchHDAlphaAndCancellation() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        let secondRoot=root.appendingPathComponent("other",isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let bundle=Bundle(for:StickerArtRendererTests.self)
        let url=try XCTUnwrap(bundle.url(forResource:"coffee",withExtension:"png"))
        let source=try XCTUnwrap(UIImage(contentsOfFile:url.path))
        let raster=try XCTUnwrap(source.cgImage)
        var keys=Set<String>(),outputs=Set<String>()
        let recipe=StickerArtRecipe(style:.crayon,tone:.forest)
        let start=ProcessInfo.processInfo.systemUptime
        // 30 different crops of actual photographic pixels, not repeated cache hits.
        for i in 0..<30 {
            let crop=try XCTUnwrap(raster.cropping(to:CGRect(x:(i%6)*79,y:(i/6)*65,width:96,height:96)))
            let data=try XCTUnwrap(UIImage(cgImage:crop).pngData())
            XCTAssertTrue(keys.insert(PersonalStore.digest(data)).inserted)
            let result=try await StickerArtRenderer.render(data,recipe:recipe,maxEdge:StickerArtRenderer.previewEdge)
            let output=try decoded(result)
            XCTAssertEqual(output.0,96);XCTAssertEqual(output.1,96)
            XCTAssertTrue(outputs.insert(PersonalStore.digest(result)).inserted)
            if [0,5,29].contains(i) {
                print("SA06 cold unique photo crops \(i+1): \(ProcessInfo.processInfo.systemUptime-start)s")
            }
        }
        // Synthetic HD stress using a real photo resampled into an irregular
        // alpha mask. Not a claim about source-camera resolution or Vision.
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:1600,height:960),format:format).image { ctx in
            let c=ctx.cgContext
            c.addEllipse(in:CGRect(x:10,y:10,width:1580,height:940))
            c.addEllipse(in:CGRect(x:640,y:360,width:320,height:240))
            c.clip(using:.evenOdd)
            source.draw(in:CGRect(x:0,y:0,width:1600,height:960))
        }
        let input=try XCTUnwrap(image.pngData())
        let began=ProcessInfo.processInfo.systemUptime
        let hd=try await StickerArtRenderer.render(input,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:root)
        print("SA06 synthetic masked HD 1600x960: \(ProcessInfo.processInfo.systemUptime-began)s")
        XCTAssertTrue(StickerArtRenderer.isCompleteArtPNG(hd))
        let before=try decoded(input),after=try decoded(hd)
        XCTAssertEqual(after.0,1600);XCTAssertEqual(after.1,960)
        guard before.2.count==after.2.count else {XCTFail("Unexpected HD buffer size");return}
        XCTAssertTrue(stride(from:3,to:before.2.count,by:4).allSatisfy{before.2[$0]==after.2[$0]})
        XCTAssertNotEqual(before.2,after.2)
        let attachment=XCTAttachment(data:hd,uniformTypeIdentifier:"public.png")
        attachment.name="SA06-synthetic-HD-masked-photo";attachment.lifetime = .keepAlways;add(attachment)
        // A memory hit must also populate a different requested persistent cache.
        let reused=try await StickerArtRenderer.render(input,recipe:recipe,maxEdge:StickerArtRenderer.saveEdge,cacheDirectory:secondRoot)
        XCTAssertEqual(hd,reused)
        let cacheKey="\(StickerArtRenderer.version)|\(StickerArtRenderer.saveEdge)|\(recipe.style.rawValue)|\(recipe.tone.rawValue)|\(PersonalStore.digest(input))"
        let cold=await StickerArtDiskCache().read(directory:secondRoot,key:cacheKey)
        XCTAssertEqual(cold,hd)
        let task=Task {try await StickerArtRenderer.render(input,recipe:.init(),maxEdge:StickerArtRenderer.saveEdge)}
        task.cancel()
        do {_=try await task.value;XCTFail("Canceled render must not return an applicable result")}
        catch is CancellationError {}
        XCTAssertFalse(StickerArtRenderer.isCompleteArtPNG(Data("invalid".utf8)))
    }

    func testNineRecipesKeepDimensionsAlphaAndOriginal() throws {
        let input=try fixture(),original=try decoded(input)
        var unique=Set<Data>()
        for style in StickerArtStyle.legacyCases {
            for tone in StickerArtTone.legacyCases {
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

    @MainActor
    func testV6RealPhotoPreviewRenderStaysWithinInteractiveBudget() async throws {
        let bundle=Bundle(for:StickerArtRendererTests.self)
        let url=try XCTUnwrap(bundle.url(forResource:"coffee",withExtension:"png"))
        let input=try Data(contentsOf:url)
        for style in [StickerArtStyle.minimalLine,.handDrawInk,.coloredPencil,.watercolor,.waxCrayon] {
            let start=ProcessInfo.processInfo.systemUptime
            let output=try await StickerArtRenderer.render(input,
                recipe:StickerArtRecipe(style:style,tone:.natural),
                maxEdge:StickerArtRenderer.previewEdge)
            let elapsed=ProcessInfo.processInfo.systemUptime-start
            XCTAssertTrue(StickerArtRenderer.isCompleteArtPNG(output),"V6 preview must return a complete PNG for \(style.rawValue)")
            XCTAssertLessThan(elapsed,15,"\(style.rawValue) preview exceeded the 15s interactive safety budget: \(elapsed)s")
            let attachment=XCTAttachment(data:output,uniformTypeIdentifier:"public.png")
            attachment.name="V5-V6-preview-\(style.rawValue)"
            attachment.lifetime = .keepAlways
            add(attachment)
            print("MOMENTS_ART_PREVIEW|\(style.rawValue)|\(String(format:"%.3f",elapsed))s")
        }
    }

    func testV6NewMediaPreserveBoundsAndColorIdentity() throws {
        let input=try fixture(),original=try decoded(input)
        var results=Set<Data>()
        for style in [StickerArtStyle.minimalLine,.handDrawInk,.coloredPencil,.watercolor,.waxCrayon] {
            let recipe=StickerArtRecipe(style:style,tone:.natural)
            let data=try StickerArtRenderer.renderSync(input,recipe:recipe,maxEdge:480)
            XCTAssertEqual(data,try StickerArtRenderer.renderSync(input,recipe:recipe,maxEdge:480))
            let result=try decoded(data)
            XCTAssertEqual(result.0,original.0);XCTAssertEqual(result.1,original.1)
            XCTAssertTrue(stride(from:3,to:result.2.count,by:4).allSatisfy{result.2[$0]<=original.2[$0]})
            results.insert(data)
        }
        XCTAssertEqual(results.count,5)
        let grade=ArtStudioColorGrade(brightness:8,contrast:-10,saturation:-35,temperature:20)
        let recipe=StickerArtRecipe(style:.colorOnly,tone:.natural,customGrade:grade)
        let changed=try decoded(StickerArtRenderer.renderSync(input,recipe:recipe,maxEdge:480))
        XCTAssertNotEqual(changed.2,original.2)
        XCTAssertEqual(stride(from:3,to:changed.2.count,by:4).map{changed.2[$0]},stride(from:3,to:original.2.count,by:4).map{original.2[$0]})
        XCTAssertEqual(try JSONDecoder().decode(StickerArtRecipe.self,from:JSONEncoder().encode(recipe)),recipe)
        let old=try JSONDecoder().decode(StickerArtRecipe.self,from:Data(#"{"style":"Oil Pastel","tone":"Quiet Diary"}"#.utf8))
        XCTAssertEqual(old,.init());XCTAssertEqual(StickerArtRenderer.version(for:old),2)
    }
}
