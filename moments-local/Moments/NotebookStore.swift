import Foundation
import SwiftUI
import UIKit

@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var entries: [MemoryEntry] = []
    @Published private(set) var checkedDays: Set<String> = []
    @Published var message: String?

    let deviceID: String
    var linkedPeerID: String? { snapshot.linkedPeerID }

    private var snapshot: NotebookSnapshot
    private let imagesRoot: URL
    private let dataURL: URL

    init(rootURL: URL? = nil) {
        let base = rootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Moments", isDirectory: true)
        imagesRoot = base.appendingPathComponent("Photos", isDirectory: true)
        dataURL = base.appendingPathComponent("notebook.json")
        try? FileManager.default.createDirectory(at: imagesRoot, withIntermediateDirectories: true)

        let idURL = base.appendingPathComponent("device-id.txt")
        if let old = try? String(contentsOf: idURL, encoding: .utf8),
           UUID(uuidString: old.trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
            deviceID = old.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            deviceID = UUID().uuidString
            try? deviceID.write(to: idURL, atomically: true, encoding: .utf8)
        }

        if let data = try? Data(contentsOf: dataURL),
           let loaded = try? Self.decoder.decode(NotebookSnapshot.self, from: data),
           loaded.version == 1 {
            snapshot = loaded
        } else {
            snapshot = NotebookSnapshot()
        }
        migrateLegacyRecords()
        publish()
    }

    private func nextRevision() -> Int {
        let next = (snapshot.counter ?? 0) + 1
        snapshot.counter = next
        return next
    }

    private func migrateLegacyRecords() {
        var changed = false
        for i in snapshot.entries.indices {
            if snapshot.entries[i].authorDeviceID == nil || snapshot.entries[i].revision == nil {
                snapshot.entries[i].authorDeviceID = deviceID
                snapshot.entries[i].revision = nextRevision()
                changed = true
            }
        }
        if snapshot.checkIns == nil {
            snapshot.checkIns = snapshot.checkedDays.map {
                DeviceCheckIn(deviceID: deviceID, day: $0, revision: nextRevision(), checked: true)
            }
            changed = true
        }
        if changed { try? persist() }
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

    func partnerChecked(_ date: Date) -> Bool {
        let key = Calendar.current.notebookDayKey(date)
        return (snapshot.checkIns ?? []).contains {
            $0.deviceID != deviceID && $0.day == key && $0.checked
        }
    }

    func canEdit(_ entry: MemoryEntry) -> Bool {
        entry.authorDeviceID == deviceID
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
        if let existing, !canEdit(existing) { throw NotebookError.notOwner }
        let previous = snapshot
        var saved: [String] = []
        do {
            for imageData in newPhotos {
                guard imageData.count <= 15_000_000, UIImage(data: imageData) != nil else {
                    throw NotebookError.invalidSync
                }
                let filename = UUID().uuidString + ".jpg"
                try imageData.write(to: photoURL(filename), options: .atomic)
                saved.append(filename)
            }
            let now = Date()
            let entry = MemoryEntry(id: existing?.id ?? UUID(), text: trimmed, date: date,
                                    mood: mood, photos: keepingPhotos + saved,
                                    createdAt: existing?.createdAt ?? now, updatedAt: now,
                                    authorDeviceID: deviceID, revision: nextRevision())
            if let index = snapshot.entries.firstIndex(where: { $0.id == entry.id }) {
                snapshot.entries[index] = entry
            } else {
                snapshot.entries.append(entry)
            }
            try persist()
            if let existing {
                for filename in Set(existing.photos).subtracting(entry.photos) {
                    if !snapshot.entries.contains(where: { $0.photos.contains(filename) }) {
                        try? FileManager.default.removeItem(at: photoURL(filename))
                    }
                }
            }
            publish()
        } catch {
            snapshot = previous
            for name in saved { try? FileManager.default.removeItem(at: photoURL(name)) }
            throw error
        }
    }

    func delete(_ entry: MemoryEntry) throws {
        guard canEdit(entry) else { throw NotebookError.notOwner }
        let previous = snapshot
        let revision = nextRevision()
        snapshot.entries.removeAll { $0.id == entry.id }
        var deletions = snapshot.deletions ?? []
        deletions.removeAll { $0.id == entry.id }
        deletions.append(DeletedMemory(id: entry.id, authorDeviceID: deviceID, revision: revision))
        snapshot.deletions = deletions
        do { try persist() }
        catch { snapshot = previous; throw error }
        for filename in entry.photos where !snapshot.entries.contains(where: { $0.photos.contains(filename) }) {
            try? FileManager.default.removeItem(at: photoURL(filename))
        }
        publish()
    }

    func toggleCheckIn(for date: Date) throws {
        let key = Calendar.current.notebookDayKey(date)
        let previous = snapshot
        let nowChecked = !snapshot.checkedDays.contains(key)
        if nowChecked {
            snapshot.checkedDays.append(key)
        } else {
            snapshot.checkedDays.removeAll { $0 == key }
        }
        let revision = nextRevision()
        var checks = snapshot.checkIns ?? []
        checks.removeAll { $0.deviceID == deviceID && $0.day == key }
        checks.append(DeviceCheckIn(deviceID: deviceID, day: key, revision: revision, checked: nowChecked))
        snapshot.checkIns = checks
        do { try persist() }
        catch { snapshot = previous; throw error }
        publish()
    }

    // MARK: - Nearby synchronization

    func inventory() -> SyncInventory {
        SyncInventory(
            deviceID: deviceID,
            entryVersions: Dictionary(uniqueKeysWithValues: snapshot.entries.map {
                ($0.id.uuidString, $0.revision ?? 0)
            }),
            deletionVersions: Dictionary(uniqueKeysWithValues: (snapshot.deletions ?? []).map {
                ($0.id.uuidString, $0.revision)
            }),
            checkInVersions: Dictionary(uniqueKeysWithValues: (snapshot.checkIns ?? []).map {
                ($0.key, $0.revision)
            }),
            photos: Array(Set(snapshot.entries.flatMap(\.photos))).filter {
                FileManager.default.fileExists(atPath: photoURL($0).path)
            }
        )
    }

    func makeSyncPayload(for remote: SyncInventory) throws -> Data {
        try validatePeer(remote.deviceID)
        let knownPhotos = Set(remote.photos)
        let selectedEntries = snapshot.entries.filter { entry in
            let version = entry.revision ?? 0
            let known = max(remote.entryVersions[entry.id.uuidString] ?? 0,
                            remote.deletionVersions[entry.id.uuidString] ?? 0)
            return version > known || (version == known && entry.photos.contains { !knownPhotos.contains($0) })
        }
        let deletions = (snapshot.deletions ?? []).filter {
            $0.revision > max(remote.deletionVersions[$0.id.uuidString] ?? 0,
                              remote.entryVersions[$0.id.uuidString] ?? 0)
        }
        let checks = (snapshot.checkIns ?? []).filter {
            $0.revision > (remote.checkInVersions[$0.key] ?? 0)
        }
        let needed = Set(selectedEntries.flatMap(\.photos)).subtracting(knownPhotos)
        var photoBytes = 0
        var photos: [String: String] = [:]
        for filename in needed {
            guard Self.validPhotoName(filename) else { throw NotebookError.invalidSync }
            let data = try Data(contentsOf: photoURL(filename))
            photoBytes += data.count
            guard photoBytes <= 60_000_000 else { throw NotebookError.tooLarge }
            photos[filename] = data.base64EncodedString()
        }
        let packet = SyncPayload(version: 1, deviceID: deviceID,
                                 entries: selectedEntries, deletions: deletions,
                                 checkIns: checks, photos: photos)
        let data = try Self.encoder.encode(packet)
        guard data.count <= 85_000_000 else { throw NotebookError.tooLarge }
        return data
    }

    @discardableResult
    func applySyncPayload(_ data: Data, expectedDeviceID: String) throws -> Int {
        guard data.count <= 85_000_000 else { throw NotebookError.tooLarge }
        let incoming = try Self.decoder.decode(SyncPayload.self, from: data)
        guard incoming.version == 1, incoming.deviceID == expectedDeviceID else {
            throw NotebookError.invalidSync
        }
        try validatePeer(incoming.deviceID)
        guard incoming.entries.count <= 30_000, incoming.deletions.count <= 30_000,
              incoming.checkIns.count <= 30_000, incoming.photos.count <= 300 else {
            throw NotebookError.invalidSync
        }
        let fm = FileManager.default
        var newlyWritten: [String] = []
        let previous = snapshot
        var imported = 0

        do {
            for (filename, encoded) in incoming.photos {
                guard Self.validPhotoName(filename),
                      let data = Data(base64Encoded: encoded),
                      data.count <= 15_000_000, UIImage(data: data) != nil else {
                    throw NotebookError.invalidSync
                }
                let url = photoURL(filename)
                if fm.fileExists(atPath: url.path) {
                    guard try Data(contentsOf: url) == data else { throw NotebookError.invalidSync }
                } else {
                    try data.write(to: url, options: .atomic)
                    newlyWritten.append(filename)
                }
            }

            var deletions = snapshot.deletions ?? []
            for marker in incoming.deletions where marker.authorDeviceID != deviceID && marker.revision > 0 {
                if let local = snapshot.entries.first(where: { $0.id == marker.id }),
                   local.authorDeviceID != marker.authorDeviceID { continue }
                if let current = deletions.first(where: { $0.id == marker.id }),
                   current.revision >= marker.revision { continue }
                deletions.removeAll { $0.id == marker.id }
                deletions.append(marker)
                let before = snapshot.entries.count
                snapshot.entries.removeAll { $0.id == marker.id && $0.authorDeviceID == marker.authorDeviceID && ($0.revision ?? 0) < marker.revision }
                imported += before - snapshot.entries.count
            }
            snapshot.deletions = deletions

            for entry in incoming.entries {
                guard let author = entry.authorDeviceID, author != deviceID,
                      let revision = entry.revision, revision > 0,
                      entry.photos.count <= 5, entry.text.count <= 100_000,
                      entry.photos.allSatisfy({ Self.validPhotoName($0) && fm.fileExists(atPath: photoURL($0).path) })
                else { continue }
                if let removed = deletions.first(where: { $0.id == entry.id }),
                   removed.revision >= revision { continue }
                if let index = snapshot.entries.firstIndex(where: { $0.id == entry.id }) {
                    let current = snapshot.entries[index]
                    guard current.authorDeviceID == author, (current.revision ?? 0) < revision else { continue }
                    snapshot.entries[index] = entry
                } else {
                    snapshot.entries.append(entry)
                }
                imported += 1
            }

            var checks = snapshot.checkIns ?? []
            for check in incoming.checkIns where check.deviceID != deviceID && check.revision > 0 {
                guard check.day.count == 10, check.day.split(separator: "-").count == 3 else { continue }
                if let index = checks.firstIndex(where: { $0.key == check.key }) {
                    guard checks[index].revision < check.revision else { continue }
                    checks[index] = check
                } else {
                    checks.append(check)
                }
            }
            snapshot.checkIns = checks
            if snapshot.linkedPeerID == nil { snapshot.linkedPeerID = incoming.deviceID }
            try persist()

            let stillReferenced = Set(snapshot.entries.flatMap(\.photos))
            for filename in Set(previous.entries.flatMap(\.photos)).subtracting(stillReferenced) {
                try? fm.removeItem(at: photoURL(filename))
            }
            publish()
            return imported
        } catch {
            snapshot = previous
            for filename in newlyWritten { try? fm.removeItem(at: photoURL(filename)) }
            throw error
        }
    }

    private func validatePeer(_ remoteID: String) throws {
        guard UUID(uuidString: remoteID) != nil, remoteID != deviceID else {
            throw NotebookError.invalidSync
        }
        if let linked = snapshot.linkedPeerID, linked != remoteID {
            throw NotebookError.partnerMismatch
        }
    }

    private static func validPhotoName(_ name: String) -> Bool {
        guard name.hasSuffix(".jpg"), !name.contains("/"), !name.contains("\\") else { return false }
        return UUID(uuidString: String(name.dropLast(4))) != nil
    }

    // MARK: - Offline backup

    func makeBackup() throws -> URL {
        var images: [String: String] = [:]
        for filename in Set(entries.flatMap(\.photos)) {
            images[filename] = try Data(contentsOf: photoURL(filename)).base64EncodedString()
        }
        let backup = NotebookBackup(version: 1, entries: snapshot.entries,
                                    checkedDays: snapshot.checkedDays, images: images,
                                    deletions: snapshot.deletions, checkIns: snapshot.checkIns)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Moments-备份.moments")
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
            var revision = snapshot.counter ?? 0
            for index in restored.indices {
                restored[index].photos = restored[index].photos.compactMap { remap[$0] }
                revision += 1
                restored[index].authorDeviceID = deviceID
                restored[index].revision = revision
            }
            var checks: [DeviceCheckIn] = []
            for day in Set(backup.checkedDays) {
                revision += 1
                checks.append(DeviceCheckIn(deviceID: deviceID, day: day, revision: revision, checked: true))
            }
            let previous = snapshot
            snapshot = NotebookSnapshot(version: 1, entries: restored,
                                        checkedDays: Array(Set(backup.checkedDays)),
                                        deletions: [], checkIns: checks,
                                        counter: revision, linkedPeerID: nil)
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