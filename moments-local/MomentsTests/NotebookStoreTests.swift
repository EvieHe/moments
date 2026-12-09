import XCTest
import UIKit
@testable import Moments

@MainActor
final class NotebookStoreTests: XCTestCase {
    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    private func jpeg() throws -> Data {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 12))
        return try XCTUnwrap(renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 12, height: 12))
        }.jpegData(compressionQuality: 0.8))
    }

    private func writeV1(_ snapshot: NotebookSnapshot, to root: URL, owner: String) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try owner.write(to: root.appendingPathComponent("device-id.txt"), atomically: true, encoding: .utf8)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(snapshot).write(to: root.appendingPathComponent("notebook.json"), options: .atomic)
    }

    func testLocalRecordAndCheckInUseSQLiteAfterRestart() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = NotebookStore(rootURL: root)
        try first.save(text: "记住今天", date: .now, mood: .loved)
        XCTAssertEqual(first.pointBalance, 3)
        try first.toggleCheckIn(for: .now)
        XCTAssertEqual(first.pointBalance, 8)
        let db = root.appendingPathComponent("moments.sqlite")
        XCTAssertTrue(FileManager.default.fileExists(atPath: db.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("notebook.json").path))

        let reopened = NotebookStore(rootURL: root)
        XCTAssertEqual(reopened.entries.count, 1)
        XCTAssertEqual(reopened.entries.first?.text, "记住今天")
        XCTAssertTrue(reopened.isChecked(.now))
        XCTAssertEqual(reopened.pointBalance, 8)
        try reopened.save(text: "第二段记录", date: .now, mood: nil)
        XCTAssertEqual(reopened.pointBalance, 8, "A second same-day record cannot earn points again")
    }

    func testMigrationPreservesLegacyEntriesPhotosAndCheckIns() throws {
        let root = directory()
        let owner = UUID().uuidString
        let peer = UUID().uuidString
        defer { try? FileManager.default.removeItem(at: root) }

        let image = try jpeg()
        let name = UUID().uuidString + ".jpg"
        let images = root.appendingPathComponent("Photos", isDirectory: true)
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        try image.write(to: images.appendingPathComponent(name))
        let legacy = MemoryEntry(id: UUID(), text: "旧时光", date: .now,
                                 mood: .calm, photos: [name], createdAt: .now, updatedAt: .now)
        var snapshot = NotebookSnapshot()
        snapshot.entries = [legacy]
        snapshot.checkedDays = ["2026-11-27", "2026-11-28"]
        snapshot.linkedPeerID = peer
        try writeV1(snapshot, to: root, owner: owner)
        let source = try Data(contentsOf: root.appendingPathComponent("notebook.json"))

        let store = NotebookStore(rootURL: root)
        XCTAssertNil(store.message)
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(store.entries.first?.id, legacy.id)
        XCTAssertEqual(store.entries.first?.photos, [name])
        XCTAssertEqual(store.entries.first?.authorDeviceID, owner)
        XCTAssertEqual(store.checkedDays, Set(["2026-11-27", "2026-11-28"]))
        XCTAssertNil(store.linkedPeerID, "Legacy device name is not an authenticated partner")
        XCTAssertEqual(store.pointBalance, 0, "No retroactive award for old memories or check-ins")
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("notebook.json")), source)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("notebook-legacy-v1.json")), source)
        XCTAssertEqual(try Data(contentsOf: store.photoURL(name)), image)
        XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent("moments.sqlite").path))

        try store.save(text: "新的时光", date: .now, mood: .happy)
        let reopened = NotebookStore(rootURL: root)
        XCTAssertEqual(reopened.entries.count, 2)
        XCTAssertEqual(try Data(contentsOf: root.appendingPathComponent("notebook.json")), source)
    }

    func testLegacyRemoteMemoryRemainsReadOnly() throws {
        let root = directory()
        let owner = UUID().uuidString
        let peer = UUID().uuidString
        defer { try? FileManager.default.removeItem(at: root) }
        let shared = MemoryEntry(id: UUID(), text: "对方此前已经分享的旧回忆",
                                 date: .now, mood: nil, photos: [],
                                 createdAt: .now, updatedAt: .now,
                                 authorDeviceID: peer, revision: 7)
        var v1 = NotebookSnapshot()
        v1.entries = [shared]
        v1.checkIns = [DeviceCheckIn(deviceID: peer, day: "2026-11-26", revision: 8, checked: true)]
        try writeV1(v1, to: root, owner: owner)
        let imported = NotebookStore(rootURL: root)
        let entry = try XCTUnwrap(imported.entries.first)
        XCTAssertEqual(entry.authorDeviceID, peer)
        XCTAssertFalse(imported.canEdit(entry))
        XCTAssertThrowsError(try imported.save(text: "夺取对方记录", date: .now, mood: nil, editing: entry))
        XCTAssertFalse(imported.isChecked(.now))
    }

    func testMalformedLegacyFailsClosedWithoutWritingEmptyReplacement() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let legacyURL = root.appendingPathComponent("notebook.json")
        let original = Data("{damaged, not json}".utf8)
        try original.write(to: legacyURL)
        let store = NotebookStore(rootURL: root)
        XCTAssertNotNil(store.message)
        XCTAssertThrowsError(try store.save(text: "不能覆盖旧资料", date: .now, mood: nil))
        XCTAssertEqual(try Data(contentsOf: legacyURL), original)
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("moments.sqlite").path))
    }

    func testMigrationInterruptedStagingIsReplacedFromUntouchedLegacy() throws {
        let root = directory()
        let owner = UUID().uuidString
        defer { try? FileManager.default.removeItem(at: root) }
        var v1 = NotebookSnapshot()
        v1.entries = [MemoryEntry(id: UUID(), text: "可恢复", date: .now, mood: nil,
                                  photos: [], createdAt: .now, updatedAt: .now)]
        try writeV1(v1, to: root, owner: owner)
        try Data("bad staging content".utf8).write(to: root.appendingPathComponent("moments.sqlite.staging"))
        let store = NotebookStore(rootURL: root)
        XCTAssertNil(store.message)
        XCTAssertEqual(store.entries.first?.text, "可恢复")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("moments.sqlite.staging").path))
    }

    func testCalendarHoldIsIdempotentAndNeverUndoesCheckIn() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NotebookStore(rootURL: root)
        let today = Date()
        XCTAssertTrue(try store.checkInIfNeeded(for: today))
        XCTAssertTrue(store.isChecked(today))
        XCTAssertEqual(store.pointBalance, 5)
        XCTAssertFalse(try store.checkInIfNeeded(for: today))
        XCTAssertTrue(store.isChecked(today))
        XCTAssertEqual(store.pointBalance, 5)
        let reopened = NotebookStore(rootURL: root)
        XCTAssertFalse(try reopened.checkInIfNeeded(for: today))
        XCTAssertTrue(reopened.isChecked(today))
        XCTAssertEqual(reopened.pointBalance, 5)
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: today)!
        XCTAssertThrowsError(try reopened.checkInIfNeeded(for: yesterday))
    }

    func testCheckInOnlyTodayAwardsOnceAndUndoCompensates() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NotebookStore(rootURL: root)
        try store.toggleCheckIn(for: .now)
        XCTAssertEqual(store.pointBalance, 5)
        try store.toggleCheckIn(for: .now)
        XCTAssertEqual(store.pointBalance, 0)
        try store.toggleCheckIn(for: .now)
        XCTAssertEqual(store.pointBalance, 0, "Undo and recheck should not farm points")
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        XCTAssertThrowsError(try store.toggleCheckIn(for: yesterday))
    }

    func testEditingAndDeletingRecordDoesNotDoubleEarn() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NotebookStore(rootURL: root)
        try store.save(text: "从前", date: .now, mood: nil)
        let entry = try XCTUnwrap(store.entries.first)
        try store.save(text: "后来", date: entry.date, mood: .happy, editing: entry)
        XCTAssertEqual(store.pointBalance, 3)
        try store.delete(try XCTUnwrap(store.entries.first))
        try store.save(text: "再写一段", date: .now, mood: nil)
        XCTAssertEqual(store.pointBalance, 3)
    }

    func testBackupPhotoAndRestoreWithOriginalDataPreserved() throws {
        let firstRoot = directory(), otherRoot = directory()
        defer { for root in [firstRoot,otherRoot] { try? FileManager.default.removeItem(at: root) } }
        let first = NotebookStore(rootURL: firstRoot)
        let image = try jpeg()
        try first.save(text: "带照片", date: .now, mood: nil, newPhotos: [image])
        let backup = try first.makeBackup()
        let restored = NotebookStore(rootURL: otherRoot)
        try restored.restoreBackup(from: backup)
        XCTAssertEqual(restored.entries.count, 1)
        let name = try XCTUnwrap(restored.entries.first?.photos.first)
        XCTAssertEqual(try Data(contentsOf: restored.photoURL(name)), image)
        XCTAssertEqual(restored.pointBalance, 3, "V2 data backup should preserve earned points without awarding twice")
    }

    func testLegacyWholeNotebookSyncIsDisabled() throws {
        let aRoot = directory(), bRoot = directory()
        defer { for root in [aRoot,bRoot] { try? FileManager.default.removeItem(at: root) } }
        let a = NotebookStore(rootURL: aRoot)
        let b = NotebookStore(rootURL: bRoot)
        try a.save(text: "不可自动外发", date: .now, mood: nil)
        XCTAssertThrowsError(try a.makeSyncPayload(for: b.inventory()))
        XCTAssertThrowsError(try b.applySyncPayload(Data(), expectedDeviceID: a.deviceID))
        XCTAssertTrue(b.entries.isEmpty)
    }
    func testLegacyV1ImportWithoutRetroactivePoints() throws {
        let source = directory(), destination = directory()
        defer { for root in [source,destination] { try? FileManager.default.removeItem(at:root) } }
        let author = UUID().uuidString
        let entry = MemoryEntry(id: UUID(), text: "很早以前的记录",
                                date: .now, mood: .calm, photos: [],
                                createdAt: .now, updatedAt: .now,
                                authorDeviceID: author, revision: 1)
        let old = NotebookBackup(version: 1, entries: [entry],
                                 checkedDays: ["2026-11-28"], images: [:],
                                 deletions: [], checkIns: [])
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let legacyURL = source.appendingPathComponent("backup-v1.moments")
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(old).write(to: legacyURL)

        let restored = NotebookStore(rootURL: destination)
        try restored.restoreBackup(from: legacyURL)
        XCTAssertEqual(restored.entries.count, 1)
        XCTAssertEqual(restored.entries.first?.text, entry.text)
        XCTAssertEqual(restored.pointBalance, 0)
    }

    func testV2BackupRestoresPersonalDataButKeepsPartnerRightsQuarantined() throws {
        let source = directory(), destination = directory()
        defer { for root in [source,destination] { try? FileManager.default.removeItem(at:root) } }
        let original = NotebookStore(rootURL:source)
        try original.save(text:"和 TA 一起看过日落",date:.now,mood:.loved)
        try original.toggleCheckIn(for:.now)
        XCTAssertEqual(original.pointBalance,8)
        let wish = MomentWish(ownerID:original.deviceID,title:"一起登山",city:"深圳")
        try original.saveWish(wish)
        let coupon = MomentVoucher(issuerID:original.deviceID,title:"一顿午餐",note:"由我来准备")
        try original.saveVoucherDraft(coupon)
        let sender = UUID().uuidString
        let opID = UUID()
        let grant = GiftGrant(id:UUID(),senderID:sender,receiverID:original.deviceID,
                              quantity:2,operationID:opID,signature:Data([1,2,3]))
        let received = MomentVoucher(issuerID:sender,receiverID:original.deviceID,
                                     title:"TA送我的惊喜",note:"纪念日",
                                     route:.pool,state:.pool)
        _ = try original.applyVerifiedDelivery(opID:opID,sender:sender,
                payloadHash:"valid-test",voucher:received,grant:grant)
        XCTAssertEqual(original.availableDrawChances(from:sender),2)
        let backupURL = try original.makeBackup()
        let sourceBackup = try Data(contentsOf:backupURL)
        let v2Decoder = JSONDecoder();v2Decoder.dateDecodingStrategy = .iso8601
        let decoded = try v2Decoder.decode(NotebookBackupV2.self,from:sourceBackup)
        XCTAssertEqual(decoded.version,2)
        XCTAssertEqual(decoded.draftVouchers.count,1)
        XCTAssertEqual(decoded.archivedGrants.count,1)

        let restored = NotebookStore(rootURL:destination)
        let yesterday = try XCTUnwrap(Calendar.current.date(byAdding:.day,value:-1,to:.now))
        try restored.save(text:"原本已经在本机的回忆",date:yesterday,mood:nil)
        try restored.restoreBackup(from:backupURL)
        XCTAssertEqual(restored.entries.count,2,"Restore must be additive")
        XCTAssertTrue(restored.entries.contains { $0.text == "原本已经在本机的回忆" })
        XCTAssertTrue(restored.entries.contains { $0.text == "和 TA 一起看过日落" })
        XCTAssertEqual(restored.wishes.map(\.title),["一起登山"])
        XCTAssertEqual(restored.vouchers.count,1)
        XCTAssertEqual(restored.vouchers.first?.title,"一顿午餐")
        XCTAssertEqual(restored.vouchers.first?.state,.draft)
        XCTAssertEqual(restored.pointBalance,8)
        XCTAssertEqual(restored.availableDrawChances(from:sender),0,
                       "Restored partner grants must never be immediately spendable")
        XCTAssertEqual(restored.archivedEntitlementCount,2,
                       "Archived voucher and grant are evidence, not live rights")
        XCTAssertThrowsError(try restored.drawVoucher(drawID:UUID(),from:sender))
        try restored.restoreBackup(from:backupURL)
        XCTAssertEqual(restored.entries.count,2)
        XCTAssertEqual(restored.wishes.count,1)
        XCTAssertEqual(restored.vouchers.count,1)
        XCTAssertEqual(restored.pointBalance,8)
        XCTAssertEqual(restored.archivedEntitlementCount,2)
    }

    func testV2MissingPhotoDoesNotPartiallyReplaceExistingDiary() throws {
        let source = directory(), dest = directory()
        defer { for root in [source,dest] { try? FileManager.default.removeItem(at:root) } }
        let first = NotebookStore(rootURL:source)
        try first.save(text:"照片原稿",date:.now,mood:nil,newPhotos:[try jpeg()])
        let original = try first.makeBackup()
        let decoder = JSONDecoder();decoder.dateDecodingStrategy = .iso8601
        var backup = try decoder.decode(NotebookBackupV2.self,from:Data(contentsOf:original))
        backup.images.removeAll()
        let encoder = JSONEncoder();encoder.dateEncodingStrategy = .iso8601
        let corrupted = source.appendingPathComponent("missing-photo.moments")
        try encoder.encode(backup).write(to:corrupted)
        let second = NotebookStore(rootURL:dest)
        try second.save(text:"已有记录",date:.now,mood:nil)
        XCTAssertThrowsError(try second.restoreBackup(from:corrupted))
        XCTAssertEqual(second.entries.map(\.text),["已有记录"])
        XCTAssertEqual(second.pointBalance,3)
    }

}
