import XCTest
@testable import MomentsPersonal

final class DirectLayoutCatalogTests: XCTestCase {
    func testWhitespaceGapPreservesAuthoredOuterFrameAndShapeRoundTrip() throws {
        let recipe=try XCTUnwrap(DirectLayoutCatalog.recipes.first{$0.count==2 && $0.isWhitespace})
        let choice=JournalDirectLayout.Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:recipe.id)
        var page=PersonalPage();page.paperRatio = .portrait
        let paper=try XCTUnwrap(page.fixedBounds)
        let width=min(paper.width,paper.height*recipe.ratio),height=width/recipe.ratio
        let outer=CGRect(x:paper.midX-width/2,y:paper.midY-height/2,width:width,height:height)
        var a=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        a.photoAspect=2;a.crop=PhotoCrop(x:0.1,y:0.1,width:0.7,height:0.8)
        var b=PersonalLayer(sticker:String(repeating:"b",count:64),at:.center,kind:.photo)
        b.photoAspect=0.7
        page.items=try JournalDirectLayout.arranged([a,b],choice:choice,in:outer,group:UUID(),initial:true)
        let ids=Set(page.items.map(\.id)),initialGap=try XCTUnwrap(page.items.first?.directLayoutGap)
        let narrow=try JournalDirectLayout.styled(page,ids:ids,parameter:.gap,value:2)
        XCTAssertTrue(narrow.items.allSatisfy{$0.directLayoutOuterBounds==outer})
        let restored=try JournalDirectLayout.styled(narrow,ids:ids,parameter:.gap,value:initialGap)
        XCTAssertEqual(restored.items.map(\.at),page.items.map(\.at))
        XCTAssertEqual(restored.items.map(\.crop),page.items.map(\.crop))
        XCTAssertEqual(restored.items.map(\.id),page.items.map(\.id))
        var shaped=restored
        for _ in 0..<4 {
            shaped=try JournalDirectLayout.styled(shaped,ids:ids,parameter:.shape,value:1)
            shaped=try JournalDirectLayout.styled(shaped,ids:ids,parameter:.shape,value:0)
        }
        for (before,after) in zip(restored.items,shaped.items) {
            XCTAssertEqual(before.logicalSize().width,after.logicalSize().width,accuracy:0.001)
            XCTAssertEqual(before.logicalSize().height,after.logicalSize().height,accuracy:0.001)
            XCTAssertEqual(before.crop,after.crop)
            XCTAssertEqual(before.at,after.at)
            XCTAssertEqual(before.directLayoutOuterBounds,after.directLayoutOuterBounds)
        }
    }

    func testPreviouslyTinyStickerCanFillLargerSlotWithoutChangingMedia() throws {
        var sticker=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center)
        sticker.stickerAspect=1;sticker.templateStickerBaseEdge=8;sticker.scale=0.25
        let group=UUID()
        let large=try JournalDirectLayout.placed(sticker,in:CGRect(x:40,y:40,width:100,height:100),
            group:group,choiceID:"L01-01:10000",index:0,initial:false)
        XCTAssertEqual(large.logicalSize().width,100,accuracy:0.001)
        let small=try JournalDirectLayout.placed(large,in:CGRect(x:40,y:40,width:12,height:12),
            group:group,choiceID:"L01-01:10000",index:0,initial:false)
        let again=try JournalDirectLayout.placed(small,in:CGRect(x:40,y:40,width:100,height:100),
            group:group,choiceID:"L01-01:10000",index:0,initial:false)
        XCTAssertEqual(again.logicalSize().width,100,accuracy:0.001)
        XCTAssertEqual(again.id,sticker.id)
        XCTAssertEqual(again.sticker,sticker.sticker)
    }

    func testReferenceCoverageAndGeometry() throws {
        let recipes=DirectLayoutCatalog.recipes
        XCTAssertEqual(recipes.count,320)
        XCTAssertEqual(Set(recipes.map(\.id)).count,320)
        XCTAssertEqual(recipes.filter{$0.kind=="partition"}.count,282)
        XCTAssertEqual(recipes.filter(\.isWhitespace).count,37)
        for recipe in recipes {
            let count=try XCTUnwrap(Int(recipe.id.dropFirst().prefix(2)))
            XCTAssertEqual(recipe.count,count,recipe.id)
            let choice=JournalDirectLayout.Choice(pattern:.balanced,ratio:recipe.ratio,recipeID:recipe.id)
            XCTAssertEqual(JournalDirectLayout.choice(choice.id),choice,recipe.id)
            for width in [100.0,340.0] {
                let bounds=CGRect(x:0,y:0,width:width,height:width/recipe.ratio)
                let frames=choice.frames(count:count,in:bounds,gap:0)
                XCTAssertEqual(frames.count,count,recipe.id)
                for (i,frame) in frames.enumerated() {
                    XCTAssertGreaterThan(frame.width,0,recipe.id)
                    XCTAssertGreaterThan(frame.height,0,recipe.id)
                    XCTAssertTrue(bounds.insetBy(dx:-0.001,dy:-0.001).contains(frame),recipe.id)
                    for prior in frames.prefix(i) {
                        let overlap=prior.intersection(frame)
                        XCTAssertTrue(overlap.isNull || overlap.width<0.001 || overlap.height<0.001,recipe.id)
                    }
                }
                let area=frames.reduce(CGFloat(0)){$0+$1.width*$1.height}
                if recipe.kind=="partition" {XCTAssertEqual(area,bounds.width*bounds.height,accuracy:0.01,recipe.id)}
                if recipe.isWhitespace {XCTAssertLessThan(area,bounds.width*bounds.height,recipe.id)}
            }
        }
    }
}
