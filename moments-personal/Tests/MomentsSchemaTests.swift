import XCTest
@testable import MomentsPersonal

final class MomentsSchemaTests:XCTestCase {
    func testElementMaskRequiresNewReaderAcrossAllFormats() {
        XCTAssertEqual(MomentsSchema.backupVersion(capture:true,composition:false,v31:false,editor:true,elementMask:true),10)
        XCTAssertEqual(MomentsSchema.archiveVersion(capture:true,composition:false,v31:false,editor:true,offPaper:true,elementMask:true),11)
        XCTAssertEqual(MomentsSchema.workVersion(extendedPage:true,editor:true,elementMask:true),5)
        for version in 0...12 {
            XCTAssertEqual(MomentsSchema.acceptsBackup(version,capture:true,composition:false,editor:true,elementMask:true),version==10)
            XCTAssertEqual(MomentsSchema.acceptsArchive(version,capture:true,composition:false,editor:true,elementMask:true),version==11)
            XCTAssertEqual(MomentsSchema.acceptsWork(version,minimumReader:version,extendedPage:true,editor:true,elementMask:true),version==5)
        }
        XCTAssertFalse(MomentsSchema.acceptsBackup(10,capture:true,composition:false,editor:true))
        XCTAssertFalse(MomentsSchema.acceptsArchive(11,capture:true,composition:false,editor:true))
        XCTAssertFalse(MomentsSchema.acceptsWork(5,minimumReader:5,extendedPage:true,editor:true))
    }

    func testPaperBackgroundVersionGates() {
        XCTAssertEqual(MomentsSchema.backupVersion(capture:true,composition:false,v31:false,paperBackground:true),7)
        XCTAssertEqual(MomentsSchema.archiveVersion(capture:true,composition:false,v31:false,paperBackground:true),8)
        XCTAssertFalse(MomentsSchema.acceptsBackup(6,capture:true,composition:false,paperBackground:true))
        XCTAssertTrue(MomentsSchema.acceptsBackup(7,capture:true,composition:false,paperBackground:true))
        XCTAssertFalse(MomentsSchema.acceptsArchive(7,capture:true,composition:false,paperBackground:true))
        XCTAssertTrue(MomentsSchema.acceptsArchive(8,capture:true,composition:false,paperBackground:true))
        XCTAssertEqual(MomentsSchema.workVersion(extendedPage:true,paperBackground:true),3)
        XCTAssertTrue(MomentsSchema.acceptsWork(3,minimumReader:3,extendedPage:true,paperBackground:true))
        XCTAssertFalse(MomentsSchema.acceptsWork(2,minimumReader:2,extendedPage:true,paperBackground:true))
    }
    func testCombinedVersionMatrix() {
        for capture in [false,true] {for composition in [false,true] {for v31 in [false,true] {for art in [false,true] {
            let backup=art ? 6 : composition ? 5 : capture ? 4 : v31 ? 3 : 2
            let archive=art ? 7 : composition ? 6 : capture ? 5 : v31 ? 4 : 3
            XCTAssertEqual(MomentsSchema.backupVersion(capture:capture,composition:composition,v31:v31,art:art),backup)
            XCTAssertEqual(MomentsSchema.archiveVersion(capture:capture,composition:composition,v31:v31,art:art),archive)
            for version in 0...8 {
                XCTAssertEqual(MomentsSchema.acceptsBackup(version,capture:capture,composition:composition,art:art),
                    ((art ? 6 : composition ? 5 : capture ? 4 : 1)...6).contains(version))
                XCTAssertEqual(MomentsSchema.acceptsArchive(version,capture:capture,composition:composition,art:art),
                    ((art ? 7 : composition ? 6 : capture ? 5 : 3)...7).contains(version))
            }
        }}}}
        XCTAssertFalse(MomentsSchema.acceptsWork(1,minimumReader:1,extendedPage:true))
        XCTAssertTrue(MomentsSchema.acceptsWork(2,minimumReader:2,extendedPage:true))
        XCTAssertFalse(MomentsSchema.acceptsWork(2,minimumReader:1,extendedPage:true))
    }
}
