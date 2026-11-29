import Foundation
import SwiftUI
import UIKit

@MainActor
final class NotebookStore: ObservableObject {
    @Published private(set) var entries: [MemoryEntry] = []
    @Published private(set) var checkedDays: Set<String> = []
    @Published private(set) var wishes: [MomentWish] = []
    @Published private(set) var sharedWishes: [MomentWish] = []
    @Published private(set) var vouchers: [MomentVoucher] = []
    @Published private(set) var verifiedPair: MomentsPairTrust?
    @Published var message: String?

    let deviceID: String
    var linkedPeerID: String? { snapshot.linkedPeerID }

    private var snapshot: NotebookSnapshot
    private let imagesRoot: URL
    private let dataURL: URL // v1 read-only migration source; never written in V7
    private var database: SQLiteNotebookDatabase?

    var pointBalance: Int { (try? database?.pointBalance()) ?? 0 }
    var pointHistory: [SQLiteNotebookDatabase.PointRecord] { (try? database?.pointEvents()) ?? [] }

    init(rootURL: URL? = nil) {
        let base = rootURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Moments", isDirectory: true)
        imagesRoot = base.appendingPathComponent("Photos", isDirectory: true)
        dataURL = base.appendingPathComponent("notebook.json")
        try? FileManager.default.createDirectory(at: imagesRoot, withIntermediateDirectories: true)

        let idURL = base.appendingPathComponent("device-id.txt")
        let identityReady: Bool
        if let old = try? String(contentsOf: idURL, encoding: .utf8),
           UUID(uuidString: old.trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
            deviceID = old.trimmingCharacters(in: .whitespacesAndNewlines)
            identityReady = true
        } else {
            deviceID = UUID().uuidString
            do {
                try deviceID.write(to: idURL, atomically: true, encoding: .utf8)
                identityReady = true
            } catch {
                identityReady = false
            }
        }

        do {
            // A non-durable author identity can turn existing local memories read-only
            // on next boot, so fail closed rather than ever writing them as a new owner.
            guard identityReady else {
                throw SQLiteNotebookDatabase.Failure.schema("本机设备标识无法持久保存")
            }
            let (opened, loaded) = try SQLiteNotebookDatabase.open(root: base, legacyURL: dataURL,
                                                                    deviceID: deviceID)
            database = opened
            snapshot = loaded
            if let source = try? Data(contentsOf: dataURL),
               let old = try? Self.decoder.decode(NotebookSnapshot.self, from: source) {
                try opened.preserveLegacyPeerID(old.linkedPeerID)
            }
            migrateLegacyRecords()
        } catch {
            database = nil
            // Fail closed: existing records are still readable locally, but no mutation is
            // allowed until safe migration succeeds. Never replace unreadable JSON with empty data.
            if let source = try? Data(contentsOf: dataURL),
               let old = try? Self.decoder.decode(NotebookSnapshot.self, from: source) {
                snapshot = old
            } else {
                snapshot = NotebookSnapshot()
            }
            message = "本机资料迁移未完成；原始笔记和照片都已保留。"
                + error.localizedDescription
        }
        publish()
        refreshDomains()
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

    @discardableResult
    func save(text: String, date: Date, mood: NotebookMood?,
              keepingPhotos: [String] = [], newPhotos: [Data] = [],
              editing existing: MemoryEntry? = nil, fulfilling wishID: UUID? = nil) throws -> UUID {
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
            var awards: [SQLiteNotebookDatabase.PointRecord] = []
            if existing == nil {
                let day = Calendar.current.notebookDayKey(date)
                let today = Calendar.current.notebookDayKey(.now)
                let hadRecordToday = previous.entries.contains {
                    $0.authorDeviceID == deviceID &&
                    Calendar.current.notebookDayKey($0.date) == today
                }
                if day == today && !hadRecordToday {
                    awards.append(.init(eventKey: "first_memory:" + day,
                                        kind: "first_memory", delta: 3, day: day))
                }
            }
            var updatedWish: MomentWish?
            if let wishID {
                guard var wish = wishes.first(where: { $0.id == wishID && $0.ownerID == deviceID }) else {
                    throw MomentsDomainError.invalidWish
                }
                wish.completed = true
                wish.fulfilledMemoryID = entry.id
                wish.updatedAt = now
                updatedWish = wish
            }
            try persist(awards: awards, updatedWish: updatedWish)
            if updatedWish != nil { refreshDomains() }
            if let existing {
                for filename in Set(existing.photos).subtracting(entry.photos) {
                    if !snapshot.entries.contains(where: { $0.photos.contains(filename) }) {
                        try? FileManager.default.removeItem(at: photoURL(filename))
                    }
                }
            }
            publish()
            return entry.id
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
        guard key == Calendar.current.notebookDayKey(.now) else { throw NotebookError.pastCheckIn }
        let previous = snapshot
        let nowChecked = !snapshot.checkedDays.contains(key)
        if nowChecked { snapshot.checkedDays.append(key) }
        else { snapshot.checkedDays.removeAll { $0 == key } }
        let revision = nextRevision()
        var checks = snapshot.checkIns ?? []
        checks.removeAll { $0.deviceID == deviceID && $0.day == key }
        checks.append(DeviceCheckIn(deviceID: deviceID, day: key, revision: revision, checked: nowChecked))
        snapshot.checkIns = checks
        var awards: [SQLiteNotebookDatabase.PointRecord] = []
        if nowChecked {
            let count = currentStreak(today: date)
            let amount = min(10, 5 + max(0, (count - 1) / 7))
            awards.append(.init(eventKey: "checkin:" + key, kind: "checkin",
                                delta: amount, day: key))
        } else {
            let original = pointHistory.first { $0.eventKey == "checkin:" + key }
            if let original {
                awards.append(.init(eventKey: "checkin_undo:" + key,
                                    kind: "checkin_undo", delta: -original.delta, day: key))
            }
        }
        do { try persist(awards: awards) }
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

    /// V7 explicitly prohibits sharing the entire notebook on a connection.
    /// Kept as throwing stubs while M5-3 introduces signed, per-item exchange.
    func makeSyncPayload(for remote: SyncInventory) throws -> Data {
        throw NotebookError.legacySyncDisabled
    }

    @discardableResult
    func applySyncPayload(_ data: Data, expectedDeviceID: String) throws -> Int {
        throw NotebookError.legacySyncDisabled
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
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Moments-" + UUID().uuidString + ".moments")
        try Self.encoder.encode(backup).write(to: file, options: .atomic)
        return file
    }

    /// Imports the v1 notebook as *data*, not as an authority over the current database.
    /// Existing memories, checks, point events and any future signed vouchers are preserved.
    /// Legacy v1 backups have no verifiable entitlement journal and cannot mint rewards.
    func restoreBackup(from url: URL) throws {
        guard database != nil else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        let data = try Data(contentsOf: url)
        guard data.count <= 160_000_000,
              let backup = try? Self.decoder.decode(NotebookBackup.self, from: data) else {
            throw NotebookError.invalidBackup
        }
        guard backup.version == 1 else { throw NotebookError.unsupportedBackup }
        guard backup.entries.count <= 30_000 else { throw NotebookError.invalidBackup }

        let existingIDs = Set(snapshot.entries.map(\.id))
        let newEntries = backup.entries.filter { !existingIDs.contains($0.id) }
        let names = Set(newEntries.flatMap(\.photos))
        guard names.count <= 10_000 else { throw NotebookError.invalidBackup }
        let previous = snapshot
        var createdNames: [String] = []
        var remapped: [String: String] = [:]
        do {
            for name in names {
                guard Self.validPhotoName(name), let encoded = backup.images[name],
                      let image = Data(base64Encoded: encoded),
                      image.count <= 15_000_000, UIImage(data: image) != nil else {
                    throw NotebookError.missingImage
                }
                let newName = UUID().uuidString + ".jpg"
                try image.write(to: photoURL(newName), options: .atomic)
                createdNames.append(newName)
                remapped[name] = newName
            }
            var next = snapshot.counter ?? 0
            for original in newEntries {
                var imported = original
                imported.photos = original.photos.compactMap { remapped[$0] }
                next += 1
                // Preserve a known author. On a new device, unknown original ownership
                // cannot be silently converted into a verified identity.
                imported.authorDeviceID = original.authorDeviceID ?? deviceID
                imported.revision = next
                snapshot.entries.append(imported)
            }

            var checks = snapshot.checkIns ?? []
            let importedDays = Set(backup.checkedDays)
            for day in importedDays where !checks.contains(where: { $0.deviceID == deviceID && $0.day == day }) {
                next += 1
                checks.append(DeviceCheckIn(deviceID: deviceID, day: day, revision: next, checked: true))
            }
            snapshot.checkIns = checks
            snapshot.checkedDays = Array(Set(snapshot.checkedDays).union(importedDays))
            snapshot.counter = next
            snapshot.linkedPeerID = nil // Old backup partner ID is never trusted.
            do { try persist() }
            catch { snapshot = previous; throw error }
            publish()
        } catch {
            snapshot = previous
            for name in createdNames { try? FileManager.default.removeItem(at: photoURL(name)) }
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

    private func persist(awards: [SQLiteNotebookDatabase.PointRecord] = [],
                         updatedWish: MomentWish? = nil) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.save(snapshot, awards: awards, updatedWish: updatedWish)
    }

    private func refreshDomains() {
        guard let database else { return }
        do {
            wishes = try database.loadWishes(owner: deviceID)
            sharedWishes = try database.loadSharedWishes()
            vouchers = try database.loadVouchers()
            verifiedPair = try database.loadTrust()
        } catch {
            message = "本机生活资料读取失败：" + error.localizedDescription
        }
    }

    func saveWish(_ wish: MomentWish) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        guard wish.ownerID == deviceID else { throw MomentsDomainError.notOwner }
        guard wish.isValid else { throw MomentsDomainError.invalidWish }
        try database.saveWish(wish)
        refreshDomains()
    }

    func receiveExplicitSharedWish(_ wish: MomentWish, from sender: String) throws {
        guard let database, verifiedPair?.peerDeviceID == sender else {
            throw MomentsDomainError.identityRequired
        }
        try database.saveSharedWish(wish, expectedSender: sender)
        refreshDomains()
    }

    func exportPhotosForExplicitShare(_ memory: MemoryEntry) throws -> [String:Data] {
        guard canEdit(memory), memory.photos.count <= 5 else { throw MomentsDomainError.notOwner }
        var photos: [String:Data] = [:]
        var total = 0
        for name in memory.photos {
            guard let source = UIImage(contentsOfFile: photoURL(name).path),
                  let compressed = source.jpegData(compressionQuality: 0.50) else {
                throw NotebookError.missingImage
            }
            total += compressed.count
            guard total <= 2_500_000 else { throw NotebookError.tooLarge }
            photos[name] = compressed
        }
        return photos
    }

    /// Signed envelope and explicit human acceptance are verified by exchange coordinator.
    /// Imported peer memories keep their author; their photos are copied to new unique
    /// filenames, never overwriting one's own photos.
    func receiveExplicitSharedMemory(_ memory: MemoryEntry,
                                     photos: [String:Data], from sender: String) throws {
        guard database != nil, verifiedPair?.peerDeviceID == sender,
              memory.authorDeviceID == sender,
              memory.photos.count <= 5, memory.text.count <= 100_000,
              Set(photos.keys) == Set(memory.photos) else {
            throw MomentsDomainError.identityRequired
        }
        let oldSnapshot = snapshot
        if let previous = snapshot.entries.first(where: { $0.id == memory.id }) {
            guard previous.authorDeviceID == sender else { throw MomentsDomainError.duplicateExchange }
            guard (previous.revision ?? 0) < (memory.revision ?? 0) else { return }
        }
        var replacement = memory
        var newFiles: [String] = []
        do {
            var remap: [String:String] = [:]
            for oldName in memory.photos {
                guard let bytes = photos[oldName], bytes.count <= 1_500_000,
                      UIImage(data: bytes) != nil else { throw NotebookError.invalidSync }
                let name = UUID().uuidString + ".jpg"
                try bytes.write(to: photoURL(name), options: .atomic)
                newFiles.append(name)
                remap[oldName] = name
            }
            replacement.photos = memory.photos.compactMap { remap[$0] }
            if let index = snapshot.entries.firstIndex(where: { $0.id == memory.id }) {
                snapshot.entries[index] = replacement
            } else {
                snapshot.entries.append(replacement)
            }
            try persist()
            publish()
        } catch {
            snapshot = oldSnapshot
            for name in newFiles { try? FileManager.default.removeItem(at: photoURL(name)) }
            throw error
        }
    }

    func deleteWish(_ id: UUID) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.deleteWish(id)
        refreshDomains()
    }

    func setWishCompleted(_ id: UUID, completed: Bool) throws {
        guard var wish = wishes.first(where: { $0.id == id && $0.ownerID == deviceID }) else {
            throw MomentsDomainError.invalidWish
        }
        wish.completed = completed
        if !completed { wish.fulfilledMemoryID = nil }
        wish.updatedAt = .now
        try saveWish(wish)
    }

    func saveVoucherDraft(_ voucher: MomentVoucher) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        guard voucher.issuerID == deviceID && voucher.state == .draft else {
            throw MomentsDomainError.invalidState
        }
        if let old = vouchers.first(where: { $0.id == voucher.id }), old.state != .draft {
            throw MomentsDomainError.invalidState
        }
        try database.upsertVoucher(voucher)
        refreshDomains()
    }

