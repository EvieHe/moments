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
        XCTAssertEqual(p.items.filter(\.studioMedia).count,31)
        XCTAssertEqual(p.items.filter(\.isLamplightGrid).count,1)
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
    func testImportWithoutChoosingTemplateKeepsFreePage() throws {
        let photo = page(1).items[0]
        var live = page(2).items[1]
        live.photoMovie = String(repeating:"a",count:64)
        let sticker = PersonalLayer(sticker:"sample-sticker",at:.center)
        for (incoming, stickers) in [([photo],false),([photo,live],false),([sticker,sticker],true)] {
            var draft = page(0)
            let imported = try draft.studioBatch(incoming,stickers:stickers,automatic:true)
            draft.items.append(contentsOf:imported)
            let reopened = try JSONDecoder().decode(PersonalPage.self,from:JSONEncoder().encode(draft))
            XCTAssertNil(reopened.studio)
            XCTAssertNil(reopened.paperBackground)
            XCTAssertNil(reopened.paperColor)
            XCTAssertNil(reopened.revealRecipe)
            XCTAssertEqual(reopened.items.map(\.sticker),incoming.map(\.sticker))
            XCTAssertEqual(reopened.items.map(\.photoMovie),incoming.map(\.photoMovie))
        }
    }

    func testOrdinaryImportOnTemplatedPageDoesNotConsumeSlots() throws {
        let template = MomentTemplate(.coast)
        let source = try template.apply(to:page(1))
        let incoming = page(2).items
        let free = try source.studioBatch(incoming)
        XCTAssertEqual(free.map(\.id),incoming.map(\.id))
        XCTAssertThrowsError(try source.studioBatch(incoming,fillTemplate:true))
        XCTAssertEqual(source.studio,template)
        XCTAssertEqual(source.items.filter(\.studioMedia).count,1)
    }
    func testPageRoundTripAndIncrementalImport() throws {
        var page = try MomentTemplate(.summer).apply(to:page(0))
        let first = try page.studioBatch(self.page(1).items,fillTemplate:true)
        page.items += first
        let second = try page.studioBatch(self.page(1).items,fillTemplate:true)
        XCTAssertNotEqual(first.first?.at,second.first?.at)
        page.items += second
        let data = try JSONEncoder().encode(page)
        let reopened = try JSONDecoder().decode(PersonalPage.self,from:data)
        XCTAssertEqual(reopened.studio,page.studio)
        XCTAssertEqual(reopened.items,page.items)
        XCTAssertThrowsError(try page.studioBatch(self.page(3).items,fillTemplate:true))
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

extension MomentTemplateTests {
    func testAuthoredElementsRoundTripWithoutPrivateMedia() throws {
        var p=try MomentTemplate(.summer).apply(to:page(2))
        var text=PersonalLayer(sticker:"",at:.center,kind:.text)
        text.content="Late summer"
        text.sourcePhoto="private-origin"
        p.items.append(text)
        p.studio?.strokes=[.init(points:[.center,.init(x:0.6,y:0.8)])]
        let data=try JSONEncoder().encode(MomentTemplate.capture(p))
        XCTAssertFalse(String(decoding:data,as:UTF8.self).contains("private-origin"))
        let recipe=try JSONDecoder().decode(MomentTemplate.self,from:data)
        let loaded=try recipe.apply(to:page(2))
        XCTAssertEqual(loaded.studio?.strokes?.count,1)
        XCTAssertEqual(loaded.allText,"Late summer")
        XCTAssertEqual(try recipe.apply(to:loaded).items.filter(\.isText).count,1)
    }

    func testRejectMediaInjectionAndDanglingBackground() throws {
        var recipe=MomentTemplate(.summer)
        recipe.fixed=page(1).items
        XCTAssertFalse(recipe.valid)
        recipe.fixed=nil
        recipe.background=PaperBackgroundAsset(still:String(repeating:"b",count:64))
        XCTAssertThrowsError(try StudioPackage(template:recipe).validate())
        recipe.strokes=[.init(points:[.center,.init(x:-1,y:0)])]
        XCTAssertFalse(recipe.valid)
    }
}

extension MomentTemplateTests {
    func testExportAndReplayTiming() {
        var recipe=MomentTemplate(.lamp).motion
        XCTAssertEqual(recipe.progress(at:0,order:1),0)
        XCTAssertGreaterThan(recipe.progress(at:0.1,order:0),recipe.progress(at:0.1,order:1))
        XCTAssertEqual(recipe.progress(at:3.9,order:30),1)
        recipe.effect = .none
        XCTAssertEqual(recipe.progress(at:0,order:3),1)
    }
}

extension MomentTemplateTests {
    func testSlotAppearanceRoundTrip() throws {
        var original = try MomentTemplate(.summer).apply(to:page(4))
        original.items[0].objectOpacity = 0.6
        original.items[0].photoBrightness = 0.12
        original.items[0].flippedX = true
        let bytes = try JSONEncoder().encode(MomentTemplate.capture(original))
        var recipe = try JSONDecoder().decode(MomentTemplate.self,from:bytes)
        let applied = try recipe.apply(to:page(4))
        XCTAssertEqual(applied.items[0].objectOpacity,0.6)
        XCTAssertEqual(applied.items[0].photoBrightness,0.12)
        XCTAssertEqual(applied.items[0].flippedX,true)
        recipe.slots[0].opacity = 2
        XCTAssertFalse(recipe.valid)
    }
}
