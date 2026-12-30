import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class WorkExchangeStoreTests: XCTestCase {
    private func png(_ color:UIColor) throws -> Data {
        let f=UIGraphicsImageRendererFormat(); f.scale=1; f.opaque=false
        return try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:64,height:64),format:f).image { c in
            color.setFill(); c.cgContext.fillEllipse(in:CGRect(x:4,y:4,width:56,height:56))
        }.pngData())
    }

    func testWorkPackagePreviewIsDownsampledBeforeUIRendering() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        let source=UIGraphicsImageRenderer(size:CGSize(width:1200,height:800),format:format).image {context in
            UIColor.systemIndigo.setFill();context.cgContext.fill(CGRect(x:0,y:0,width:1200,height:800))
        }
        let data=try XCTUnwrap(source.pngData()),url=root.appendingPathComponent("source.png")
        try data.write(to:url,options:.atomic)
        let preview=try WorkPackageCodec.previewPNG(at:url,maximumPixelSize:128)
        let decoded=try XCTUnwrap(UIImage(data:preview)?.cgImage)
        XCTAssertEqual(decoded.width,128)
        XCTAssertEqual(decoded.height,85,"Downsampling must preserve the original 3:2 aspect ratio")
        XCTAssertEqual(Double(decoded.width)/Double(decoded.height),1.50588,accuracy:0.01)
        XCTAssertLessThan(preview.count,1_000_000,"A 128px preview must remain a bounded transfer")
    }

    func testWorkPreviewRejectsSymbolicLinksAndOversizedDimensions() throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        let context=try XCTUnwrap(CGContext(data:nil,width:8193,height:1,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        let wide=try JournalSubjectLiftService.encodePNG(try XCTUnwrap(context.makeImage()))
        let wideURL=root.appendingPathComponent("wide.png")
        try wide.write(to:wideURL,options:.atomic)
        XCTAssertThrowsError(try WorkPackageCodec.previewPNG(at:wideURL))
        let normal=try png(.purple),normalURL=root.appendingPathComponent("normal.png")
        try normal.write(to:normalURL,options:.atomic)
        let link=root.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at:link,withDestinationURL:normalURL)
        XCTAssertThrowsError(try WorkPackageCodec.previewPNG(at:link))
    }

    func testLibraryOnlyCollectAndAssignPreserveEveryJournalPage() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let store=PersonalStore(root:root)
        let day=PersonalDay.today
        _=try store.place(png(.green),original:nil,day:day,at:.center)
        let page=store.page(day)
        let collection=try store.createCollection(name:"Travel")
        let bitmap=try XCTUnwrap(UIImage(data:png(.red))?.cgImage)
        let key=try await store.collectSticker(bitmap:bitmap,original:png(.blue),key:nil,day:day,collection:collection)
        XCTAssertEqual(store.page(day),page)
        XCTAssertNotNil(store.notebook.stickers[key]?.sourcePhoto)
        XCTAssertEqual(store.notebook.stickers[key]?.collectionID,collection)
        let duplicate=try await store.collectSticker(bitmap:nil,original:nil,key:key,day:day,collection:nil)
        XCTAssertEqual(duplicate,key)
        XCTAssertEqual(store.notebook.stickers[key]?.collectionID,collection)
        let restarted=PersonalStore(root:root)
        XCTAssertEqual(restarted.page(day),page)
        XCTAssertEqual(restarted.notebook.stickers[key]?.collectionID,collection)
        XCTAssertNotNil(restarted.bytes(key))
    }

    func testSelectiveExportAndAtomicAdditiveImportSurviveRestart() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let sender=PersonalStore(root:root.appendingPathComponent("Sender"))
        let recipientRoot=root.appendingPathComponent("Receiver")
        let receiver=PersonalStore(root:recipientRoot)
        let day=PersonalDay.today
        let placed=try sender.place(png(.red),original:png(.blue),day:day,at:.center)
        _=try sender.place(png(.green),original:nil,day:"2024-01-01",at:.center)
        let existing=try receiver.place(png(.purple),original:nil,day:day,at:.center)
        let before=receiver.page(day)
        var style=WorkStickerAppearance(); style.pattern = .dash; style.gap=2
        let selection=try sender.workSelection(stickerIDs:[placed.layer.sticker],pageKeys:[day],
            appearances:[placed.layer.sticker:style])
        XCTAssertEqual(selection.manifest.requiredAssets,[placed.layer.sticker])
        XCTAssertNil(selection.manifest.stickers[0].sourcePhoto)
        XCTAssertNil(selection.manifest.pages[0].page.items[0].sourcePhoto)
        let file=try WorkPackageBuilder.build(selection,in:root)
        let staged=try WorkPackageCodec.read(file,stagingRoot:root)
        defer { staged.discard() }
        let result=try await receiver.receiveWorkAsync(staged,destination:WorkDestination())
        XCTAssertEqual(result.stickers,1); XCTAssertEqual(result.pages,1)
        XCTAssertEqual(receiver.page(day),before)
        XCTAssertNotNil(receiver.bytes(existing.layer.sticker))
        let book=try XCTUnwrap(receiver.books.first)
        let key=try XCTUnwrap(receiver.pageKeys(.custom(book.id)).first)
        let imported=try XCTUnwrap(receiver.page(key).items.first)
        XCTAssertNotEqual(imported.id,placed.layer.id)
        XCTAssertEqual(imported.at,placed.layer.at)
        let asset=try XCTUnwrap(staged.manifest.stickers.first?.asset)
        XCTAssertEqual(receiver.notebook.stickers[asset]?.receivedAppearance,style)
        let reopened=PersonalStore(root:recipientRoot)
        XCTAssertEqual(reopened.page(day),before)
        XCTAssertEqual(reopened.page(key),receiver.page(key))
        let duplicate=try await reopened.receiveWorkAsync(staged,destination:WorkDestination())
        XCTAssertTrue(duplicate.alreadyReceived)
        XCTAssertEqual(reopened.books.count,1)
        let reused=try reopened.reuse(asset,day:day,at:.center)
        XCTAssertEqual(reused.layer.outlinePattern,.dash)
        XCTAssertEqual(reused.layer.outlineGap,2)
    }

    func testTamperedStageAndInvalidDestinationNeverChangeExistingNotebook() async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        let sender=PersonalStore(root:root.appendingPathComponent("Sender"))
        let receiver=PersonalStore(root:root.appendingPathComponent("Receiver"))
        let placed=try sender.place(png(.red),original:nil,day:PersonalDay.today,at:.center)
        let file=try WorkPackageBuilder.build(sender.workSelection(stickerIDs:[placed.layer.sticker]),in:root)
        let staged=try WorkPackageCodec.read(file,stagingRoot:root)
        defer { staged.discard() }
        let before=receiver.notebook
        do {
            _=try await receiver.receiveWorkAsync(staged,destination:WorkDestination(collectionID:UUID()))
            XCTFail("An unknown destination collection must be rejected")
        } catch {}
        XCTAssertEqual(receiver.notebook,before)
        let key=try XCTUnwrap(staged.manifest.assets.first?.digest)
        try Data([1,2,3]).write(to:staged.directory.appendingPathComponent(key))
        do {
            _=try await receiver.receiveWorkAsync(staged,destination:WorkDestination())
            XCTFail("Tampered staged bytes must be rejected before commit")
        } catch {}
        XCTAssertEqual(receiver.notebook,before)
        XCTAssertNil(receiver.bytes(key))
    }
}
