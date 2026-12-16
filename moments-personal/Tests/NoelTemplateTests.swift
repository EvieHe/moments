import XCTest
import UIKit
@testable import MomentsPersonal

final class NoelTemplateTests:XCTestCase {
    private func recipe(_ id:String)throws->MomentTemplate {
        try XCTUnwrap(MomentTemplate.noelCatalog().first{$0.catalogID==id})
    }

    @MainActor func testResourcesAndCatalog() throws {
        XCTAssertTrue(NoelCatalog.ready)
        let recipes=MomentTemplate.catalog().filter{$0.noelID != nil}
        XCTAssertEqual(recipes.map(\.catalogID),(1...31).map{String(format:"noel-%02d",$0)})
        let slots=recipes.flatMap(\.slots)
        XCTAssertEqual(slots.filter{$0.role == .photo}.count,148)
        XCTAssertEqual(slots.filter{$0.role == .sticker}.count,31)
        let all=NoelCatalog.designs.flatMap(\.nodes)
        XCTAssertEqual(Set(all.map(\.id)).count,all.count)
        for font in Set(all.compactMap(\.font)) {XCTAssertNotNil(UIFont(name:font,size:20),font)}
        for key in NoelCatalog.assets {XCTAssertNotNil(NoelCatalog.image(key)?.cgImage,key)}
        for r in recipes {
            XCTAssertNotNil(UIImage(named:"Noel/"+r.catalogID+"-poster.jpg"))
            XCTAssertTrue(r.valid,r.catalogID)
        }
        var bad=JournalDecoration(kind:.rectangle,width:40,height:40)
        bad.studioBitmap="../noel-01-poster"
        XCTAssertFalse(bad.valid)
    }

    @MainActor func testAllRatiosEmptyAndFilledRoundTrip() throws {
        let templates=MomentTemplate.noelCatalog()
        XCTAssertEqual(templates.count,31)
        for ratio in JournalPaperRatio.allCases {
            for r in templates {
                let name=r.catalogID+" "+ratio.rawValue
                var source=PersonalPage()
                source.paperRatio=ratio
                let empty=try r.apply(to:source)
                XCTAssertTrue(empty.fitsPaper && empty.paperGeometryValid,name)
                XCTAssertTrue(empty.items.allSatisfy{!$0.hasMedia},name)
                XCTAssertEqual(empty.studioVacantIndices.count,r.capacity,name)
                source.items=r.slots.reversed().enumerated().map { i,slot in
                    var layer=PersonalLayer(sticker:String(format:"%064x",i+1),at:.center,kind:slot.role == .sticker ? .sticker:.photo)
                    if layer.isSticker {layer.stickerAspect=i%2==0 ? 4.0:0.2}
                    else {layer.photoAspect=i%2==0 ? 0.5:2.0}
                    return layer
                }
                let page=try r.apply(to:source)
                XCTAssertTrue(page.fitsPaper && page.paperGeometryValid,name)
                XCTAssertTrue(page.studioVacantIndices.isEmpty,name)
                XCTAssertEqual(Set(page.items.filter(\.hasMedia).map(\.id)),Set(source.items.map(\.id)),name)
                XCTAssertEqual(page.items.filter{!$0.hasMedia}.map(\.id),empty.items.map(\.id),name)
                for layer in page.items {
                    XCTAssertTrue(layer.editorPropertiesValid,name)
                    XCTAssertTrue(layer.decoration?.valid ?? true,name)
                    guard layer.hasMedia else{continue}
                    let index=try XCTUnwrap(layer.studioSlotIndex)
                    let slot=r.slot(index,in:ratio.extent)
                    XCTAssertTrue(r.fitsRole(index,sticker:layer.isSticker),name)
                    if layer.isSticker {
                        let size=layer.logicalSize()
                        XCTAssertLessThanOrEqual(size.width,slot.frame.width*340+0.01,name)
                        XCTAssertLessThanOrEqual(size.height,slot.frame.height*ratio.height+0.01,name)
                        XCTAssertEqual(size.width/size.height,try XCTUnwrap(layer.stickerAspect),accuracy:0.001,name)
                        XCTAssertEqual(layer.decorationMotion?.studioLoop,slot.loop,name)
                    } else {
                        XCTAssertEqual(layer.photoGrade,slot.grade,name)
                        XCTAssertEqual(layer.photoContour,slot.contour,name)
                        XCTAssertEqual(layer.studioPhotoShade,slot.photoShade,name)
                    }
                }
                let saved=try JSONEncoder().encode(page)
                XCTAssertEqual(try JSONDecoder().decode(PersonalPage.self,from:saved),page,name)
            }
        }
    }

