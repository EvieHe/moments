import XCTest
import UIKit
@testable import Moments

@MainActor
final class JournalLegacyMigrationTests: XCTestCase {
    func testStagingPreservesSourceAndIsIdempotent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let owner = UUID().uuidString, peer = UUID().uuidString
        let (db, _) = try SQLiteNotebookDatabase.open(root: root,
            legacyURL: root.appendingPathComponent("notebook.json"), deviceID: owner)
        let now = Date()
        let date = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        let day = Calendar.current.notebookDayKey(date)
        let name = UUID().uuidString + ".jpg", missing = UUID().uuidString + ".jpg"
        let bytes = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 20, height: 30))
            .image { ctx in UIColor.red.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 20, height: 30)) }
            .jpegData(compressionQuality: 0.9))
        let photoURL = root.appendingPathComponent("Photos").appendingPathComponent(name)
        try bytes.write(to: photoURL)
        let first = MemoryEntry(id: UUID(), text: "第一条", date: date, mood: .calm,
            photos: [name, missing], createdAt: date, updatedAt: date, authorDeviceID: owner, revision: 1)
        let second = MemoryEntry(id: UUID(), text: "第二条", date: date, mood: .happy,
            photos: [], createdAt: date.addingTimeInterval(60), updatedAt: date, authorDeviceID: owner, revision: 2)
        let remote = MemoryEntry(id: UUID(), text: "对方的记录", date: date, mood: nil,
            photos: [], createdAt: date, updatedAt: date, authorDeviceID: peer, revision: 3)
        var snapshot = NotebookSnapshot()
        snapshot.entries = [first, second, remote]; snapshot.counter = 3
        try db.save(snapshot)
        try db.withJournalRepository { repository, media in
            let migration = JournalLegacyMigration(repository: repository, media: media,
                photosRoot: root.appendingPathComponent("Photos"), localOwner: owner)
            let staged = try migration.stageAll(now: now)
            XCTAssertEqual(staged.count, 2)
            XCTAssertEqual(try migration.stageAll(now: now), staged)
            let receipt = try XCTUnwrap(staged.first { $0.owner == owner })
            XCTAssertEqual(try migration.stage(day: day, author: owner), receipt)
            let page = try XCTUnwrap(repository.page(day: day))
            XCTAssertEqual(page.id, receipt.pageID)
            XCTAssertEqual(page.elements.map(\.kind), [.text, .photo, .text, .text])
            XCTAssertEqual(page.mood, "happy")
            XCTAssertEqual(receipt.links.first?.missingPhotoPositions, [1])
            XCTAssertEqual(try repository.stagedLegacySource(day: day, author: owner).count, 2)
            let received = try migration.stage(day: day, author: peer)
            XCTAssertNil(received.pageID)
            XCTAssertNotNil(received.readOnlyReason)
            XCTAssertEqual(try db.pointBalance(), 0)
            XCTAssertEqual(try db.loadSnapshot().entries.count, 3)
            XCTAssertEqual(try Data(contentsOf: photoURL), bytes)
            snapshot.entries[0].text = "旧版仍在编辑"
            snapshot.entries[0].revision = 4
            try db.save(snapshot)
            XCTAssertThrowsError(try migration.stageAll(now: now))
            XCTAssertEqual(try repository.page(day: day), page)
        }
    }
}
