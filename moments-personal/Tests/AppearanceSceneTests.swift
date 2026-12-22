import XCTest
@testable import MomentsPersonal

final class AppearanceSceneTests:XCTestCase {
    func testAllReviewedCandidatesAreRetained() {
        let scenes=AppearanceScene.all
        XCTAssertEqual(scenes.map(\.id),["O1","O2","O3","O4","F1","F2","F3","F4","M1","M2","M3","M4","C1","C2","C3","C4","S1","S2","S3","S4","N1","N2"])
        XCTAssertEqual(Set(scenes.map(\.imagePath)).count,22)
        XCTAssertEqual(Set(scenes.map(\.groupZH)).count,6)
        for scene in scenes {
            XCTAssertEqual(scene.url(width:360)?.scheme,"https")
            XCTAssertEqual(scene.url(width:2400)?.scheme,"https")
            XCTAssertNotNil(URL(string:scene.sourcePage))
            XCTAssertFalse(scene.author.isEmpty)
        }
    }

    func testCoverPresetsKeepExistingMediaAndUseKnownScenes() {
        XCTAssertEqual(CoverStylePreset.all.count,12)
        let ids=Set(AppearanceScene.all.map(\.id))
        var draft=NotebookCoverAppearance()
        draft.photo=PaperBackgroundAsset(still:String(repeating:"a",count:64),movie:nil)
        for preset in CoverStylePreset.all {
            XCTAssertNotNil(JournalColorPalette.parse(preset.hex))
            if let id=preset.sceneID {XCTAssertTrue(ids.contains(id))}
            let next=preset.appearance(from:draft)
            XCTAssertEqual(next.photo,draft.photo)
            XCTAssertEqual(next.source,preset.source)
        }
    }
}
