import XCTest
@testable import MomentsPersonal

final class MomentsSchemaTests:XCTestCase {
    func testCombinedVersionMatrix() {
        for capture in [false,true] {for composition in [false,true] {for v31 in [false,true] {
            let backup=composition ? 5 : capture ? 4 : v31 ? 3 : 2
            let archive=composition ? 6 : capture ? 5 : v31 ? 4 : 3
            XCTAssertEqual(MomentsSchema.backupVersion(capture:capture,composition:composition,v31:v31),backup)
            XCTAssertEqual(MomentsSchema.archiveVersion(capture:capture,composition:composition,v31:v31),archive)
            for version in 0...7 {
                XCTAssertEqual(MomentsSchema.acceptsBackup(version,capture:capture,composition:composition),
                    ((composition ? 5 : capture ? 4 : 1)...5).contains(version))
                XCTAssertEqual(MomentsSchema.acceptsArchive(version,capture:capture,composition:composition),
                    ((composition ? 6 : capture ? 5 : 3)...6).contains(version))
            }
        }}}
        XCTAssertFalse(MomentsSchema.acceptsWork(1,minimumReader:1,extendedPage:true))
        XCTAssertTrue(MomentsSchema.acceptsWork(2,minimumReader:2,extendedPage:true))
        XCTAssertFalse(MomentsSchema.acceptsWork(2,minimumReader:1,extendedPage:true))
    }
}
