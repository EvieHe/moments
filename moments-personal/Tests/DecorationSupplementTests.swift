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
}
