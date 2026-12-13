import XCTest
import UIKit
@testable import MomentsPersonal

final class JournalImportExperienceTests:XCTestCase {
    func testProgressIsBoundedAcrossEmptyCompleteAndRetriedBatches() {
        XCTAssertEqual(JournalImportProgress(total:0,completed:0).fraction,0)
        XCTAssertEqual(JournalImportProgress(total:12,completed:3).fraction,0.25)
        XCTAssertEqual(JournalImportProgress(total:12,completed:12).fraction,1)
        XCTAssertEqual(JournalImportProgress(total:12,completed:14).fraction,1)
        XCTAssertEqual(JournalImportProgress(total:12,completed:-1).fraction,0)
    }

    @MainActor
    func testLargeCapturedImagePreviewIsBoundedAndPreservesOriginal() throws {
        let format=UIGraphicsImageRendererFormat()
        format.scale=1
        let data=try XCTUnwrap(UIGraphicsImageRenderer(size:CGSize(width:4096,height:3072),format:format).image {context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x:0,y:0,width:4096,height:3072))
        }.jpegData(compressionQuality:0.85))
        let before=PersonalStore.digest(data)
        let thumbnail=try XCTUnwrap(JournalImportPreview.thumbnail(data))
        XCTAssertLessThanOrEqual(max(thumbnail.width,thumbnail.height),160)
        XCTAssertEqual(Double(thumbnail.width)/Double(thumbnail.height),4.0/3.0,accuracy:0.02)
        XCTAssertEqual(PersonalStore.digest(data),before)
        XCTAssertNil(JournalImportPreview.thumbnail(Data([0,1,2,3])))
    }
}
