import XCTest
import UIKit
@testable import Moments

@MainActor
final class JournalPersistenceIntegrationTests: XCTestCase {
    func testConsecutivePreciseDropsMoveAndUndoSurviveReopening() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let owner = UUID().uuidString
        let legacy = root.appendingPathComponent("notebook.json")
        let day = JournalDay.key(.now)
        let source = UUID()
        let starts = [CGPoint(x: 90, y: 110), CGPoint(x: 220, y: 240), CGPoint(x: 100, y: 390)]
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 1

        let (db, _) = try SQLiteNotebookDatabase.open(root: root, legacyURL: legacy, deviceID: owner)
        let expected = try db.withJournalRepository { repo, media in
            var receipts: [JournalDropReceipt] = []
            let colors: [UIColor] = [.red, .blue, .green]
            for (index, point) in starts.enumerated() {
                let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24), format: format)
                    .image { context in
                        colors[index].setFill()
                        context.fill(CGRect(x: 5, y: 5, width: 14, height: 14))
                    }
                let asset = try media.stage(XCTUnwrap(image.pngData()), kind: .sticker)
                let page = try repo.page(day: day)
                let request = JournalQuickDrop(id: UUID(), day: day, media: asset, point: point,
                    expectedRevision: page?.revision ?? 0, sourceSession: source, expectedPageID: page?.id)
                let receipt = try repo.drop(request)
                let element = try XCTUnwrap(receipt.element)
                XCTAssertEqual(CGPoint(x: element.rect.midX, y: element.rect.midY), point)
                XCTAssertEqual(try repo.drop(request), receipt)
                receipts.append(receipt)
            }
            XCTAssertTrue(try repo.undoDrop(receipts[2].operation).undone)
            let page = try XCTUnwrap(repo.page(day: day))
            let first = try XCTUnwrap(page.elements.first)
            try repo.moveSticker(first.id, by: CGSize(width: 10, height: 20), on: page, draftSession: nil)
            return try XCTUnwrap(repo.page(day: day))
        }

        let (reopened, _) = try SQLiteNotebookDatabase.open(root: root, legacyURL: legacy, deviceID: owner)
        try reopened.withJournalRepository { repo, _ in
            let page = try XCTUnwrap(repo.page(day: day))
            XCTAssertEqual(page, expected)
            XCTAssertEqual(page.elements.count, 2)
            XCTAssertEqual(page.elements.map { CGPoint(x: $0.rect.midX, y: $0.rect.midY) },
                           [CGPoint(x: 100, y: 130), starts[1]])
        }
    }

    func testDeleteStickerPreservesOtherLayersAndDraftIsolation() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let legacy = root.appendingPathComponent("notebook.json")
        let owner = UUID().uuidString
        let day = JournalDay.key(.now)
        let (db, _) = try SQLiteNotebookDatabase.open(root: root, legacyURL: legacy, deviceID: owner)
        let expected = try db.withJournalRepository { repo, media in
            let bytes = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24))
                .image { context in
                    UIColor.red.setFill()
                    context.fill(CGRect(x: 0, y: 0, width: 24, height: 24))
                }.pngData())
            let asset = try media.stage(bytes, kind: .sticker)
            var ids: [UUID] = []
            for _ in 0..<2 {
                let request = JournalQuickDrop(id: UUID(), day: day, media: asset,
                    point: nil, expectedRevision: nil, sourceSession: UUID())
                ids.append(try XCTUnwrap(repo.drop(request).element?.id))
            }
            let published = try XCTUnwrap(repo.page(day: day))
            let draft = JournalDraft(session: UUID(), baseRevision: published.revision, page: published)
            try repo.saveDraft(draft)
            XCTAssertThrowsError(try repo.removeSticker(ids[0], on: published, draftSession: nil))
            try repo.removeSticker(ids[0], on: published, draftSession: draft.session)
            XCTAssertEqual(try repo.page(day: day), published)
            XCTAssertEqual(try repo.draft(day: day)?.page.elements.map(\.id), [ids[1]])
            _ = try repo.commitDraft(day: day, session: draft.session, operation: UUID())
            XCTAssertEqual(try repo.stickers(), [asset])
            return try XCTUnwrap(repo.page(day: day))
        }

        let (reopened, _) = try SQLiteNotebookDatabase.open(root: root, legacyURL: legacy, deviceID: owner)
        try reopened.withJournalRepository { repo, _ in
            let page = try XCTUnwrap(repo.page(day: day))
            XCTAssertEqual(page, expected)
            let last = try XCTUnwrap(page.elements.first)
            try repo.removeSticker(last.id, on: page, draftSession: nil)
            XCTAssertNil(try repo.page(day: day))
            XCTAssertFalse(try repo.pages().contains { $0.day == day })
            XCTAssertEqual(try repo.stickers().count, 1)
        }
        XCTAssertEqual(try reopened.pointBalance(), 3)
    }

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
