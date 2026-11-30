import XCTest
import UIKit
@testable import Moments

@MainActor
final class JournalPersistenceIntegrationTests: XCTestCase {
    func testActualMediaAndWishAdapter() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let owner = UUID().uuidString
        let (db, _) = try SQLiteNotebookDatabase.open(root: root,
            legacyURL: root.appendingPathComponent("notebook.json"), deviceID: owner)
        let wish = MomentWish(ownerID: owner, title: "去喝咖啡")
        try db.saveWish(wish)
        let day = JournalDay.key(.now)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false; format.scale = 1
        let bytes = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24), format: format)
            .image { ctx in UIColor.red.setFill(); ctx.fill(CGRect(x: 5, y: 5, width: 14, height: 14)) }.pngData())
        try db.withJournalRepository { repo, media in
            let asset = try media.stage(bytes, kind: .sticker)
            XCTAssertEqual(try media.stage(bytes, kind: .sticker), asset)
            XCTAssertThrowsError(try media.stage(bytes, kind: .photo))
            let request = JournalQuickDrop(id: UUID(), day: day, media: asset,
                point: nil, expectedRevision: nil, sourceSession: UUID())
            let receipt = try repo.drop(request)
            XCTAssertEqual(try repo.drop(request), receipt)
            XCTAssertEqual(try db.pointBalance(), 3)
            var page = try XCTUnwrap(repo.page(day: day))
            let originalID = page.id
            page.elements.append(JournalElement(id: UUID(), kind: .text, mediaKey: nil,
                text: "一起喝咖啡", rect: CGRect(x: 16, y: 260, width: 200, height: 60)))
            let draft = JournalDraft(session: UUID(), baseRevision: page.revision, page: page, wishID: wish.id)
            try repo.saveDraft(draft)
            XCTAssertFalse(try XCTUnwrap(db.loadWishes(owner: owner).first).completed)
            _ = try repo.commitDraft(day: day, session: draft.session, operation: UUID())
            XCTAssertEqual(try XCTUnwrap(db.loadWishes(owner: owner).first).fulfilledJournalPageID, originalID)
            XCTAssertEqual(try db.pointBalance(), 3)
            XCTAssertTrue(try db.loadSnapshot().entries.isEmpty)
            try media.verify(asset)
        }
    }
}
