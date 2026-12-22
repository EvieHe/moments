import XCTest
import Combine
import SwiftUI
import UIKit
@testable import MomentsPersonal

@MainActor
final class JournalMediaTests: XCTestCase {
    func testLayoutSwapStartRespectsAuthoredSlotsWithoutStealingVisibleObjects() {
        let first=UUID(),second=UUID(),otherGroup=UUID(),decoration=UUID()
        let members:Set<UUID>=[first,second]
        // Transparent sticker padding / an empty part of a slot.
        XCTAssertEqual(JournalLayoutHitTest.eligibleSwapSlots(visibleHit:nil,members:members),members)
        // Visible artwork in this group wins over any overlapping slot.
        XCTAssertEqual(JournalLayoutHitTest.eligibleSwapSlots(visibleHit:first,members:members),Set([first]))
        // Preserve selection priority for unrelated artwork.
        XCTAssertTrue(JournalLayoutHitTest.eligibleSwapSlots(visibleHit:otherGroup,members:members).isEmpty)
        XCTAssertTrue(JournalLayoutHitTest.eligibleSwapSlots(visibleHit:decoration,members:members).isEmpty)
        XCTAssertTrue(JournalLayoutHitTest.eligibleSwapSlots(visibleHit:nil,members:[]).isEmpty)
    }

