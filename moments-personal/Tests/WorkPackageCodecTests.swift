import XCTest
import UIKit
@testable import MomentsPersonal

@MainActor
final class WorkPackageCodecTests: XCTestCase {
    private func fixture() throws -> (Data,WorkAssetDescriptor) {
        let format = UIGraphicsImageRendererFormat(); format.scale=1; format.opaque=false
        let image = UIGraphicsImageRenderer(size:CGSize(width:90,height:70),format:format).image { ctx in
            UIColor.red.setFill(); ctx.cgContext.fillEllipse(in:CGRect(x:5,y:5,width:80,height:60))
        }
        return try WorkPackageCodec.sanitize(XCTUnwrap(image.pngData()))
    }

    func testIncomingPNGRejectsMetadataAndTrailingPayload() throws {
        let (bytes,_)=try fixture()
        XCTAssertTrue(WorkPackageCodec.pixelOnlyPNG(bytes))
        var trailing=bytes;trailing.append(0)
        XCTAssertFalse(WorkPackageCodec.pixelOnlyPNG(trailing))
        XCTAssertThrowsError(try WorkPackageCodec.descriptor(trailing))
        var metadata=bytes
        let range=try XCTUnwrap(metadata.range(of:Data("IDAT".utf8)))
        metadata.replaceSubrange(range,with:Data("tEXt".utf8))
        XCTAssertFalse(WorkPackageCodec.pixelOnlyPNG(metadata))
        XCTAssertThrowsError(try WorkPackageCodec.descriptor(metadata))
    }

    func testEncoderAncillaryCleanupDoesNotRelaxIncomingValidation() throws {
        let (original,asset)=try fixture()
        var extra=Data([0,0,0,0])
        extra.append(Data("iDOT".utf8))
        extra.append(Data([0,0,0,0]))
        // The encoder cleanup discards this ancillary chunk in its entirety,
        // leaving every original pixel/color chunk and CRC unchanged.
        var encoded=original
        encoded.insert(contentsOf:extra,at:33)
        XCTAssertFalse(WorkPackageCodec.pixelOnlyPNG(encoded))
        XCTAssertThrowsError(try WorkPackageCodec.descriptor(encoded))
        let clean=try WorkPackageCodec.canonicalEncodedPNG(encoded)
        XCTAssertEqual(clean,original)
        XCTAssertEqual(try WorkPackageCodec.descriptor(clean),asset)
        extra.replaceSubrange(4..<8,with:Data("IDOT".utf8))
        var critical=original;critical.insert(contentsOf:extra,at:33)
        XCTAssertThrowsError(try WorkPackageCodec.canonicalEncodedPNG(critical))
    }

    func testSelectiveRoundTripAndStagingIsolation() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        let (bytes,asset) = try fixture()
        try bytes.write(to:directory.appendingPathComponent(asset.digest))
        let manifest = WorkPackageManifest(stickers:[WorkStickerRecord(asset:asset.digest,name:"Bag")],assets:[asset])
        let file = directory.appendingPathComponent("Bag.momentsstickers")
        try WorkPackageCodec.write(manifest,mediaDirectory:directory,to:file)
        let staged = try WorkPackageCodec.read(file,stagingRoot:directory)
        XCTAssertEqual(staged.manifest,manifest)
        XCTAssertNotEqual(staged.directory,directory)
        XCTAssertEqual(try Data(contentsOf:staged.directory.appendingPathComponent(asset.digest)),bytes)
        staged.discard()
        XCTAssertFalse(FileManager.default.fileExists(atPath:staged.directory.path))
        XCTAssertEqual(try Data(contentsOf:directory.appendingPathComponent(asset.digest)),bytes)
    }

    func testRejectUnreferencedAssetsUnknownVersionAndCorruptedPayload() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:directory) }
        let (bytes,asset) = try fixture()
        try bytes.write(to:directory.appendingPathComponent(asset.digest))
        let manifest = WorkPackageManifest(stickers:[WorkStickerRecord(asset:asset.digest)],assets:[asset])
        var invalid = manifest; invalid.version=99
        XCTAssertThrowsError(try WorkPackageCodec.validate(invalid))
        invalid=manifest; invalid.assets=[]
        XCTAssertThrowsError(try WorkPackageCodec.validate(invalid))
        invalid=manifest; invalid.assets.append(asset)
        XCTAssertThrowsError(try WorkPackageCodec.validate(invalid))
        invalid=manifest; invalid.stickers[0].appearance.gap = -1
        XCTAssertThrowsError(try WorkPackageCodec.validate(invalid))
        let file=directory.appendingPathComponent("Bag.momentsstickers")
        try WorkPackageCodec.write(manifest,mediaDirectory:directory,to:file)
        let original=try Data(contentsOf:file)
        var corrupted=original; corrupted[corrupted.count-1] ^= 1
        try corrupted.write(to:file)
        XCTAssertThrowsError(try WorkPackageCodec.read(file,stagingRoot:directory))
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath:directory.path).contains { $0.hasPrefix("MomentsWork-") })
        var trailing=original; trailing.append(1); try trailing.write(to:file)
        XCTAssertThrowsError(try WorkPackageCodec.read(file,stagingRoot:directory))
        try original.dropLast().write(to:file)
        XCTAssertThrowsError(try WorkPackageCodec.read(file,stagingRoot:directory))
    }

    func testSelectedPageReferencesAndStyleAreValidated() throws {
        let (_,asset)=try fixture()
        var page=PersonalPage()
        var layer=PersonalLayer(sticker:asset.digest,at:.center)
        layer.outlinePattern = .dot
        layer.outlineGap=2
        layer.customEdge=JournalRGB(r:0.6,g:0.7,b:0.8)
        page.items=[layer]; page.representative=layer.id
        var manifest=WorkPackageManifest(pages:[WorkPageRecord(title:"One page",page:page)],assets:[asset])
        XCTAssertNoThrow(try WorkPackageCodec.validate(manifest))
        manifest.pages[0].page.items[0].sourcePhoto=String(repeating:"a",count:64)
        XCTAssertThrowsError(try WorkPackageCodec.validate(manifest))
        manifest.pages[0].page.items[0].sourcePhoto=nil
        manifest.pages[0].page.representative=UUID()
        XCTAssertThrowsError(try WorkPackageCodec.validate(manifest))
    }
}
