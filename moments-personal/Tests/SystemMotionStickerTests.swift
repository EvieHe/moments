import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

@MainActor
final class SystemMotionStickerTests:XCTestCase {
    func testCatalogStableIDsTimingAndLegacyRecipe() throws {
        XCTAssertEqual(JournalSystemMotionPreset.allCases.map(\.rawValue),["frost-tree","light-tree","mini-fireworks","gold-orbit","stardust","steam","heart","snow"])
        XCTAssertEqual(JournalSystemMotionPreset.duration,3)
        XCTAssertEqual(JournalSystemMotionPreset.phase(seconds:3),0,accuracy:0.0001)
        XCTAssertEqual(JournalSystemMotionPreset.phase(seconds:1.5,speed:2),0,accuracy:0.0001)
        let legacy=try JSONDecoder().decode(JournalDecorationMotion.self,from:Data(#"{"effect":"Sparkle","speed":1,"paused":false}"#.utf8))
        XCTAssertNil(legacy.systemPreset)
        XCTAssertEqual(legacy.cycleDuration,2.5)
        for preset in JournalSystemMotionPreset.allCases {
            XCTAssertTrue(preset.matches(preset.chinese))
            XCTAssertTrue(preset.matches(preset.english))
            let recipe=JournalDecorationMotion(systemPreset:preset)
            XCTAssertEqual(recipe.cycleDuration,3)
            XCTAssertTrue(recipe.valid)
            XCTAssertEqual(try JSONDecoder().decode(JournalDecorationMotion.self,from:JSONEncoder().encode(recipe)),recipe)
            XCTAssertTrue(VectorKitBundle.valid(preset.placement(day:"2026-12-15")))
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
    func testPlacementDoesNotCreateCollectionOrDailyRecordAndReopens() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day="2026-12-15"
        let personal=store.notebook.stickers,daily=store.notebook.dailyStickers
        let preset=JournalSystemMotionPreset.frostTree
        let first=try store.addDecoration(preset.placement(day:day),day:day,motion:.init(systemPreset:preset))
        let second=try store.addDecoration(preset.placement(day:day),day:day,motion:.init(systemPreset:preset))
        XCTAssertNotEqual(first.id,second.id)
        XCTAssertEqual(store.notebook.stickers.keys.sorted(),personal.keys.sorted())
        XCTAssertEqual(store.notebook.dailyStickers?.count,daily?.count)
        XCTAssertTrue(first.isDecoration);XCTAssertFalse(first.hasMedia)
        XCTAssertFalse(first.supportsDecorationRatio)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==first.id})?.decorationMotion?.systemPreset,preset)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==second.id})?.decorationMotion?.systemPreset,preset)
        XCTAssertNoThrow(try reopened.backup())
    }
}
