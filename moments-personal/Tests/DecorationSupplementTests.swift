import XCTest
import UIKit
import SwiftUI
@testable import MomentsPersonal

@MainActor
final class DecorationSupplementTests:XCTestCase {
    func testSupplementalCatalogAndBundledImages() throws {
        let assets=VectorKitBundle.supplementalAssets
        XCTAssertFalse(assets.isEmpty,"Missing approved decoration catalog")
        XCTAssertEqual(VectorKitBundle.bundledCatalog?.assets.count,187)
        XCTAssertEqual(Set(assets.map(\.id)).count,assets.count)
        for asset in assets {
            try autoreleasepool {
                let image=try XCTUnwrap(UIImage(named:asset.xcodeAssetName),asset.id)
                XCTAssertGreaterThan(image.size.width,0,asset.id)
                XCTAssertGreaterThan(image.size.height,0,asset.id)
                XCTAssertEqual(Double(image.size.width/image.size.height),asset.aspectRatio,accuracy:0.005,asset.id)
                var value=VectorKitBundle.decoration(asset)
                XCTAssertTrue(VectorKitBundle.valid(value),asset.id)
                if value.canTintKit { value.kitTint=JournalRGB(r:0.2,g:0.4,b:0.6);XCTAssertTrue(VectorKitBundle.valid(value),asset.id) }
                else { var invalid=value;invalid.kitTint=JournalRGB(r:0.2,g:0.4,b:0.6);XCTAssertFalse(VectorKitBundle.valid(invalid),asset.id) }
                XCTAssertEqual(try JSONDecoder().decode(JournalDecoration.self,from:JSONEncoder().encode(value)),value)
            }
        }
    }
    func testCuratedCatalogHidesLegacyWithoutBreakingExistingArtwork() throws {
        let available=VectorKitBundle.availableAssets
        XCTAssertFalse(available.isEmpty)
        XCTAssertEqual(Set(available.filter{!VectorKitBundle.isNativeComponent($0)}.map(\.id)),Set(VectorKitBundle.supplementalAssets.map(\.id)))
        let original=try XCTUnwrap(VectorKitBundle.bundledCatalog?.assets.first(where:VectorKitBundle.isVectorArtwork))
        XCTAssertFalse(available.contains{$0.id==original.id})
        XCTAssertNotNil(VectorKitBundle.asset(original.id))
        XCTAssertTrue(VectorKitBundle.valid(VectorKitBundle.decoration(original)))
    }
    func testSupplementalInsertionAndColdReopen() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day="2026-12-12"
        let asset=try XCTUnwrap(VectorKitBundle.asset("ds2-ins-headphones"))
        let value=VectorKitBundle.decoration(asset,day:day)
        let layer=try store.addDecoration(value,day:day)
        XCTAssertTrue(layer.requiresEditorReader)
        XCTAssertTrue(layer.isDecoration)
        XCTAssertEqual(store.page(day).items.last?.id,layer.id)
        let reopened=PersonalStore(root:root)
        XCTAssertEqual(reopened.page(day).items.last?.decoration,value)
        XCTAssertEqual(reopened.page(day).items.last?.id,layer.id)
    }
    func testInvalidSupplementalAssetCannotBeAdded() throws {
        XCTAssertFalse(JournalDecoration.isSupplementalArtworkID("ds2-ink-../bad"))
        var unknown=JournalDecoration(kind:.kitVector)
        unknown.kitAssetID="ds2-ink-not-in-catalog"
        XCTAssertFalse(VectorKitBundle.valid(unknown))
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root)
        let day="2026-12-12",before=store.page(day)
        XCTAssertThrowsError(try store.addDecoration(unknown,day:day))
        XCTAssertEqual(store.page(day),before)
    }

    func testSupplementalMixedBatchOpacityBackupAndExport() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let destination=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        try FileManager.default.createDirectory(at:destination,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root);try? FileManager.default.removeItem(at:destination)}
        let store=PersonalStore(root:root),day="2026-12-12"
        let ink=try XCTUnwrap(VectorKitBundle.asset("ds2-ink-cat"))
        let color=try XCTUnwrap(VectorKitBundle.asset("ds2-jelly-heart"))
        var first=try store.addDecoration(VectorKitBundle.decoration(ink,day:day),day:day)
        first.decoration?.kitTint=JournalRGB(r:0.15,g:0.4,b:0.7)
        try store.update(first,day:day)
        let second=try store.addDecoration(VectorKitBundle.decoration(color,day:day),day:day)
        var locked=try store.addDecoration(.preset(.star,date:day),day:day)
        locked.locked=true;try store.update(locked,day:day)
        store.beginHistory()
        let before=store.displayPage(day)
        var draft=PageStyleDraft(source:before,selected:[first.id,second.id,locked.id])
        XCTAssertEqual(Set(draft.targets(.decor).map(\.id)),Set([first.id,second.id]))
        draft.editProperty(.decorOpacity){$0.objectOpacity=0.55}
        XCTAssertEqual(draft.page.items.first(where:{$0.id==locked.id}),locked)
        try store.applyPageStyle(draft,day:day)
        let after=store.page(day)
        XCTAssertEqual(after.items.map(\.id),before.items.map(\.id))
        XCTAssertEqual(after.items.first(where:{$0.id==first.id})?.displayOpacity,0.55)
        XCTAssertEqual(after.items.first(where:{$0.id==second.id})?.displayOpacity,0.55)
        XCTAssertEqual(after.items.first(where:{$0.id==first.id})?.decoration?.kitTint,first.decoration?.kitTint)
        XCTAssertNil(after.items.first(where:{$0.id==second.id})?.decoration?.kitTint)
        XCTAssertTrue(PersonalStore.referencedKeys(store.notebook).isEmpty)
        XCTAssertEqual(PersonalStore(root:root).page(day),after)
        let restored=PersonalStore(root:destination)
        try restored.restore(store.backup())
        XCTAssertEqual(restored.page(day),after)
        let rendered=try JournalExport.render(day:day,page:after,theme:.coffee,images:[:],trimmedImages:[:])
        XCTAssertGreaterThan(rendered.cgImage?.width ?? 0,0)
        try store.undoEdit()
        XCTAssertEqual(store.page(day),before)
    }

    func testExplicitDecorSubsetKeepsOriginalArtworkAndLocks() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer {try? FileManager.default.removeItem(at:root)}
        let store=PersonalStore(root:root),day="2026-12-12"
        let ink=try XCTUnwrap(VectorKitBundle.asset("ds2-ink-cat"))
        let glass=try XCTUnwrap(VectorKitBundle.asset("ds2-jelly-heart"))
        let a=try store.addDecoration(VectorKitBundle.decoration(ink),day:day)
        let b=try store.addDecoration(VectorKitBundle.decoration(glass),day:day)
        var locked=try store.addDecoration(VectorKitBundle.decoration(ink),day:day)
        locked.locked=true;try store.update(locked,day:day)
        let before=store.displayPage(day)
        store.beginHistory()
        var draft=PageStyleDraft(source:before,selected:[a.id,b.id,locked.id])
        let red=JournalRGB(r:0.8,g:0.1,b:0.1)
        XCTAssertEqual(draft.decorTargets(.tint).map(\.id),[a.id])
        draft.editDecor(.tint,allowSubset:false){$0.kitTint=red}
        XCTAssertEqual(draft.page,before)
        draft.editDecor(.tint,allowSubset:true){$0.kitTint=red}
        XCTAssertEqual(draft.page.items.first(where:{$0.id==b.id}),b)
        XCTAssertEqual(draft.page.items.first(where:{$0.id==locked.id}),locked)
        XCTAssertEqual(draft.page.items.first(where:{$0.id==a.id})?.decoration?.kitTint,red)
        try store.applyPageStyle(draft,day:day)
        try store.undoEdit()
        XCTAssertEqual(store.displayPage(day),before)
    }

    func testSupplementalManifestRejectsDuplicatesAndInvalidCategory() throws {
        let url=try XCTUnwrap(Bundle.main.url(forResource:"decoration-supplement",withExtension:"json"))
        let object=try XCTUnwrap(JSONSerialization.jsonObject(with:Data(contentsOf:url)) as? [String:Any])
        let rows=try XCTUnwrap(object["assets"] as? [[String:Any]])
        let row=try XCTUnwrap(rows.first)
        var bad=object;bad["assets"]=[row,row]
        XCTAssertThrowsError(try VectorKitBundle.supplementalCatalog(JSONSerialization.data(withJSONObject:bad)))
        var mismatch=row;mismatch["category"]="invalid";bad["assets"]=[mismatch]
        XCTAssertThrowsError(try VectorKitBundle.supplementalCatalog(JSONSerialization.data(withJSONObject:bad)))
    }
}
