import XCTest
import UIKit
@testable import Lianlian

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
}
