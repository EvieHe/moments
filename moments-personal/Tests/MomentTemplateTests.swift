import XCTest
@testable import MomentsPersonal

final class MomentTemplateTests: XCTestCase {
    private func page(_ n:Int) -> PersonalPage {
        var page = PersonalPage()
        page.paperRatio = .portrait
        page.items = (0..<n).map { i in
            var item = PersonalLayer(sticker:"secret-\(i)", at:.center)
            item.kind = .photo
            item.photoAspect = 1.5
            return item
        }
        return page
    }
    func testCalendarOrdinalAndSixRows() throws {
        var recipe = MomentTemplate(.lamp)
        recipe.year=2026
        recipe.month=5
        XCTAssertEqual(recipe.rows,6)
        let p = try recipe.apply(to:page(31))
        XCTAssertTrue(p.fitsPaper)
        XCTAssertEqual(p.items.last?.sticker,"secret-30")
        recipe.month=2
        XCTAssertThrowsError(try recipe.apply(to:p))
        XCTAssertEqual(p.items.count,31)
    }
    func testCoastMaskAndMovie() throws {
        var p=page(1)
        p.items[0].photoMovie=String(repeating:"a",count:64)
        let placed=try MomentTemplate(.coast).apply(to:p)
        XCTAssertTrue(try XCTUnwrap(placed.items[0].photoContour).valid)
        XCTAssertEqual(placed.items[0].photoMovie,String(repeating:"a",count:64))
        XCTAssertTrue(placed.fitsPaper)
        XCTAssertThrowsError(try MomentTemplate(.coast).apply(to:page(2)))
    }
    func testPortableRecipeDoesNotExportMedia() throws {
        var source=try MomentTemplate(.summer).apply(to:page(4))
        source.revealRecipe?.speed = .slow
        let data=try JSONEncoder().encode(MomentTemplate.capture(source))
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("secret-"))
        let decoded=try JSONDecoder().decode(MomentTemplate.self,from:data)
        let result=try decoded.apply(to:page(4))
        XCTAssertEqual(result.revealRecipe?.speed,.slow)
        for (a,b) in zip(result.items,source.items) {
            XCTAssertEqual(a.at.x,b.at.x,accuracy:0.001)
            XCTAssertEqual(a.at.y,b.at.y,accuracy:0.001)
        }
    }
    func testPageRoundTripAndIncrementalImport() throws {
        var page = try MomentTemplate(.summer).apply(to:page(0))
        let first = try page.studioBatch(self.page(1).items)
        page.items += first
        let second = try page.studioBatch(self.page(1).items)
        XCTAssertNotEqual(first.first?.at,second.first?.at)
        page.items += second
        let data = try JSONEncoder().encode(page)
        let reopened = try JSONDecoder().decode(PersonalPage.self,from:data)
        XCTAssertEqual(reopened.studio,page.studio)
        XCTAssertEqual(reopened.items,page.items)
        XCTAssertThrowsError(try page.studioBatch(self.page(3).items))
    }
    func testRejectInvalidAndKeepLock() throws {
        var source=page(2)
        source.items[1].locked=true
        var recipe=MomentTemplate(.coast)
        XCTAssertEqual(try recipe.apply(to:source).items[1],source.items[1])
        recipe.month=13
        XCTAssertThrowsError(try recipe.apply(to:source))
    }
}
