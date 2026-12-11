import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class MF20261211MediaAndSlotsTests:XCTestCase {
    private func root()->URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
    }
    private func png(_ color:UIColor,size:CGSize=CGSize(width:240,height:180))throws->Data {
        let format=UIGraphicsImageRendererFormat();format.scale=1
        return try XCTUnwrap(UIGraphicsImageRenderer(size:size,format:format).image {ctx in
            color.setFill();ctx.cgContext.fill(CGRect(origin:.zero,size:size))
        }.pngData())
    }

    func testCameraAspectUsesCenteredCropAndPreservesStaticPixelRatio() throws {
        let original=try png(.brown,size:CGSize(width:300,height:400))
        for mode in JournalCameraAspect.allCases {
            let rect=try XCTUnwrap(mode.window(source:0.75))
            XCTAssertEqual(rect.midX,0.5,accuracy:0.00001)
            XCTAssertEqual(rect.midY,0.5,accuracy:0.00001)
            XCTAssertEqual(0.75*rect.width/rect.height,mode.portraitRatio,accuracy:0.00001)
            let output=try mode.staticData(original)
            let image=try XCTUnwrap(UIImage(data:output))
            XCTAssertEqual(image.size.width/image.size.height,mode.portraitRatio,accuracy:0.005)
        }
        XCTAssertNil(JournalCameraAspect.wide.window(source:.nan))
        XCTAssertEqual(try JournalCameraAspect.standard.staticData(original),original)
    }

    func testFrozenGridCreatesEmptySlotsAndSwapAndMoveAreAtomic() throws {
        let directory=root();defer{try? FileManager.default.removeItem(at:directory)}
        let store=PersonalStore(root:directory),day=PersonalDay.today
        let note=try store.addText("Keep this note",day:day)
        let bytes=try [png(.red),png(.blue)]
        let photos=try store.keepPhotos(bytes,day:day)
        let source=store.displayPage(day)
        let recipe=JournalRecipeGeometry.Settings(kind:.grid,rows:2,columns:2,shape:.square)
        var options=JournalFixedLayout.Options()
        options.recipe=recipe;options.composition = .grid;options.selected=Set(photos.map(\.id))
        store.beginHistory()
        try store.applyLayoutRecipe(options,source:source,day:day)
        let frozen=store.displayPage(day)
        let group=try XCTUnwrap(frozen.frozenLayout)
        XCTAssertEqual(group.members.count,4)
        XCTAssertEqual(frozen.items.filter(\.isEmptyPhotoFrame).count,2)
        XCTAssertEqual(frozen.items.first(where:{$0.id==note.id}),note)
        let first=try XCTUnwrap(frozen.items.first(where:{$0.id==photos[0].id}))
        let empty=try XCTUnwrap(frozen.items.first(where:{$0.isEmptyPhotoFrame}))
        try store.swapLayoutSlots(first.id,empty.id,day:day)
        let swapped=store.displayPage(day)
        XCTAssertEqual(swapped.items.first(where:{$0.id==first.id})?.at,empty.at)
        XCTAssertEqual(swapped.items.first(where:{$0.id==first.id})?.sticker,first.sticker)
        XCTAssertEqual(swapped.frozenLayout,group)
        try store.moveLayoutGroup(day:day,delta:CGSize(width:3,height:4))
        let moved=store.displayPage(day)
        XCTAssertEqual(moved.items.first(where:{$0.id==note.id}),note)
        XCTAssertTrue(moved.fitsPaper)
        XCTAssertEqual(moved.frozenLayout,group)
        XCTAssertEqual(PersonalStore(root:directory).displayPage(day),moved)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),swapped)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),frozen)
        try store.undoEdit();XCTAssertEqual(store.displayPage(day),source)
        for (photo,data) in zip(photos,bytes){XCTAssertEqual(store.bytes(photo.sticker),data)}
    }

    func testLegacyAdaptationDoesNotChangeOriginalMediaAndCanUndo() throws {
        let directory=root();defer{try? FileManager.default.removeItem(at:directory)}
        let store=PersonalStore(root:directory),day=PersonalDay.today
        let bytes=try png(.orange)
        let photo=try XCTUnwrap(store.keepPhotos([bytes],day:day).first)
        try store.applyPageRatio(nil,day:day)
        let legacy=store.displayPage(day)
        XCTAssertNil(legacy.paperRatio)
        store.beginHistory()
        try store.adaptLegacyPaper(day:day)
        XCTAssertEqual(store.displayPage(day).paperRatio,.portrait)
        XCTAssertEqual(store.bytes(photo.sticker),bytes)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),legacy)
    }

    func testTouchGateRetainsPinchLatchUntilNextPhysicalTouch() {
        let gate=InteractionTouchGate()
        gate.begin();XCTAssertFalse(gate.blocked);XCTAssertTrue(gate.active)
        gate.multiple();XCTAssertTrue(gate.blocked)
        gate.end();XCTAssertTrue(gate.blocked);XCTAssertFalse(gate.active)
        gate.begin();XCTAssertFalse(gate.blocked);XCTAssertTrue(gate.active)
    }
}
