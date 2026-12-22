import XCTest
import SwiftUI
import UIKit
@testable import MomentsPersonal

final class LamplightGridTests: XCTestCase {
    private func recipe(_ month:Int = 5) -> MomentTemplate {
        var value=MomentTemplate(.lamp)
        value.year=2026
        value.month=month
        return value
    }

    private func roundTrip(_ page:PersonalPage) throws -> PersonalPage {
        try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(page))
    }

    func testLegacyGridMigratesOnceWithOriginalFourToSixRowGeometry() throws {
        for (month,rows) in [(2,4),(3,5),(5,6)] {
            var old=PersonalPage()
            old.studio=recipe(month)
            old.paperRatio = .portrait
            let migrated=try roundTrip(old)
            let grid=try XCTUnwrap(migrated.items.first(where: \.isLamplightGrid))
            let bounds=try XCTUnwrap(migrated.fixedBounds)
            XCTAssertEqual(grid.decoration?.lamplightGridRows,rows)
            XCTAssertEqual(grid.displayOpacity,0.48,accuracy:0.0001)
            XCTAssertEqual(grid.at.x*1290,618.75,accuracy:0.0001)
            XCTAssertEqual(grid.at.y*340/Double(bounds.height)*1720,762+Double(rows)*recipe(month).cellHeight/2,accuracy:0.0001)
            XCTAssertEqual(grid.logicalSize().width/bounds.width*1290,1067.5,accuracy:0.0001)
            XCTAssertEqual(try roundTrip(migrated),migrated)
            XCTAssertEqual(try roundTrip(old).items.map(\.id),[grid.id])
        }
        var old=PersonalPage()
        old.paperRatio = .portrait
        var off=recipe()
        off.ornaments=false
        old.studio=off
        XCTAssertTrue(try roundTrip(old).items.isEmpty)
    }

    func testGridHitTargetsLinesNotBlankCellsEvenWhenSelected() throws {
        let applied=try recipe().apply(to:PersonalPage())
        let grid=try XCTUnwrap(applied.items.first(where: \.isLamplightGrid))
        let frame=CGRect(x:0,y:0,width:280,height:180)
        for chosen in [false,true] {
            let hit=JournalObjectHitShape(layer:grid,chosen:chosen).path(in:frame)
            XCTAssertTrue(hit.contains(CGPoint(x:40,y:15)))
            XCTAssertFalse(hit.contains(CGPoint(x:20,y:15)))
        }
    }

    func testPortableTemplatePreservesGridTransformOrIntentionalDeletion() throws {
        var page=try recipe().apply(to:PersonalPage())
        let index=try XCTUnwrap(page.items.firstIndex(where: \.isLamplightGrid))
        page.items[index].at.x += 0.01
        page.items[index].at.y -= 0.04
        page.items[index].scale=0.85
        page.items[index].angle=7
        let captured=try MomentTemplate.capture(page)
        let portable=try JSONDecoder().decode(MomentTemplate.self,from:JSONEncoder().encode(captured))
        let recreated=try portable.apply(to:PersonalPage())
        let grid=try XCTUnwrap(recreated.items.first(where: \.isLamplightGrid))
        XCTAssertEqual(grid.at.x,page.items[index].at.x,accuracy:0.0001)
        XCTAssertEqual(grid.at.y,page.items[index].at.y,accuracy:0.0001)
        XCTAssertEqual(grid.scale,page.items[index].scale)
        XCTAssertEqual(grid.angle,page.items[index].angle)

        let nextPeriod=recipe(2)
        let adjusted=try nextPeriod.apply(to:page,preserveLamplightGrid:true)
        XCTAssertEqual(adjusted.items.first?.at,page.items[index].at)
        XCTAssertEqual(adjusted.items.first?.decoration?.lamplightGridRows,4)

        page.items.remove(at:index)
        let deleted=try roundTrip(page)
        XCTAssertFalse(deleted.items.contains(where: \.isLamplightGrid))
        XCTAssertFalse(try nextPeriod.apply(to:deleted,preserveLamplightGrid:true).items.contains(where: \.isLamplightGrid))
        let withoutGrid=try MomentTemplate.capture(deleted)
        XCTAssertFalse(withoutGrid.showsLamplightGrid)
        XCTAssertFalse(try withoutGrid.apply(to:PersonalPage()).items.contains(where: \.isLamplightGrid))
        XCTAssertTrue(try recipe().apply(to:deleted).items.contains(where: \.isLamplightGrid))
    }

    @MainActor
    func testMovingDeletingAndUndoDoNotModifyPhotoOrDate() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let day=PersonalDay.today
        let store=PersonalStore(root:root)
        let image=UIGraphicsImageRenderer(size:CGSize(width:8,height:8)).pngData { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x:0,y:0,width:8,height:8))
        }
        _=try store.keepPhotos([image],day:day)
        try store.applyStudio(recipe(),day:day)
        let original=store.displayPage(day)
        let grid=try XCTUnwrap(original.items.first(where: \.isLamplightGrid))
        let originalPhotos=original.items.filter(\.isPhoto)
        XCTAssertEqual(originalPhotos.count,1)
        var moved=grid
        moved.at.y -= 0.03
        store.beginHistory()
        try store.update(moved,day:day)
        XCTAssertEqual(store.displayPage(day).studio,original.studio)
        XCTAssertEqual(store.displayPage(day).items.filter(\.isPhoto),originalPhotos)
        XCTAssertEqual(store.displayPage(day).items.first(where: \.isLamplightGrid)?.at,moved.at)
        try store.remove(grid.id,day:day)
        let reopened=PersonalStore(root:root)
        XCTAssertFalse(reopened.displayPage(day).items.contains(where: \.isLamplightGrid))
        XCTAssertEqual(reopened.displayPage(day).studio,original.studio)
        XCTAssertEqual(reopened.displayPage(day).items.filter(\.isPhoto),originalPhotos)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day).items.first(where: \.isLamplightGrid)?.at,moved.at)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),original)
    }
}