    func testLayoutHitUsesVisibleAlphaNotTransparentBoundingBox() throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:80,height:60),format:format).image {ctx in
            UIColor.red.setFill()
            ctx.cgContext.fill(CGRect(x:10,y:8,width:22,height:18))
            UIColor.blue.setFill()
            ctx.cgContext.fill(CGRect(x:56,y:42,width:16,height:12))
        }
        let pixels=try XCTUnwrap(image.cgImage)
        XCTAssertTrue(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:0.25,y:0.25)))
        XCTAssertTrue(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:0.8,y:0.8)))
        XCTAssertFalse(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:0.8,y:0.25)))
        XCTAssertFalse(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:0.5,y:0.5)))
        XCTAssertFalse(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:-0.1,y:0.5)))
        XCTAssertFalse(JournalLayoutHitTest.opaquePixel(pixels,at:CGPoint(x:1,y:0.5)))
    }

    func testLiveRasterUsesSameQuarterTurnAndMirrorAsVideoTrack() {
        let raw = CGRect(x:0,y:0,width:120,height:80)
        let marker = CGPoint(x:12,y:25)
        let transforms:[CGAffineTransform] = [
            .identity,
            .init(a:0,b:1,c:-1,d:0,tx:80,ty:0),
            .init(a:0,b:-1,c:1,d:0,tx:0,ty:120),
            .init(a:0,b:1,c:1,d:0,tx:0,ty:0),
            .init(a:-1,b:0,c:0,d:-1,tx:120,ty:80)
        ]
        for track in transforms {
            let videoBounds=raw.applying(track)
            let pointInVideo=CGPoint(x:marker.x,y:raw.height-marker.y).applying(track)
            let displayed=CGPoint(x:pointInVideo.x-videoBounds.minX,y:videoBounds.maxY-pointInVideo.y)
            let imageTransform=PaperRasterMovieGeometry.coreImageTrackTransform(track)
            let imageBounds=raw.applying(imageTransform)
            let pointInImage=marker.applying(imageTransform)
            XCTAssertEqual(imageBounds.size,videoBounds.size)
            XCTAssertEqual(pointInImage.x-imageBounds.minX,displayed.x,accuracy:0.0001)
            XCTAssertEqual(pointInImage.y-imageBounds.minY,displayed.y,accuracy:0.0001)
        }
    }

    func testMotionSamplingPreservesAllClipsAtBoundedCadence() {
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:1,preferred:24),24)
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:5,preferred:24),20)
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:10,preferred:24),15)
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:30,preferred:24),12)
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:30,preferred:8),8)
        XCTAssertEqual(JournalPlaybackBudget.sampleRate(activeCount:0,preferred:0),1)
    }
    func testMovieConversionBudgetUsesDisplayedPixelsAndKeepsAllTiersBounded() throws {
        XCTAssertEqual(PaperRasterMovieGeometry.previewMaxPixel(width:70,height:65,displayScale:3),240)
        XCTAssertEqual(PaperRasterMovieGeometry.previewMaxPixel(width:100,height:90,displayScale:3),360)
        XCTAssertEqual(PaperRasterMovieGeometry.previewMaxPixel(width:170,height:100,displayScale:3),540)
        XCTAssertEqual(PaperRasterMovieGeometry.previewMaxPixel(width:300,height:150,displayScale:3),720)
        XCTAssertEqual(PaperRasterMovieGeometry.previewMaxPixel(width:.infinity,height:150,displayScale:3),360)
        let source=CGRect(x:0,y:0,width:1920,height:1080)
        XCTAssertEqual(try XCTUnwrap(PaperRasterMovieGeometry.scale(for:source,maxPixel:240)),0.125,accuracy:0.0001)
        XCTAssertEqual(try XCTUnwrap(PaperRasterMovieGeometry.scale(for:source,maxPixel:720)),0.375,accuracy:0.0001)
        XCTAssertEqual(try XCTUnwrap(PaperRasterMovieGeometry.scale(for:source,maxPixel:960)),0.5,accuracy:0.0001)
        XCTAssertNil(PaperRasterMovieGeometry.scale(for:source,maxPixel:961))
        XCTAssertNil(PaperRasterMovieGeometry.scale(for:source,maxPixel:10000))
        XCTAssertEqual(PaperRasterMovieGeometry.scale(for:CGRect(x:0,y:0,width:80,height:100),maxPixel:240),1)
    }
    func testRotatedTransparentStickerIsClippedOnlyByThePaper() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:120,height:64),format:format).image { context in
            UIColor.red.setFill();context.cgContext.fill(CGRect(x:4,y:8,width:112,height:48))
            UIColor.blue.setFill();context.cgContext.fill(CGRect(x:8,y:12,width:16,height:16))
        }
        let key=PersonalStore.digest(try XCTUnwrap(image.pngData()))
        var item=PersonalLayer(sticker:key,at:LayerPoint(x:0.5,y:0.5),whiteEdge:false,kind:.sticker)
        item.stickerAspect=120.0/64.0;item.edge = .original;item.shadow=false
        var page=PersonalPage();page.paperRatio = .portrait;page.paperColor=JournalRGB(r:1,g:1,b:1);page.items=[item]
        let paper=try XCTUnwrap(page.fixedBounds)
        func redCoverage(_ page:PersonalPage,sampleTime:Double?=10)throws->(count:Int,fraction:Double) {
            let rendered=try JournalExport.render(day:"2026-12-13",page:page,theme:.coffee,images:[key:image],sampleTime:sampleTime)
            let cg=try XCTUnwrap(rendered.cgImage),w=cg.width,h=cg.height
            var pixels=[UInt8](repeating:0,count:w*h*4)
            try pixels.withUnsafeMutableBytes { data in
                let context=try XCTUnwrap(CGContext(data:data.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue))
                context.draw(cg,in:CGRect(x:0,y:0,width:w,height:h))
            }
            var count=0
            for i in stride(from:0,to:pixels.count,by:4) where pixels[i]>180 && pixels[i+1]<70 && pixels[i+2]<70 {count+=1}
            return (count,Double(count)/Double(w*h))
        }
        let upright=try redCoverage(page).count;XCTAssertGreaterThan(upright,1000)
        page.items[0].angle=37
        let rotated=try redCoverage(page).count
        XCTAssertEqual(Double(rotated),Double(upright),accuracy:Double(upright)*0.06,"Rotation must not crop an interior sticker")
        let center=page.items[0].at
        page.items[0].at.x=(paper.maxX+8)/340
        page.items[0]=PaperBoardGeometry.authoredPlacement(page.items[0],in:paper)
        let clipped=try redCoverage(page).count;XCTAssertGreaterThan(clipped,0);XCTAssertLessThan(clipped,rotated)
        page.items[0].at=center;page.items[0]=PaperBoardGeometry.authoredPlacement(page.items[0],in:paper)
        XCTAssertEqual(try redCoverage(page).count,rotated,"Returning to center restores the entire sticker")
        for angle in [0.0,37.0,90.0,143.0] {
            page.items[0].angle=angle
            for coastal in [false,true] {
                var recipe=JournalPageRevealRecipe();recipe.coastalWipe=coastal
                page.revealRecipe=recipe
                // Still images and movie frames use different export resolutions.
                // Compare their coverage of the same logical paper at the same 2% tolerance.
                let still=try redCoverage(page,sampleTime:nil).fraction
                let movie=try redCoverage(page,sampleTime:10).fraction
                XCTAssertEqual(movie,still,accuracy:still*0.02,"Settled movie must match the static render at angle \(angle), coastal \(coastal)")
            }
        }
    }
    func testMovieFrameRenderDoesNotUseStaticTrimForMovingSticker() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        func frame(_ color:UIColor)->UIImage {
            UIGraphicsImageRenderer(size:CGSize(width:80,height:80),format:format).image {ctx in
                color.setFill();ctx.cgContext.fill(CGRect(x:20,y:20,width:40,height:40))
            }
        }
        let red=frame(.red),blue=frame(.blue)
        let first=try XCTUnwrap(red.pngData()),second=try XCTUnwrap(blue.pngData())
        let a=PersonalStore.digest(first),b=PersonalStore.digest(second)
        let rect=TemplateStickerTrim(x:0.25,y:0.25,width:0.5,height:0.5)
        var layer=PersonalLayer(sticker:a,at:.center)
        layer.stickerAspect=1;layer.templateStickerTrim=rect
        layer.dynamicSticker=JournalDynamicSticker(frames:[a,b],fps:2,sourceMovie:String(repeating:"a",count:64))
        XCTAssertTrue(layer.dynamicSticker?.valid == true)
        var page=PersonalPage();page.paperRatio = .portrait;page.items=[layer]
        let cached=try XCTUnwrap(JournalStickerAlpha.crop(red,trim:rect))
        let samples=[a:first,b:second]
        let start=try StudioMovie.renderFrame(page:page,theme:.coffee,images:[a:red],trim:[layer.id:cached],samples:[:],time:0,frameData:{samples[$0]})
        let end=try StudioMovie.renderFrame(page:page,theme:.coffee,images:[a:red],trim:[layer.id:cached],samples:[:],time:0.5,frameData:{samples[$0]})
        // Same crop and placement, but different source pixels must reach the
        // exact compositor used by the MP4 writer.
        XCTAssertEqual(start.size,end.size)
        XCTAssertNotEqual(try XCTUnwrap(start.pngData()),try XCTUnwrap(end.pngData()))
        let withoutCache=try StudioMovie.renderFrame(page:page,theme:.coffee,images:[a:red],trim:[:],samples:[:],time:0.5,frameData:{samples[$0]})
        XCTAssertEqual(end.pngData(),withoutCache.pngData())
        let sampled=try StudioMovie.sampledInputs(page:page,images:[a:red],trim:[layer.id:cached],
            samples:[:],time:0.5,frameData:{samples[$0]})
        XCTAssertEqual(sampled.page.items[0].id,layer.id)
        XCTAssertEqual(sampled.page.items[0].templateStickerTrim,rect)
        XCTAssertNil(sampled.trim[layer.id])
        XCTAssertEqual(page.items[0].sticker,a)
        XCTAssertNotEqual(sampled.page.items[0].sticker,a)
        var paused=page
        paused.items[0].motionPaused=true
        let pausedFrame=try StudioMovie.sampledInputs(page:paused,images:[a:red],trim:[layer.id:cached],
            samples:[:],time:0.5,frameData:{_ in nil})
        XCTAssertEqual(pausedFrame.page.items[0].sticker,a)
        XCTAssertNotNil(pausedFrame.trim[layer.id])
    }

    func testPaperColorMotionDurationUsesRealSequenceAndIgnoresPausedLayers() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let a=String(repeating:"a",count:64),b=String(repeating:"b",count:64)
        var active=PersonalLayer(sticker:a,at:.center)
        active.dynamicSticker=JournalDynamicSticker(frames:[a,b],fps:2,sourceMovie:String(repeating:"c",count:64))
        var paused=active
        paused.id=UUID();paused.motionPaused=true
        paused.dynamicSticker=JournalDynamicSticker(frames:[a,b,a,b],fps:2,sourceMovie:String(repeating:"d",count:64))
        var page=PersonalPage();page.items=[active,paused]
        let duration=try await StudioMovie.previewDuration(page:page,store:store)
        XCTAssertEqual(duration,1,accuracy:0.0001)
        page.items[0].motionPaused=true
        do {
            _=try await StudioMovie.previewDuration(page:page,store:store)
            XCTFail("Paused media must not supply a moving preview")
        } catch {}
    }

    func testMovieBackgroundSampleDoesNotReplaceAStaticPhotoWithTheSamePoster() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func fill(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 80, height: 80), format: format).image {
                color.setFill()
                $0.cgContext.fill(CGRect(x: 0, y: 0, width: 80, height: 80))
            }
        }
        let poster = fill(.red)
        let frame = fill(.blue)
        let key = PersonalStore.digest(try XCTUnwrap(poster.pngData()))
        let movie = String(repeating: "b", count: 64)
        var page = PersonalPage()
        page.paperRatio = .portrait
        page.paperBackground = PaperBackgroundAsset(still: key, movie: movie)
        var photo = PersonalLayer(sticker: key, at: .center, kind: .photo)
        photo.photoAspect = 1
        page.items = [photo]
        let actual = try StudioMovie.renderFrame(page: page, theme: .coffee, images: [key: poster], trim: [:],
                                                samples: [movie: frame], time: 0, frameData: { _ in nil })
        let frameKey = PersonalStore.digest(try XCTUnwrap(frame.pngData()))
        page.paperBackground = PaperBackgroundAsset(still: frameKey, movie: nil)
        let expected = try JournalExport.render(day: "", page: page, theme: .coffee,
                                                images: [key: poster, frameKey: frame], sampleTime: 0)
        XCTAssertEqual(actual.pngData(), expected.pngData())
    }

    func testDynamicPlaybackUsesVisibleResolutionAndElapsedTime() {
        XCTAssertEqual(JournalDynamicPlayback.tier(logical:CGSize(width:80,height:90),unit:0.5,displayScale:3),.small)
        XCTAssertEqual(JournalDynamicPlayback.tier(logical:CGSize(width:80,height:90),unit:2,displayScale:3),.medium)
        XCTAssertEqual(JournalDynamicPlayback.index(elapsed:0,fps:10,count:20),0)
        XCTAssertEqual(JournalDynamicPlayback.index(elapsed:0.35,fps:10,count:20),3)
        XCTAssertEqual(JournalDynamicPlayback.index(elapsed:2.25,fps:10,count:20),2)
        XCTAssertNil(JournalDynamicPlayback.index(elapsed:.infinity,fps:10,count:20))
        XCTAssertNil(JournalDynamicPlayback.index(elapsed:1,fps:0,count:20))
    }

    func testLiveBackgroundFallbackKeepsItsFramingWhenMovieIsUnavailable() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let still=UIGraphicsImageRenderer(size:CGSize(width:100,height:100),format:format).image { context in
            UIColor.red.setFill()
            context.cgContext.fill(CGRect(x:0,y:0,width:50,height:100))
            UIColor.blue.setFill()
            context.cgContext.fill(CGRect(x:50,y:0,width:50,height:100))
        }
        let asset=PaperBackgroundAsset(still:String(repeating:"a",count:64),movie:String(repeating:"b",count:64))
        for x in [1.0,-1.0] {
            let view=PaperBackgroundSurface(asset:asset,image:still,play:true,framing:.init(zoom:2,x:x))
                .frame(width:60,height:80)
            let renderer=ImageRenderer(content:view)
            renderer.scale=1
            let rendered=try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(rendered.width,60)
            XCTAssertEqual(rendered.height,80)
            let pixel=try XCTUnwrap(rendered.cropping(to:CGRect(x:30,y:40,width:1,height:1)))
            let bitmap=CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            let context=try XCTUnwrap(CGContext(data:nil,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:bitmap))
            context.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1))
            let channel=try XCTUnwrap(context.data).assumingMemoryBound(to:UInt8.self)
            XCTAssertGreaterThan(channel[x>0 ? 0:2],220)
            XCTAssertLessThan(channel[x>0 ? 2:0],30)
            XCTAssertEqual(channel[3],255)
        }
    }

    func testLivePhotoStillValidationIsBoundedAndRejectsIncompleteData() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:120,height:160),format:format).image {context in
            UIColor.systemTeal.setFill();context.cgContext.fill(CGRect(x:0,y:0,width:120,height:160))
        }
        let data=try XCTUnwrap(image.pngData())
        XCTAssertTrue(PaperBackgroundAsset.validImage(data))
        XCTAssertFalse(PaperBackgroundAsset.validImage(Data([1,2,3,4])))
        XCTAssertFalse(PaperBackgroundAsset.validImage(Data()))
        let wideContext=CGContext(data:nil,width:8193,height:1,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
        let wide=try JournalSubjectLiftService.encodePNG(XCTUnwrap(wideContext?.makeImage()))
        XCTAssertFalse(PaperBackgroundAsset.validImage(wide),"Oversized still-image dimensions must be rejected before decoding")
    }

    func testDynamicSubjectPreviewDecoderUsesBoundedThumbnails() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:1200,height:800),format:format).image {context in
            UIColor.systemOrange.setFill();context.cgContext.fill(CGRect(x:0,y:0,width:1200,height:800))
        }
        let url=root.appendingPathComponent("cutout.png")
        try XCTUnwrap(image.pngData()).write(to:url,options:.atomic)
        let decoded=try await Task.detached(priority:.userInitiated) {
            try JournalSubjectLiftService.previewCutouts([url],maximumPixelSize:128)
        }.value
        let preview=try XCTUnwrap(decoded.first)
        XCTAssertEqual(preview.width,128)
        XCTAssertEqual(preview.height,85)
        let full=try await Task.detached(priority:.userInitiated){try JournalSubjectLiftService.decodeCutout(url)}.value
        XCTAssertEqual(full.width,1200)
        XCTAssertEqual(full.height,800)
        XCTAssertEqual(decoded.count,1)
    }

    func testDynamicFrameCompositorProducesBoundedPixelOnlyFrames() throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:32,height:24),format:format).image {context in
            UIColor.systemOrange.setFill();context.cgContext.fillEllipse(in:CGRect(x:4,y:2,width:24,height:20))
        }
        let source=try XCTUnwrap(image.cgImage)
        let cutout=try JournalSubjectLiftService.encodePNG(source)
        let frames=try JournalSubjectLiftService.renderAnimationFrames(
            [(bounds:CGRect(x:0,y:0,width:1,height:1),cutout:cutout)],
            union:CGRect(x:0,y:0,width:1,height:1),size:CGSize(width:32,height:24))
        XCTAssertEqual(frames.count,1)
        let output=try XCTUnwrap(UIImage(data:frames[0])?.cgImage)
        XCTAssertEqual(output.width,32);XCTAssertEqual(output.height,24)
    }

    func testDynamicFrameCompositorKeepsCutoutUprightAndTracksTopLeftBounds() throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:8,height:8),format:format).image { drawing in
            UIColor.red.setFill()
            drawing.cgContext.fill(CGRect(x:0,y:0,width:8,height:4))
            UIColor.blue.setFill()
            drawing.cgContext.fill(CGRect(x:0,y:4,width:8,height:4))
        }
        let cutout=try XCTUnwrap(image.pngData())
        let frames=try JournalSubjectLiftService.renderAnimationFrames([
            (bounds:CGRect(x:0.25,y:0.125,width:0.5,height:0.5),cutout:cutout),
            (bounds:CGRect(x:0.25,y:0.375,width:0.5,height:0.5),cutout:cutout)
        ],union:CGRect(x:0,y:0,width:1,height:1),size:CGSize(width:16,height:16))

        func pixel(_ frame:CGImage,_ y:Int) throws -> [UInt8] {
            let crop=try XCTUnwrap(frame.cropping(to:CGRect(x:8,y:y,width:1,height:1)))
            let bitmap=CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            let context=try XCTUnwrap(CGContext(data:nil,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:bitmap))
            context.draw(crop,in:CGRect(x:0,y:0,width:1,height:1))
            let bytes=try XCTUnwrap(context.data).assumingMemoryBound(to:UInt8.self)
            return Array(UnsafeBufferPointer(start:bytes,count:4))
        }

        XCTAssertEqual(frames.count,2)
        for (frame,offset) in zip(frames,[2,6]) {
            let pixels=try XCTUnwrap(UIImage(data:frame)?.cgImage)
            let upper=try pixel(pixels,offset+1),lower=try pixel(pixels,offset+6)
            XCTAssertGreaterThan(upper[0],upper[2],"The original top remains red")
            XCTAssertGreaterThan(lower[2],lower[0],"The original bottom remains blue")
            XCTAssertEqual(try pixel(pixels,offset-1)[3],0,"The subject follows top-left placement")
            XCTAssertEqual(try pixel(pixels,offset+8)[3],0,"The rest of the frame remains transparent")
        }
    }

    func testDailyForegroundNoiseFloorUsesMaskPixels() {
        XCTAssertFalse(JournalSubjectLiftService.isReliableDailySubject(pixelCount:3,totalPixels:10000))
        XCTAssertFalse(JournalSubjectLiftService.isReliableDailySubject(pixelCount:4,totalPixels:10000))
        XCTAssertTrue(JournalSubjectLiftService.isReliableDailySubject(pixelCount:5,totalPixels:10000))
        XCTAssertTrue(JournalSubjectLiftService.isReliableDailySubject(pixelCount:400,totalPixels:100000))
        XCTAssertFalse(JournalSubjectLiftService.isReliableDailySubject(pixelCount:1,totalPixels:0))
    }

    func testSubjectExtractionRejectsWholeFrameMasks() {
        XCTAssertFalse(JournalSubjectLiftService.isSeparatedSubject(pixelCount:10_000,totalPixels:10_000))
        XCTAssertFalse(JournalSubjectLiftService.isSeparatedSubject(pixelCount:9_999,totalPixels:10_000))
        XCTAssertFalse(JournalSubjectLiftService.isSeparatedSubject(pixelCount:9_901,totalPixels:10_000))
        XCTAssertFalse(JournalSubjectLiftService.isSeparatedSubject(pixelCount:0,totalPixels:10_000))
        XCTAssertTrue(JournalSubjectLiftService.isSeparatedSubject(pixelCount:9_900,totalPixels:10_000))
        XCTAssertTrue(JournalSubjectLiftService.isSeparatedSubject(pixelCount:6_000,totalPixels:10_000))
    }

    func testSubjectExtractionDoesNotPassThroughTransparentSource() async throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:128,height:128),format:format).image { context in
            UIColor.gray.setFill()
            context.cgContext.fill(CGRect(x:2,y:2,width:124,height:124))
        }
        let source=try XCTUnwrap(image.pngData())
        let item=PickedPaperBackground(still:source,movie:nil)

        let imported=try await JournalNewPageImportFlow.prepareSubject(item,importTransparentSticker:true)
        guard case .still(let original,let importedSticker)=imported else {
            return XCTFail("Explicit transparent import should produce a static sticker")
        }
        XCTAssertEqual(original,source)
        XCTAssertEqual(importedSticker,source)

        // Vision may find no subject in this uniform image. If it returns one,
        // extraction must use that result instead of passing through the input.
        if let extracted=try? await JournalNewPageImportFlow.prepareSubject(item,importTransparentSticker:false) {
            guard case .still(_,let cutout)=extracted else {
                return XCTFail("A static source cannot produce a motion sticker")
            }
            XCTAssertNotEqual(cutout,source)
        }
    }

    func testManualContourPreservesOriginalAndProducesTransparentCutout() async throws {
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:folder)}
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:100,height:100),format:format).image {ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:100,height:100))
        }.pngData())
        let points=[CGPoint(x:0.2,y:0.2),CGPoint(x:0.8,y:0.2),CGPoint(x:0.5,y:0.8)]
        XCTAssertNil(JournalManualContour.bounds([.zero,CGPoint(x:1,y:0),CGPoint(x:1,y:1),CGPoint(x:0,y:1)]))
        XCTAssertNil(JournalManualContour.bounds([.zero,CGPoint(x:0.01,y:0.01),CGPoint(x:0.02,y:0.02)]))
        let source=try await JournalSubjectLiftService.extractManual(data,points:points,into:folder)
        XCTAssertEqual(try Data(contentsOf:source.original),data)
        XCTAssertEqual(source.cutouts.count,1)
        let image=try XCTUnwrap(UIImage(contentsOfFile:source.cutouts[0].path)?.cgImage)
        XCTAssertEqual(image.width,60);XCTAssertEqual(image.height,60)
        var bytes=[UInt8](repeating:0,count:60*60*4)
        let ok=bytes.withUnsafeMutableBytes {buffer -> Bool in
            guard let ctx=CGContext(data:buffer.baseAddress,width:60,height:60,bitsPerComponent:8,bytesPerRow:240,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return false}
            ctx.draw(image,in:CGRect(x:0,y:0,width:60,height:60));return true
        }
        XCTAssertTrue(ok)
        XCTAssertLessThan(bytes.filter{$0==255}.count,60*60*2)
        XCTAssertGreaterThan(bytes[(30*60+30)*4+3],200)
        XCTAssertTrue([bytes[3],bytes[(59*60)*4+3]].contains{ $0<10 })
    }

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
        async let b = loader.image(url, tier: .small, prefetch: true)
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

    func testVisibleThumbnailPromotesQueuedPrefetchWithoutSecondDecode() async throws {
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:url)}
        let format=UIGraphicsImageRendererFormat();format.scale=1
        let source=UIGraphicsImageRenderer(size:CGSize(width:320,height:160),format:format).image {ctx in
            UIColor.red.setFill();ctx.fill(CGRect(x:0,y:0,width:320,height:160))
        }
        try XCTUnwrap(source.pngData()).write(to:url)
        let background=DispatchQueue(label:"moments.test.suspended.prefetch")
        background.suspend()
        let loader=JournalThumbnailLoader(prefetchQueue:background)
        let warming=Task {@MainActor in await loader.image(url,tier:.small,prefetch:true)}
        for _ in 0..<100 where loader.decodeCount==0 {await Task.yield()}
        XCTAssertEqual(loader.decodeCount,1)
        let shown=expectation(description:"visible request must finish while prefetch lane is suspended")
        let visible=Task {@MainActor in
            let result=await loader.image(url,tier:.small)
            shown.fulfill()
            return result
        }
        await fulfillment(of:[shown],timeout:3)
        background.resume()
        let first=await warming.value,second=await visible.value
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
        XCTAssertEqual(second?.cgImage?.width,160)
        XCTAssertEqual(loader.decodeCount,1)
    }

    func testPageIndexRefreshesAfterAppendAndArchive() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let first=try store.createBook(name:"Index",finish:.fine)
        let ref=store.bookRef(first)
        XCTAssertEqual(store.pageKeys(ref),[first])
        XCTAssertEqual(store.pageKeys(ref),[first])
        let second=try store.appendBookPage(ref)
        XCTAssertEqual(store.pageKeys(ref),[first,second])
        guard case .custom(let id)=ref else {XCTFail("Expected a custom book");return}
        try store.archiveBook(id,archived:true)
        XCTAssertTrue(store.pageKeys(ref).isEmpty)
        try store.archiveBook(id,archived:false)
        XCTAssertEqual(store.pageKeys(ref),[first,second])
    }

    func testStaticRunPartitionKeepsEveryObjectAndZOrder() {
        func layer(locked:Bool)->PersonalLayer {
            var item=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
            item.kind = .sticker;item.locked=locked
            return item
        }
        let first=(0..<3).map{_ in layer(locked:true)}
        let moving=layer(locked:false)
        var clip=layer(locked:true);clip.photoMovie=String(repeating:"b",count:64)
        let last=(0..<4).map{_ in layer(locked:true)}
        let input=first+[moving,clip]+last
        let runs=JournalPreparedLayerRun.partition(input,enabled:true)
        XCTAssertEqual(runs.flatMap(\.layers).map(\.id),input.map(\.id))
        XCTAssertEqual(runs.filter(\.prepared).map{$0.layers.count},[3,4])
        XCTAssertFalse(JournalPreparedLayerRun.artworkEligible(clip))
        XCTAssertEqual(JournalPreparedLayerRun.partition(input,enabled:false).count,input.count)
    }

    func testRigidPoseReusesOnlyEquivalentMediaGeometry() throws {
        let board=PaperBoardGeometry(extent:CGRect(x:0,y:0,width:340,height:453),unit:1.5)
        var base=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        base.kind = .sticker;base.whiteEdge=false;base.shadow=false;base.stickerAspect=1
        var next=base;next.at=LayerPoint(x:0.6,y:0.45);next.angle=30;next.scale=1.2
        let pose=try XCTUnwrap(EditorRigidPose.make(base:base,candidate:next,board:board))
        XCTAssertEqual(pose.scale,1.2,accuracy:0.0001)
        XCTAssertEqual(pose.offset.width,51,accuracy:0.0001)
        XCTAssertEqual(pose.offset.height,-25.5,accuracy:0.0001)
        XCTAssertEqual(pose.angle,30)
        next.whiteEdge=true
        XCTAssertNil(EditorRigidPose.make(base:base,candidate:next,board:board))
        var styled=base;styled.shadow=true;next=styled;next.scale=1.2
        XCTAssertNil(EditorRigidPose.make(base:styled,candidate:next,board:board))
        next=styled;next.at=LayerPoint(x:0.6,y:0.45)
        XCTAssertNotNil(EditorRigidPose.make(base:styled,candidate:next,board:board))
    }

    func testLayerSignalsOnlyNotifyAffectedArtworkAndResetAcrossDays() {
        let state=EditorRealtimePreview()
        let a=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        let b=PersonalLayer(sticker:String(repeating:"b",count:64),at:.center)
        let unrelated=PersonalLayer(sticker:String(repeating:"c",count:64),at:.center)
        let first=state.signal(for:a.id),second=state.signal(for:b.id),third=state.signal(for:unrelated.id)
        XCTAssertTrue(first === state.signal(for:a.id))
        var counts=[0,0,0]
        let c1=first.changes.sink{counts[0]+=1}
        let c2=second.changes.sink{counts[1]+=1}
        let c3=third.changes.sink{counts[2]+=1}
        defer {c1.cancel();c2.cancel();c3.cancel()}
        var page=PersonalPage();page.items=[a,b]
        state.setPair(page,day:"2026-12-15")
        XCTAssertEqual(counts,[1,1,0])
        for i in 1...30 {
            page.items[0].at=LayerPoint(x:Double(i)/100,y:0.5)
            state.setPair(page,day:"2026-12-15")
        }
        XCTAssertEqual(counts,[31,1,0])
        state.setPair(page,day:"2026-12-16")
        XCTAssertEqual(counts,[32,2,0])
        state.clearAll()
        XCTAssertEqual(counts,[33,3,0])
    }

    func testRigidPresentationMatrixUsesPivotAndThenTranslation() {
        let size=CGSize(width:340,height:453)
        let anchor=UnitPoint(x:0.25,y:0.7)
        let pivot=CGPoint(x:size.width*anchor.x,y:size.height*anchor.y)
        let shift=CGSize(width:12,height:-7)
        let matrix=EditorRigidPose.matrix(scale:1.3,degrees:90,offset:shift,anchor:anchor,size:size)
        let moved=pivot.applying(matrix)
        XCTAssertEqual(moved.x,pivot.x+shift.width,accuracy:0.0001)
        XCTAssertEqual(moved.y,pivot.y+shift.height,accuracy:0.0001)
        let edge=CGPoint(x:pivot.x+10,y:pivot.y).applying(matrix)
        XCTAssertEqual(edge.x,moved.x,accuracy:0.0001)
        XCTAssertEqual(edge.y,moved.y+13,accuracy:0.0001)
        XCTAssertEqual(EditorRigidPose.matrix(scale:1,degrees:0,offset:.zero,anchor:anchor,size:size),.identity)
    }

    func testRealtimePagePreviewDoesNotCrossDayAndClearsOnCommit() {
        let state=EditorRealtimePreview()
        var base=PersonalPage();base.paperRatio = .portrait
        let layer=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        base.items=[layer]
        var pair=base;pair.items[0].at=LayerPoint(x:0.4,y:0.5)
        state.setPair(pair,day:"2026-12-15")
        XCTAssertEqual(state.page.applying(to:base,day:"2026-12-15",allowGroup:true),pair)
        XCTAssertEqual(state.page.applying(to:base,day:"2026-12-14",allowGroup:true),base)
        state.clearPair()
        XCTAssertEqual(state.page.applying(to:base,day:"2026-12-15",allowGroup:true),base)
        var width=layer;width.scale=0.8
        state.setWidth(width,day:"2026-12-15")
        XCTAssertEqual(state.page.applying(to:base,day:"2026-12-15",allowGroup:true).items.first,width)
        state.clearAll()
        XCTAssertEqual(state.page,EditorRealtimePreview.PageSample())
    }

    func testNativeVideoPolicyRejectsCompositedSurfaces() {
        XCTAssertTrue(JournalVideoRenderPolicy.nativeAllowed(explicit:true,blur:0,hasMaterial:false))
        XCTAssertFalse(JournalVideoRenderPolicy.nativeAllowed(explicit:false,blur:0,hasMaterial:false))
        XCTAssertFalse(JournalVideoRenderPolicy.nativeAllowed(explicit:true,blur:1,hasMaterial:false))
        XCTAssertFalse(JournalVideoRenderPolicy.nativeAllowed(explicit:true,blur:0,hasMaterial:true))
        XCTAssertFalse(JournalVideoRenderPolicy.nativeAllowed(explicit:true,blur:.nan,hasMaterial:false))
    }

    func testObjectDragPresentationRejectsInvalidAndResets() {
        let state=EditorObjectDragPresentation()
        let paper=CGRect(x:0,y:0,width:340,height:453)
        let result=PaperAlignment.resolve(rect:CGRect(x:2,y:1,width:50,height:70),paper:paper,peers:[])
        state.update(translation:CGSize(width:12,height:4),alignment:result)
        XCTAssertEqual(state.translation,CGSize(width:12,height:4))
        XCTAssertEqual(state.alignment,result)
        state.update(translation:CGSize(width:CGFloat.nan,height:0),alignment:.init())
        XCTAssertEqual(state.translation,CGSize(width:12,height:4))
        state.reset()
        XCTAssertEqual(state.translation,.zero)
        XCTAssertEqual(state.alignment,.init())
    }

    func testPreparedAlignmentPreservesHysteresisAndTieOrder() {
        let paper=CGRect(x:0,y:0,width:340,height:453)
        let peers=(0..<30).map {CGRect(x:$0*7,y:$0*11,width:30,height:40)}
        let guides=PaperAlignment.Guides(paper:paper,peers:peers)
        var previous=PaperAlignment.Result()
        for x in stride(from:-10,through:350,by:2) {
            let rect=CGRect(x:x,y:60,width:51,height:73)
            let reference=PaperAlignment.resolve(rect:rect,paper:paper,peers:peers,previous:previous)
            let prepared=PaperAlignment.resolve(rect:rect,guides:guides,previous:previous)
            XCTAssertEqual(reference,prepared)
            previous=prepared
        }
    }

    func testCancelledThumbnailRequestDoesNotScheduleDecode() async {
        let loader=JournalThumbnailLoader()
        let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let task=Task { @MainActor in await loader.image(url,tier:.detail,prefetch:true) }
        task.cancel()
        let image=await task.value
        XCTAssertNil(image)
        XCTAssertEqual(loader.decodeCount,0)
    }

    func testOffMainContourCanBeReusedByEditorWithoutCrossingAssetOrSize() async throws {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        func fixture()->UIImage {
            UIGraphicsImageRenderer(size:CGSize(width:60,height:40),format:format).image {ctx in
                UIColor.orange.setFill()
                ctx.cgContext.fillEllipse(in:CGRect(x:0,y:0,width:60,height:40))
            }
        }
        let image=fixture(),size=CGSize(width:64,height:64)
        let style=try XCTUnwrap(NotebookCutoutStyle(item:PersonalLayer(sticker:"cat",at:.center),image:image,stamp:size))
        XCTAssertEqual(style.rect,CGRect(x:2,y:12,width:60,height:40))
        let request=StickerContourRequest(image:image,size:size,fitted:style.rect,radius:2,path:false)
        let cache=StickerContourCache()
        let output=await cache.preview(request)
        guard case .mask(let mask)?=output else{return XCTFail("No interactive mask")}
        let original=try XCTUnwrap(cache.mask(image:image,size:size,fitted:style.rect,radius:2))
        XCTAssertTrue(original === mask)
        XCTAssertEqual(cache.renderCount,1)
        XCTAssertNil(cache.cachedPreview(.init(image:fixture(),size:size,fitted:style.rect,radius:2,path:false)))
        XCTAssertNil(cache.cachedPreview(.init(image:image,size:size,fitted:style.rect,radius:3,path:false)))
        XCTAssertNil(cache.cachedPreview(.init(image:image,size:size,fitted:style.rect,radius:2,path:true)))
        cache.clear()
        XCTAssertNil(cache.cachedPreview(request))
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