    func deleteVoucherDraft(_ id: UUID) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.deleteVoucherDraft(id)
        refreshDomains()
    }

    /// Delivery coordinator calls only after verifying the real peer identity.
    func prepareVoucher(_ id: UUID, route: VoucherRoute,
                        receiverID: String, operationID: UUID) throws -> MomentVoucher {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        guard receiverID != deviceID,
              var voucher = try database.loadVoucher(id: id),
              voucher.issuerID == deviceID && voucher.state == .draft else {
            throw MomentsDomainError.invalidState
        }
        voucher.receiverID = receiverID
        voucher.route = route
        voucher.state = .sending
        voucher.deliveryOperationID = operationID
        voucher.updatedAt = .now
        try database.upsertVoucher(voucher)
        refreshDomains()
        return voucher
    }

    func confirmVoucherDelivery(_ id: UUID, operationID: UUID) throws {
        guard let database, var voucher = try database.loadVoucher(id: id),
              voucher.issuerID == deviceID, voucher.deliveryOperationID == operationID,
              voucher.state == .sending, let route = voucher.route else {
            throw MomentsDomainError.invalidState
        }
        voucher.state = route == .pool ? .pool : .usable
        voucher.updatedAt = .now
        try database.upsertVoucher(voucher)
        refreshDomains()
    }

    /// Caller must authenticate the signed peer and payload before invoking this method.
    @discardableResult
    func applyVerifiedDelivery(opID: UUID, sender: String, payloadHash: String,
                               voucher: MomentVoucher?, grant: GiftGrant?) throws -> Bool {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        let inserted = try database.receiveBatch(operationID: opID, senderID: sender,
                                                 hash: payloadHash, voucher: voucher, grant: grant)
        refreshDomains()
        return inserted
    }

    func availableDrawChances(from peerID: String) -> Int {
        guard let database else { return 0 }
        return (try? database.chanceBalance(peerID: peerID)) ?? 0
    }

    func pinVerifiedPeer(_ trust: MomentsPairTrust) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.saveVerifiedTrust(trust)
        refreshDomains()
    }

    func queueOutgoing(_ envelope: SignedGiftEnvelope,
                       preparing voucher: MomentVoucher? = nil) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        guard verifiedPair?.peerDeviceID == envelope.unsigned.recipientID,
              verifiedPair?.fingerprint == envelope.unsigned.recipientFingerprint else {
            throw MomentsDomainError.identityRequired
        }
        try database.queueOutgoing(envelope, preparing: voucher)
        refreshDomains()
    }

    func pendingOutbox() throws -> [SignedGiftEnvelope] {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.pendingOutbox()
    }

    func stageVerifiedIncoming(_ envelope: SignedGiftEnvelope) throws -> Bool {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.stageIncoming(envelope)
    }

    func pendingInbox() throws -> [SignedGiftEnvelope] {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.pendingInbox()
    }

    func acceptedInbox(for sender: String) throws -> [SignedGiftEnvelope] {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.acceptedInbox(for: sender)
    }

    func acceptedIncomingHash(_ id: UUID) throws -> String? {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.acceptedIncomingHash(opID: id)
    }

    func markIncomingAccepted(_ id: UUID, hash: String) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.markIncomingAccepted(opID: id, hash: hash)
        refreshDomains()
    }

    func acceptAuthenticatedReceipt(_ receipt: SignedGiftReceipt) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.completeOutgoing(receipt)
        refreshDomains()
    }

    func recordAuthenticatedDrawReport(_ outcome: DrawOutcome, from peer: String) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.applyDrawReport(outcome, from: peer)
        refreshDomains()
    }

    func updateVoucherState(_ id: UUID, expected: VoucherState,
                            next: VoucherState, op: UUID? = nil) throws {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        try database.updateVoucherState(id, expected: expected, next: next, operation: op)
        refreshDomains()
    }

    func localDrawReceipts() throws -> [DrawOutcome] {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        return try database.listDraws()
    }

    func drawVoucher(drawID: UUID, from peerID: String) throws -> DrawOutcome {
        guard let database else { throw SQLiteNotebookDatabase.Failure.invalidLegacy }
        let drawn = try database.drawOne(drawID: drawID, peerID: peerID)
        refreshDomains()
        return drawn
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