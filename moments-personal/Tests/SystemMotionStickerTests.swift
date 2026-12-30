import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

@MainActor
final class SystemMotionStickerTests:XCTestCase {
    func testCatalogStableIDsTimingAndLegacyRecipe() throws {
        XCTAssertEqual(JournalSystemMotionPreset.allCases.filter{!$0.isCoffeeMotion}.map(\.rawValue),["frost-tree","light-tree","mini-fireworks","gold-orbit","stardust","steam","heart","snow"])
        XCTAssertEqual(JournalSystemMotionPreset.originalCatalog.map(\.rawValue),["surface-orbit-v2","typography-ring-v2","letter-rain-v2","gold-orbit-v2","quiet-steam-v2","christmas-trace-v2","cloud-snow-v2","cloud-dust-v2","color-shower-v2","gold-tree-v2","silver-tree-v2","blue-drops-v2","rainbow-glint-v2","music-notes-v2","little-stars-v2","little-cat-v2","little-snowman-v2","little-swimmer-v2"])
        XCTAssertEqual(JournalSystemMotionPreset.duration,3)
        XCTAssertEqual(JournalSystemMotionPreset.phase(seconds:3),0,accuracy:0.0001)
        XCTAssertEqual(JournalSystemMotionPreset.phase(seconds:1.5,speed:2),0,accuracy:0.0001)
        let legacy=try JSONDecoder().decode(JournalDecorationMotion.self,from:Data(#"{"effect":"Sparkle","speed":1,"paused":false}"#.utf8))
        XCTAssertNil(legacy.systemPreset)
        XCTAssertEqual(legacy.cycleDuration,2.5)
        for preset in JournalSystemMotionPreset.allCases.filter({!$0.isCoffeeMotion}) {
            XCTAssertTrue(preset.matches(preset.chinese))
            XCTAssertTrue(preset.matches(preset.english))
            let recipe=JournalDecorationMotion(systemPreset:preset)
            XCTAssertEqual(recipe.cycleDuration,3)
            XCTAssertTrue(recipe.valid)
            XCTAssertEqual(try JSONDecoder().decode(JournalDecorationMotion.self,from:JSONEncoder().encode(recipe)),recipe)
            XCTAssertTrue(VectorKitBundle.valid(preset.placement(day:"2026-12-15")))
            let url=try XCTUnwrap(JournalSystemMotionFrames.resourceURL(preset),preset.rawValue)
            let pack=try XCTUnwrap(JournalSystemMotionPack(Data(contentsOf:url)),preset.rawValue)
            for index in 0..<60 {XCTAssertNotNil(pack.png(index),preset.rawValue)}
            XCTAssertNil(pack.png(60))
            XCTAssertTrue(JournalSystemMotionFrames.shared.available(preset))
            let sample=try XCTUnwrap(JournalSystemMotionFrames.shared.frame(preset,index:36))
            XCTAssertEqual(sample.width,320);XCTAssertEqual(sample.height,320)
            let renderer=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:preset.posterPhase).frame(width:160,height:160))
            renderer.scale=1
            let poster=try XCTUnwrap(renderer.uiImage,preset.rawValue)
            let raster=try XCTUnwrap(poster.cgImage,preset.rawValue)
            var rgba=[UInt8](repeating:0,count:raster.width*raster.height*4)
            let drawn=rgba.withUnsafeMutableBytes { bytes -> Bool in
                guard let ctx=CGContext(data:bytes.baseAddress,width:raster.width,height:raster.height,bitsPerComponent:8,bytesPerRow:raster.width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else{return false}
                ctx.draw(raster,in:CGRect(x:0,y:0,width:raster.width,height:raster.height));return true
            }
            XCTAssertTrue(drawn,preset.rawValue)
            let alpha=stride(from:3,to:rgba.count,by:4).map{rgba[$0]}
            XCTAssertTrue(alpha.contains(0),preset.rawValue+" transparent background")
            XCTAssertTrue(alpha.contains(where:{$0>32}),preset.rawValue+" nonempty poster")
            let other=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:0.25).frame(width:160,height:160));other.scale=1
            XCTAssertNotEqual(poster.pngData(),other.uiImage?.pngData(),preset.rawValue+" changes with time")
        }
    }
    func testApprovedChristmasAssetPacks() throws {
        let presets=JournalSystemMotionPreset.christmasAssets
        XCTAssertEqual(presets.count,4)
        XCTAssertEqual(JournalSystemMotionPreset.phase(seconds:5.2,duration:5.2),0,accuracy:0.0001)
        let available=presets.filter{JournalSystemMotionFrames.shared.available($0)}
        // All four assets are now committed. A packaging regression must fail CI.
        XCTAssertEqual(available,presets)
        XCTAssertEqual(JournalSystemMotionPreset.catalog.count,19)
        XCTAssertFalse(JournalSystemMotionPreset.catalog.contains(.christmasTrace))
        XCTAssertFalse(JournalSystemMotionPreset.catalog.contains(.goldTree))
        XCTAssertFalse(JournalSystemMotionPreset.catalog.contains(.silverTree))
        for preset in presets {
            XCTAssertFalse(preset.usesProceduralMotion)
            XCTAssertFalse(preset.supportsPerspective)
            XCTAssertEqual(JournalDecorationMotion(systemPreset:preset).cycleDuration,5.2)
            let url=try XCTUnwrap(JournalSystemMotionFrames.resourceURL(preset))
            let pack=try XCTUnwrap(JournalSystemMotionPack(Data(contentsOf:url)))
            for i in 0..<60 {XCTAssertNotNil(pack.png(i))}
            let poster=try XCTUnwrap(JournalSystemMotionFrames.shared.frame(preset,index:36))
            XCTAssertEqual(poster.width,320);XCTAssertEqual(poster.height,320)
            XCTAssertNotEqual(pack.png(10),pack.png(36))
            XCTAssertTrue(JournalSystemMotionPreset.catalog.contains(preset))
        }
    }
    func testCoffeeMotionParametersAndPoster() throws {
        XCTAssertEqual(JournalSystemMotionPreset.originalCatalog.filter(\.supportsPerspective).count,6)
        for preset in JournalSystemMotionPreset.originalCatalog {
            var recipe=JournalDecorationMotion(systemPreset:preset)
            XCTAssertEqual(recipe.resolvedPerspective,0.36)
            XCTAssertEqual(recipe.resolvedBrightness,1)
            recipe.perspective=0.7;recipe.brightness=1.3;recipe.ringText="COFFEE"
            XCTAssertTrue(recipe.valid)
            XCTAssertEqual(try JSONDecoder().decode(JournalDecorationMotion.self,from:JSONEncoder().encode(recipe)),recipe)
            let first=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:0.35).frame(width:240,height:240))
            first.scale=1
            let brighter=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:0.35,brightness:0.5).frame(width:240,height:240))
            brighter.scale=1
            XCTAssertNotEqual(first.uiImage?.pngData(),brighter.uiImage?.pngData(),preset.rawValue+" brightness")
            let perspective=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:0.35,perspective:0.7).frame(width:240,height:240))
            perspective.scale=1
            if preset.supportsPerspective {XCTAssertNotEqual(first.uiImage?.pngData(),perspective.uiImage?.pngData(),preset.rawValue+" geometry")}
            else {XCTAssertEqual(first.uiImage?.pngData(),perspective.uiImage?.pngData(),preset.rawValue+" no perspective")}
            let second=ImageRenderer(content:JournalSystemMotionArtwork(preset:preset,phase:0.65,perspective:0.7,brightness:1.3,text:"COFFEE").frame(width:240,height:240))
            second.scale=1
            XCTAssertNotNil(first.uiImage)
            XCTAssertNotNil(second.uiImage)
            XCTAssertNotEqual(first.uiImage?.pngData(),second.uiImage?.pngData(),preset.rawValue)
            recipe.brightness=2
            XCTAssertFalse(recipe.valid)
        }
    }
    func testPlacementDoesNotCreateCollectionOrDailyRecordAndReopens() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day="2026-12-15"
        let personal=store.notebook.stickers,daily=store.notebook.dailyStickers
        let preset=JournalSystemMotionPreset.typographyRing
        var recipe=JournalDecorationMotion(systemPreset:preset)
        recipe.perspective=0.7;recipe.brightness=1.3;recipe.ringText="COFFEE"
        let first=try store.addDecoration(preset.placement(day:day),day:day,motion:recipe)
        let second=try store.addDecoration(preset.placement(day:day),day:day,motion:.init(systemPreset:preset))
        XCTAssertNotEqual(first.id,second.id)
        XCTAssertEqual(store.notebook.stickers.keys.sorted(),personal.keys.sorted())
        XCTAssertEqual(store.notebook.dailyStickers?.count,daily?.count)
        XCTAssertTrue(first.isDecoration);XCTAssertFalse(first.hasMedia)
        XCTAssertFalse(first.supportsDecorationRatio)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==first.id})?.decorationMotion,recipe)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==second.id})?.decorationMotion?.systemPreset,preset)
        let backup=try reopened.backup()
        let destination=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:destination)}
        let restored=PersonalStore(root:destination)
        try restored.restore(backup)
        XCTAssertEqual(restored.page(day).items.first(where:{$0.id==first.id})?.decorationMotion,recipe)
        XCTAssertTrue(restored.notebook.requiresSystemMotionReader)
        XCTAssertTrue(restored.notebook.requiresCoffeeMotionReader)
        XCTAssertEqual(restored.notebook.stickers.keys.sorted(),personal.keys.sorted())
        XCTAssertEqual(restored.notebook.dailyStickers?.count,daily?.count)
        // Exercise the framed archive boundary as well as JSON backup.
        let snapshot=try reopened.archiveSnapshot()
        let archive=root.appendingPathComponent("coffee-test.moments")
        try PersonalArchive.export(snapshot.0,mediaDirectory:snapshot.1,to:archive)
        XCTAssertTrue(try Data(contentsOf:archive).starts(with:PersonalArchive.coffeeMotionMagic))
        let staging=destination.appendingPathComponent("archive-staging")
        switch try PersonalArchive.read(archive,stagingIn:staging) {
        case .archive(let notebook):
            XCTAssertEqual(notebook.pages[day]?.items.first(where:{$0.id==first.id})?.decorationMotion,recipe)
        case .legacy:XCTFail("Coffee Motion archive must be recognized")
        }
        var work=try reopened.workSelection(pageKeys:[day]).manifest
        XCTAssertEqual(work.version,7)
        XCTAssertEqual(work.minimumReader,7)
        try WorkPackageCodec.validate(work)
        work.version=6;work.minimumReader=6
        XCTAssertThrowsError(try WorkPackageCodec.validate(work))
    }
    func testMotionRingUsesExistingElementMaskAndTemplate() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day="2026-12-15"
        let preset=JournalSystemMotionPreset.typographyRing
        var recipe=JournalDecorationMotion(systemPreset:preset)
        recipe.perspective=0.55;recipe.brightness=1.2;recipe.ringText="MATCHA"
        var layer=try store.addDecoration(preset.placement(day:day),day:day,motion:recipe)
        XCTAssertTrue(layer.supportsEraser)
        XCTAssertTrue(layer.supportsElementMask)
        let stroke=JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:500,hardness:1,restore:false)
        let logical=layer.logicalSize(),unit=160/max(1,max(logical.width,logical.height))
        func pixels(_ value:PersonalLayer,time:Double)->Data? {
            let renderer=ImageRenderer(content:PaperObjectArt(layer:value,image:nil,unit:unit,decorationSampleTime:time)
                .frame(width:logical.width*unit,height:logical.height*unit))
            renderer.scale=1
            return renderer.uiImage?.pngData()
        }
        let initial=pixels(layer,time:0.5)
        XCTAssertNotNil(initial)
        layer.elementMask=[stroke]
        XCTAssertTrue(layer.editorPropertiesValid)
        let masked=pixels(layer,time:0.5)
        XCTAssertNotNil(masked);XCTAssertNotEqual(initial,masked)
        // A completely erased rotating ring must remain invisible for all frames.
        XCTAssertEqual(masked,pixels(layer,time:1.4))
        let fixed=try XCTUnwrap(layer.studioFixed(at:LayerPoint(x:0.5,y:0.5)))
        XCTAssertEqual(fixed.elementMask,layer.elementMask)
        XCTAssertEqual(fixed.decorationMotion,recipe)
        layer.elementMask?.append(JournalTextMaskStroke(points:[LayerPoint(x:0,y:0)],radius:500,hardness:1,restore:true))
        XCTAssertEqual(initial,pixels(layer,time:0.5))
    }
    func testCoffeeMotionExchangeVersionsAndUnicode() throws {
        let legacy=JournalDecorationMotion(systemPreset:.frostTree)
        let current=JournalDecorationMotion(systemPreset:.surfaceOrbit)
        XCTAssertFalse(legacy.requiresCoffeeMotionReader)
        XCTAssertTrue(current.requiresCoffeeMotionReader)
        XCTAssertEqual(MomentsSchema.backupVersion(capture:false,composition:false,v31:false,editor:true,systemMotion:true,coffeeMotion:true),12)
        XCTAssertFalse(MomentsSchema.acceptsBackup(11,capture:false,composition:false,editor:true,systemMotion:true,coffeeMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsBackup(12,capture:false,composition:false,editor:true,systemMotion:true,coffeeMotion:true))
        XCTAssertEqual(MomentsSchema.archiveVersion(capture:false,composition:false,v31:false,editor:true,systemMotion:true,coffeeMotion:true),13)
        XCTAssertFalse(MomentsSchema.acceptsArchive(12,capture:false,composition:false,editor:true,systemMotion:true,coffeeMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsArchive(13,capture:false,composition:false,editor:true,systemMotion:true,coffeeMotion:true))
        XCTAssertEqual(MomentsSchema.workVersion(extendedPage:true,editor:true,systemMotion:true,coffeeMotion:true),7)
        XCTAssertFalse(MomentsSchema.acceptsWork(6,minimumReader:6,extendedPage:true,editor:true,systemMotion:true,coffeeMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsWork(7,minimumReader:7,extendedPage:true,editor:true,systemMotion:true,coffeeMotion:true))
        let family="👨‍👩‍👧‍👦"
        let bounded=JournalDecorationMotion.boundedRingText(String(repeating:family,count:64))
        XCTAssertLessThanOrEqual(bounded.utf8.count,256)
        XCTAssertTrue(bounded.allSatisfy{String($0)==family})
        XCTAssertEqual(JournalDecorationMotion.boundedRingText(String(repeating:"A",count:100)).count,64)
        var recipe=current;recipe.ringText=bounded
        XCTAssertTrue(recipe.valid)
    }
    func testUnknownPresetRoundTripAndReaderGates() throws {
        let data=Data(#"{"effect":"Sparkle","speed":1,"paused":false,"systemPreset":"future-nebula-v2"}"#.utf8)
        let recipe=try JSONDecoder().decode(JournalDecorationMotion.self,from:data)
        XCTAssertTrue(recipe.valid);XCTAssertTrue(recipe.isSystemPreset)
        XCTAssertNil(recipe.systemPreset);XCTAssertEqual(recipe.systemPresetID,"future-nebula-v2")
        XCTAssertEqual(try JSONDecoder().decode(JournalDecorationMotion.self,from:JSONEncoder().encode(recipe)),recipe)
        XCTAssertEqual(MomentsSchema.backupVersion(capture:false,composition:false,v31:false,editor:true,systemMotion:true),11)
        XCTAssertFalse(MomentsSchema.acceptsBackup(10,capture:false,composition:false,editor:true,systemMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsBackup(11,capture:false,composition:false,editor:true,systemMotion:true))
        XCTAssertEqual(MomentsSchema.archiveVersion(capture:false,composition:false,v31:false,editor:true,systemMotion:true),12)
        XCTAssertFalse(MomentsSchema.acceptsArchive(11,capture:false,composition:false,editor:true,systemMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsArchive(12,capture:false,composition:false,editor:true,systemMotion:true))
        XCTAssertEqual(MomentsSchema.workVersion(extendedPage:true,editor:true,systemMotion:true),6)
        XCTAssertFalse(MomentsSchema.acceptsWork(5,minimumReader:5,extendedPage:true,editor:true,systemMotion:true))
        XCTAssertTrue(MomentsSchema.acceptsWork(6,minimumReader:6,extendedPage:true,editor:true,systemMotion:true))
    }
}
