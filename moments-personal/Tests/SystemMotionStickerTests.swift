import XCTest
import SwiftUI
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
            XCTAssertNotNil(renderer.uiImage,preset.rawValue)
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
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==first.id})?.decorationMotion?.systemPreset,preset)
        XCTAssertEqual(reopened.page(day).items.first(where:{$0.id==second.id})?.decorationMotion?.systemPreset,preset)
        XCTAssertNoThrow(try reopened.backup())
    }
}
