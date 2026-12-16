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
        let empty=try mixed.apply(to:PersonalPage())
        let cutout=PersonalLayer(sticker:"user",at:.center,kind:.sticker)
        XCTAssertEqual(empty.compatibleTrayItems([pinned,cutout],target:plan[0]).map(\.id),[cutout.id])
        let batch=try empty.studioBatch([cutout,pinned],fillTemplate:true)
        XCTAssertEqual(batch.first?.studioSlotIndex,plan[0])
        XCTAssertEqual(batch.last?.studioSlotIndex,plan[1])
        XCTAssertEqual(empty.compatibleVacancies(target:nil,sticker:false).count,4)
        XCTAssertEqual(empty.compatibleVacancies(target:nil,sticker:true).count,1)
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

extension NoelTemplateTests {
    @MainActor func testMixedPageReopenReplacementShelfAndUndo() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let format=UIGraphicsImageRendererFormat()
        format.scale=1;format.opaque=false
        let size=CGSize(width:200,height:200)
        func png(_ bounds:CGRect,_ color:UIColor)->Data {
            UIGraphicsImageRenderer(size:size,format:format).pngData { context in
                color.setFill();context.fill(bounds)
            }
        }
        let original=png(CGRect(origin:.zero,size:size),.blue)
        let tall=png(CGRect(x:70,y:12,width:40,height:160),.red)
        let wide=png(CGRect(x:10,y:40,width:160,height:40),.green)
        let store=PersonalStore(root:root)
        let first=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:tall))
        let second=JournalLayoutPreparedMedia.sticker(.still(original:original,cutout:wide))
        let r=try recipe("noel-22")
        let pageID=try store.createImportedPage([PickedPaperBackground(still:original,movie:nil)],
            in:.diary,automatic:false,template:r,extracted:[first,second],mediaOrder:[1,0,2]).key
        let before=store.displayPage(pageID)
        XCTAssertEqual(before.offPaperMedia.count,1)
        let target=try XCTUnwrap(before.items.first(where:{$0.isSticker}))
        XCTAssertEqual(try XCTUnwrap(target.stickerAspect),0.25,accuracy:0.001)
        XCTAssertEqual(target.decorationMotion?.studioLoop,.swing)
        let photo=try XCTUnwrap(before.items.first(where:{$0.isPhoto}))
        let slot=try XCTUnwrap(photo.studioSlotIndex)
        XCTAssertThrowsError(try store.studioMovedMediaProposal(before,id:target.id,to:slot))
        XCTAssertEqual(store.displayPage(pageID),before)
        store.beginHistory()
        try store.replaceWithReviewedSticker(second,target:target,day:pageID,expected:before)
        let replaced=store.displayPage(pageID)
        let layer=try XCTUnwrap(replaced.items.first(where:{$0.id==target.id}))
        XCTAssertEqual(layer.at,target.at)
        XCTAssertEqual(layer.decorationMotion,target.decorationMotion)
        XCTAssertEqual(try XCTUnwrap(layer.stickerAspect),4,accuracy:0.001)
        XCTAssertEqual(PersonalStore(root:root).displayPage(pageID),replaced)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(pageID),before)
        try store.redoEdit()
        XCTAssertEqual(store.displayPage(pageID),replaced)
        let more=try store.studioProposal(recipe("noel-04"),source:replaced)
        XCTAssertEqual(more.items.filter(\.isSticker).count,2)
        XCTAssertTrue(more.offPaperMedia.isEmpty)
    }

    @MainActor func testSwapPreservesUserLayerOrderAndMovesOnlyCustomGrade() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let r=try recipe("noel-02")
        var source=PersonalPage()
        source.items=["one","two"].map{PersonalLayer(sticker:$0,at:.center,kind:.photo)}
        var page=try r.apply(to:source)
        let first=try XCTUnwrap(page.items.firstIndex(where:{$0.studioSlotIndex==0}))
        let second=try XCTUnwrap(page.items.firstIndex(where:{$0.studioSlotIndex==1}))
        let custom=ArtStudioColorGrade(brightness:22)
        page.items[second].photoGrade=custom
        let ornaments=page.items.indices.filter{page.items[$0].studioOrnament==true}
        page.items.swapAt(try XCTUnwrap(ornaments.first),try XCTUnwrap(ornaments.last))
        let next=try store.studioMovedMediaProposal(page,id:page.items[first].id,to:1)
        XCTAssertEqual(next.items[first].photoGrade,custom)
        XCTAssertEqual(next.items[second].photoGrade,r.slots[1].grade)
        XCTAssertEqual(next.items[first].studioPhotoShade,r.slots[0].photoShade)
        XCTAssertEqual(next.items.filter{!$0.hasMedia},page.items.filter{!$0.hasMedia})
    }
}
