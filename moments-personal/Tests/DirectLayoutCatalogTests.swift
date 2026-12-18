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

    func testSinglePhotoLayoutCatalogKeepsOriginalRatioAndMediaIdentity() throws {
        var page=PersonalPage();page.paperRatio = .portrait
        let paper=try XCTUnwrap(page.fixedBounds)
        var photo=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        photo.photoAspect=1.5
        photo.crop=PhotoCrop(x:0.1,y:0.1,width:0.8,height:0.8)
        page.items=[photo]
        let initial=try XCTUnwrap(JournalDirectLayout.recommended([photo],in:paper))
        let options=JournalDirectLayout.singleChoices(photo,in:paper)
        XCTAssertEqual(options.first,initial)
        XCTAssertEqual(options.count,8)
        XCTAssertEqual(options.filter{$0.recipe?.isWhitespace == true}.count,3)
        let originalCrop=photo.crop
        let ids=Set([photo.id])
        let square=try XCTUnwrap(options.first{$0.recipeID=="L01-02"})
        var changed=try JournalDirectLayout.reflow(page,ids:ids,choice:square)
        let group=try XCTUnwrap(changed.items.first?.directLayoutGroup)
        for choice in options {
            changed=try JournalDirectLayout.reflow(changed,ids:ids,choice:choice)
            changed.normalizeDirectLayoutGroups()
            let item=try XCTUnwrap(changed.items.first)
            XCTAssertEqual(item.id,photo.id)
            XCTAssertEqual(item.sticker,photo.sticker)
            XCTAssertEqual(item.crop,originalCrop)
            XCTAssertEqual(item.directLayoutGroup,group)
            XCTAssertEqual(JournalDirectLayout.choice(item.directLayoutChoice),choice)
            XCTAssertEqual(JournalDirectLayout.recommended([item],in:paper),initial)
            XCTAssertTrue(changed.fitsPaper)
        }
    }

    func testSinglePhotoWhitespaceCompositionDoesNotChangePaperOrOtherObjects() throws {
        var page=PersonalPage();page.paperRatio = .portrait
        let paper=try XCTUnwrap(page.fixedBounds)
        var photo=PersonalLayer(sticker:String(repeating:"a",count:64),at:.center,kind:.photo)
        photo.photoAspect=1.5
        var note=PersonalLayer(sticker:"",at:LayerPoint(x:0.5,y:0.12),kind:.text)
        note.content="A quiet day"
        page.items=[photo,note]
        let choices=JournalDirectLayout.singleChoices(photo,in:paper)
        let top=try XCTUnwrap(choices.first{$0.recipeID=="L01-06"})
        let bottom=try XCTUnwrap(choices.first{$0.recipeID=="L01-08"})
        let upper=try JournalDirectLayout.reflow(page,ids:[photo.id],choice:top)
        let lower=try JournalDirectLayout.reflow(upper,ids:[photo.id],choice:bottom)
        XCTAssertLessThan(upper.items[0].at.y,lower.items[0].at.y)
        XCTAssertEqual(lower.items[1],note)
        XCTAssertEqual(lower.paperRatio,page.paperRatio)
        XCTAssertEqual(lower.paperColor,page.paperColor)
        XCTAssertNil(lower.studio)
        XCTAssertTrue(lower.fitsPaper)
    }

    func testReferenceCoverageAndGeometry() throws {
        let recipes=DirectLayoutCatalog.recipes
        XCTAssertEqual(recipes.count,327)
        XCTAssertEqual(Set(recipes.map(\.id)).count,327)
        XCTAssertEqual(recipes.filter{$0.kind=="partition"}.count,282)
        XCTAssertEqual(recipes.filter(\.isWhitespace).count,40)
        XCTAssertEqual(DirectLayoutCatalog.byCount[1]?.count,8)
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