    @MainActor func testTypedRoutingKeepsSelectionAcrossLiftAndOverflow() throws {
        let pair=try recipe("noel-20")
        XCTAssertEqual(pair.routes([false,true],available:[0,1],canLift:[0]),[0:0,1:1])
        XCTAssertEqual(pair.routes([false,true,true],available:[0,1],canLift:[0]),[1:0,2:1])
        XCTAssertThrowsError(try pair.arranged(PersonalLayer(sticker:"photo",at:.center,kind:.photo),index:0,in:JournalPaperRatio.story.extent))
        let mixed=try recipe("noel-22")
        let ids=Array(0..<mixed.capacity)
        let plan=mixed.routes([true,false,false,false,false,false],available:ids)
        XCTAssertEqual(plan.count,5)
        XCTAssertNil(plan[5])
        XCTAssertEqual(mixed.slots[try XCTUnwrap(plan[0])].role,.sticker)
        var pinned=PersonalLayer(sticker:"photo",at:.center,kind:.photo)
        pinned.studioSlotIndex=plan[4]
        XCTAssertEqual(mixed.routes([false,true],available:ids,existing:[pinned],keep:true)[0],plan[4])
        let legacy=MomentTemplate.builtIn(.coast)
        XCTAssertFalse(legacy.hasTypedSlots)
        XCTAssertTrue(legacy.fitsRole(0,sticker:true) && legacy.fitsRole(0,sticker:false))
    }

    @MainActor func testDateLabelsAndDepthFollowSource() throws {
        var december=try recipe("noel-21")
        december.year=2026
        let feb=try XCTUnwrap(december.shiftedPeriod(2))
        let sheet=try feb.apply(to:PersonalPage())
        let words=sheet.items.compactMap(\.content)
        XCTAssertTrue(words.contains("2027") && words.contains("FEBRUARY") && words.contains("28"))
        XCTAssertFalse(words.contains("29"))
        XCTAssertTrue(try MomentTemplate.capture(sheet).valid)
        let card=try recipe("noel-09")
        var source=PersonalPage()
        source.items=[PersonalLayer(sticker:"first",at:.center,kind:.photo)]
        var page=try card.apply(to:source)
        XCTAssertEqual(page.studioDepthSource?.sticker,"first")
        XCTAssertEqual(page.items.filter(\.hasMedia).count,1)
        let photo=try XCTUnwrap(page.items.firstIndex(where:{$0.isPhoto}))
        page.items[photo].sticker="second"
        XCTAssertEqual(page.studioDepthSource?.sticker,"second")
        page.items.append(PersonalLayer(sticker:"extra",at:.center,kind:.sticker))
        XCTAssertLessThan(try XCTUnwrap(page.studioDepthOrder),page.items.count-1)
        page.items.remove(at:photo)
        XCTAssertNil(page.studioDepthSource)
    }

    @MainActor func testExportRendersUserPhotoInsideTornMask() throws {
        let tree=try recipe("noel-01")
        let size=CGSize(width:120,height:90)
        let renderer=UIGraphicsImageRenderer(size:size)
        func render(_ color:UIColor)throws->UIImage {
            let image=renderer.image{ctx in color.setFill();ctx.fill(CGRect(origin:.zero,size:size))}
            var source=PersonalPage()
            source.items=[PersonalLayer(sticker:"user",at:.center,kind:.photo)]
            let page=try tree.apply(to:source)
            XCTAssertEqual(page.items.first(where:{$0.isPhoto})?.photoContour?.kind,.custom)
            return try JournalExport.render(day:PersonalDay.today,page:page,theme:.coffee,images:["user":image])
        }
        let light=try render(.white),dark=try render(.black)
        XCTAssertEqual(light.size,dark.size)
        XCTAssertNotEqual(try XCTUnwrap(light.pngData()),try XCTUnwrap(dark.pngData()))
    }
}
