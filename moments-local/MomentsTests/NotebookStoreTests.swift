import XCTest
import UIKit
@testable import Moments

@MainActor
final class NotebookStoreTests: XCTestCase {
    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    func testLocalRecordAndCheckInSurviveRestart() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let first = NotebookStore(rootURL: root)
        try first.save(text: "记住今天", date: .now, mood: .loved)
        try first.toggleCheckIn(for: .now)

        let reopened = NotebookStore(rootURL: root)
        XCTAssertEqual(reopened.entries.count, 1)
        XCTAssertEqual(reopened.entries.first?.text, "记住今天")
        XCTAssertTrue(reopened.isChecked(.now))
    }

    func testPhotoBackupAndRestore() throws {
        let root = directory()
        let other = directory()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: other)
        }
        let store = NotebookStore(rootURL: root)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8))
        let jpg = try XCTUnwrap(renderer.image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }.jpegData(compressionQuality: 0.8))
        try store.save(text: "", date: .now, mood: nil, newPhotos: [jpg])
        let backup = try store.makeBackup()
        let restored = NotebookStore(rootURL: other)
        try restored.restoreBackup(from: backup)
        XCTAssertEqual(restored.entries.count, 1)
        let photo = try XCTUnwrap(restored.entries.first?.photos.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: restored.photoURL(photo).path))
    }

    func testEditingAndDeletingRecord() throws {
        let root = directory()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = NotebookStore(rootURL: root)
        try store.save(text: "从前", date: .now, mood: nil)
        let entry = try XCTUnwrap(store.entries.first)
        try store.save(text: "后来", date: entry.date, mood: .happy, editing: entry)
        XCTAssertEqual(store.entries.count, 1)
        XCTAssertEqual(store.entries.first?.text, "后来")
        try store.delete(try XCTUnwrap(store.entries.first))
        XCTAssertTrue(store.entries.isEmpty)
    }

    func testTwoDevicesExchangeRecordsAndAvoidDuplicates() throws {
        let firstRoot = directory()
        let secondRoot = directory()
        defer {
            try? FileManager.default.removeItem(at: firstRoot)
            try? FileManager.default.removeItem(at: secondRoot)
        }
        let first = NotebookStore(rootURL: firstRoot)
        let second = NotebookStore(rootURL: secondRoot)
        try first.save(text: "我们的今天", date: .now, mood: .loved)
        try second.save(text: "另一边的回忆", date: .now, mood: .happy)
        try first.toggleCheckIn(for: .now)

        let firstInventory = first.inventory()
        let secondInventory = second.inventory()
        let fromFirst = try first.makeSyncPayload(for: secondInventory)
        let fromSecond = try second.makeSyncPayload(for: firstInventory)

        try second.applySyncPayload(fromFirst, expectedDeviceID: first.deviceID)
        try first.applySyncPayload(fromSecond, expectedDeviceID: second.deviceID)

        XCTAssertEqual(first.entries.count, 2)
        XCTAssertEqual(second.entries.count, 2)
        XCTAssertTrue(second.partnerChecked(.now))
        XCTAssertTrue(first.isChecked(.now))
        XCTAssertFalse(second.isChecked(.now))

        let repeated = try second.applySyncPayload(fromFirst, expectedDeviceID: first.deviceID)
        XCTAssertEqual(repeated, 0)
        XCTAssertEqual(second.entries.count, 2)

        let foreign = try XCTUnwrap(second.entries.first(where: { $0.authorDeviceID == first.deviceID }))
        XCTAssertThrowsError(try second.save(text: "不允许覆盖", date: .now, mood: nil, editing: foreign))
    }

    func testDeleteTombstonePropagatesAndNoResurrection() throws {
        let firstRoot = directory()
        let secondRoot = directory()
        defer {
            try? FileManager.default.removeItem(at: firstRoot)
            try? FileManager.default.removeItem(at: secondRoot)
        }
        let first = NotebookStore(rootURL: firstRoot)
        let second = NotebookStore(rootURL: secondRoot)
        try first.save(text: "需要删除", date: .now, mood: nil)
        let original = try first.makeSyncPayload(for: second.inventory())
        try second.applySyncPayload(original, expectedDeviceID: first.deviceID)
        let oldRecord = try XCTUnwrap(first.entries.first)
        try first.delete(oldRecord)

        let updates = try first.makeSyncPayload(for: second.inventory())
        try second.applySyncPayload(updates, expectedDeviceID: first.deviceID)
        XCTAssertTrue(second.entries.isEmpty)
        try second.applySyncPayload(original, expectedDeviceID: first.deviceID)
        XCTAssertTrue(second.entries.isEmpty)
    }

    func testPhotoIncludedOnlyWhenOtherDeviceNeedsIt() throws {
        let firstRoot = directory()
        let secondRoot = directory()
        defer {
            try? FileManager.default.removeItem(at: firstRoot)
            try? FileManager.default.removeItem(at: secondRoot)
        }
        let first = NotebookStore(rootURL: firstRoot)
        let second = NotebookStore(rootURL: secondRoot)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10))
            .image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 10, height: 10))
            }
        let jpeg = try XCTUnwrap(image.jpegData(compressionQuality: 0.8))
        try first.save(text: "照片", date: .now, mood: nil, newPhotos: [jpeg])
        let initial = try first.makeSyncPayload(for: second.inventory())
        try second.applySyncPayload(initial, expectedDeviceID: first.deviceID)
        let photo = try XCTUnwrap(second.entries.first?.photos.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.photoURL(photo).path))

        let next = try first.makeSyncPayload(for: second.inventory())
        let object = try JSONDecoder().decode(SyncPayload.self, from: next)
        XCTAssertTrue(object.photos.isEmpty)
        XCTAssertTrue(object.entries.isEmpty)
    }


    func testPairingWillNotSilentlyReplaceExistingPartner() throws {
        let aRoot = directory(), bRoot = directory(), cRoot = directory()
        defer {
            for root in [aRoot, bRoot, cRoot] { try? FileManager.default.removeItem(at: root) }
        }
        let a = NotebookStore(rootURL: aRoot)
        let b = NotebookStore(rootURL: bRoot)
        let c = NotebookStore(rootURL: cRoot)
        try a.save(text: "只分享给 B", date: .now, mood: nil)
        try b.applySyncPayload(a.makeSyncPayload(for: b.inventory()), expectedDeviceID: a.deviceID)
        try a.applySyncPayload(b.makeSyncPayload(for: a.inventory()), expectedDeviceID: b.deviceID)
        XCTAssertEqual(a.linkedPeerID, b.deviceID)
        XCTAssertThrowsError(try a.makeSyncPayload(for: c.inventory()))
    }

}
