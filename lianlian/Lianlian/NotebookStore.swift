import Foundation
import SwiftUI
import UIKit

@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var entries: [MemoryEntry] = []
    @Published private(set) var checkedDays: Set<String> = []
    @Published var message: String?

    private var snapshot: NotebookSnapshot
    private let root: URL
    private let imagesRoot: URL
    private let dataURL: URL

    init(rootURL: URL? = nil) {
        let base = rootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lianlian", isDirectory: true)
        root = base
        imagesRoot = base.appendingPathComponent("Photos", isDirectory: true)
        dataURL = base.appendingPathComponent("notebook.json")
        try? FileManager.default.createDirectory(at: imagesRoot, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: dataURL),
           let decoded = try? Self.decoder.decode(NotebookSnapshot.self, from: data),
           decoded.version == 1 {
            snapshot = decoded
        } else {
            snapshot = NotebookSnapshot()
        }
        publish()
    }

    func entries(on date: Date) -> [MemoryEntry] {
        let key = Calendar.current.notebookDayKey(date)
        return entries.filter { Calendar.current.notebookDayKey($0.date) == key }
    }

    func entries(in month: Date) -> [MemoryEntry] {
        let key = String(Calendar.current.notebookDayKey(month).prefix(7))
        return entries.filter { Calendar.current.notebookDayKey($0.date).hasPrefix(key) }
    }

    func isChecked(_ date: Date) -> Bool {
        checkedDays.contains(Calendar.current.notebookDayKey(date))
    }

    func completedDays(in month: Date) -> Int {
        let prefix = String(Calendar.current.notebookDayKey(month).prefix(7))
        return checkedDays.filter { $0.hasPrefix(prefix) }.count
    }

    func currentStreak(today: Date = .now) -> Int {
        let calendar = Calendar.current
        var day = today
        if !isChecked(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        var count = 0
        while count < 10_000 && isChecked(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }

    func photoURL(_ filename: String) -> URL {
        imagesRoot.appendingPathComponent((filename as NSString).lastPathComponent)
    }

    func save(text: String, date: Date, mood: NotebookMood?,
              keepingPhotos: [String] = [], newPhotos: [Data] = [],
              editing existing: MemoryEntry? = nil) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !keepingPhotos.isEmpty || !newPhotos.isEmpty else {
            throw NotebookError.emptyRecord
        }
        var saved: [String] = []
        do {
            for imageData in newPhotos {
                let filename = UUID().uuidString + ".jpg"
                try imageData.write(to: photoURL(filename), options: .atomic)
                saved.append(filename)
            }
            let now = Date()
            let entry = MemoryEntry(id: existing?.id ?? UUID(), text: trimmed, date: date,
                                    mood: mood, photos: keepingPhotos + saved,
                                    createdAt: existing?.createdAt ?? now, updatedAt: now)
            let oldSnapshot = snapshot
            if let index = snapshot.entries.firstIndex(where: { $0.id == entry.id }) {
                snapshot.entries[index] = entry
            } else {
                snapshot.entries.append(entry)
            }
            do { try persist() }
            catch {
                snapshot = oldSnapshot
                throw error
            }
            if let existing {
                for filename in Set(existing.photos).subtracting(entry.photos) {
                    try? FileManager.default.removeItem(at: photoURL(filename))
                }
            }
            publish()
        } catch {
            for name in saved { try? FileManager.default.removeItem(at: photoURL(name)) }
            throw error
        }
    }

    func delete(_ entry: MemoryEntry) throws {
        let previous = snapshot
        snapshot.entries.removeAll { $0.id == entry.id }
        do { try persist() }
        catch { snapshot = previous; throw error }
        for filename in entry.photos {
            if !snapshot.entries.contains(where: { $0.photos.contains(filename) }) {
                try? FileManager.default.removeItem(at: photoURL(filename))
            }
        }
        publish()
    }

    func toggleCheckIn(for date: Date) throws {
        let key = Calendar.current.notebookDayKey(date)
        let previous = snapshot
        if snapshot.checkedDays.contains(key) {
            snapshot.checkedDays.removeAll { $0 == key }
        } else {
            snapshot.checkedDays.append(key)
        }
        do { try persist() }
        catch { snapshot = previous; throw error }
        publish()
    }

    func makeBackup() throws -> URL {
        var images: [String: String] = [:]
        for filename in Set(entries.flatMap(\.photos)) {
            images[filename] = try Data(contentsOf: photoURL(filename)).base64EncodedString()
        }
        let backup = NotebookBackup(version: 1, entries: snapshot.entries,
                                    checkedDays: snapshot.checkedDays, images: images)
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("恋恋笔记本-备份.lianlian")
        try Self.encoder.encode(backup).write(to: file, options: .atomic)
        return file
    }

    func restoreBackup(from url: URL) throws {
        let backup = try Self.decoder.decode(NotebookBackup.self, from: Data(contentsOf: url))
        guard backup.version == 1 else { throw NotebookError.unsupportedBackup }
        let names = Set(backup.entries.flatMap(\.photos))
        guard names.count <= 10_000 else { throw NotebookError.invalidBackup }
        var remap: [String: String] = [:]
        var created: [String] = []
        do {
            for name in names {
                guard let encoded = backup.images[name], let data = Data(base64Encoded: encoded),
                      data.count <= 15_000_000, UIImage(data: data) != nil else {
                    throw NotebookError.missingImage
                }
                let newName = UUID().uuidString + ".jpg"
                try data.write(to: photoURL(newName), options: .atomic)
                remap[name] = newName
                created.append(newName)
            }
            var restored = backup.entries
            for index in restored.indices {
                restored[index].photos = restored[index].photos.compactMap { remap[$0] }
            }
            let previous = snapshot
            snapshot = NotebookSnapshot(version: 1, entries: restored,
                                        checkedDays: Array(Set(backup.checkedDays)))
            do { try persist() }
            catch { snapshot = previous; throw error }
            for name in Set(previous.entries.flatMap(\.photos)) {
                try? FileManager.default.removeItem(at: photoURL(name))
            }
            publish()
        } catch {
            for name in created { try? FileManager.default.removeItem(at: photoURL(name)) }
            throw error
        }
    }

    private func publish() {
        entries = snapshot.entries.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            return $0.createdAt > $1.createdAt
        }
        checkedDays = Set(snapshot.checkedDays)
    }

    private func persist() throws {
        try Self.encoder.encode(snapshot).write(to: dataURL, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let coder = JSONEncoder()
        coder.dateEncodingStrategy = .iso8601
        coder.outputFormatting = [.sortedKeys]
        return coder
    }

    private static var decoder: JSONDecoder {
        let coder = JSONDecoder()
        coder.dateDecodingStrategy = .iso8601
        return coder
    }
}
