import Foundation
import CryptoKit
import SQLite3

/// M5-0: SQLite becomes authoritative for the existing Memories/CheckIns snapshot.
/// The old notebook.json is only a read-only migration source, never a write target.
/// This bridge preserves legacy UI while later M5 stages migrate one domain at a time.
final class SQLiteNotebookDatabase {
    enum Failure: LocalizedError {
        case open(String), sqlite(String), invalidLegacy, unsupportedLegacy, schema(String)
        var errorDescription: String? {
            switch self {
            case .open(let detail): return "无法打开本机资料数据库：" + detail
            case .sqlite(let detail): return "无法安全保存资料：" + detail
            case .invalidLegacy: return "原笔记本无法正确读取，已保留原文件；不会创建空白笔记本覆盖它。"
            case .unsupportedLegacy: return "发现不支持版本的旧笔记，原文件已保留。"
            case .schema(let detail): return "数据校验未通过：" + detail
            }
        }
    }

    struct PointRecord: Codable, Equatable {
        let eventKey: String
        let kind: String
        let delta: Int
        let day: String
    }

    private let handle: OpaquePointer
    private let photosRoot: URL
    private let deviceID: String

    private init(path: URL, photosRoot: URL, deviceID: String, useWAL: Bool) throws {
        self.photosRoot = photosRoot
        self.deviceID = deviceID
        var db: OpaquePointer?
        let code = sqlite3_open_v2(path.path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil)
        guard code == SQLITE_OK, let opened = db else {
            let error = db.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            if let db { sqlite3_close(db) }
            throw Failure.open(error)
        }
        handle = opened
        do {
            try execute("PRAGMA foreign_keys=ON")
            try execute("PRAGMA busy_timeout=4000")
            try execute(useWAL ? "PRAGMA journal_mode=WAL" : "PRAGMA journal_mode=DELETE")
            try createTables()
        } catch {
            sqlite3_close(opened)
            throw error
        }
    }

    deinit { sqlite3_close(handle) }

    /// Atomic first migration: staging database -> verified rows -> rename to authoritative file.
    /// The original JSON and Photos/ are never deleted or overwritten by this path.
    static func open(root: URL, legacyURL: URL, deviceID: String) throws -> (SQLiteNotebookDatabase, NotebookSnapshot) {
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let photos = root.appendingPathComponent("Photos", isDirectory: true)
        try fm.createDirectory(at: photos, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("moments.sqlite")
        if fm.fileExists(atPath: url.path) {
            let db = try SQLiteNotebookDatabase(path: url, photosRoot: photos, deviceID: deviceID, useWAL: true)
            try db.validateIntegrity()
            let loaded = try db.loadSnapshot()
            return (db, loaded)
        }

        let staging = root.appendingPathComponent("moments.sqlite.staging")
        // An interrupted first import cannot be trusted. It is safe to retry from untouched JSON.
        if fm.fileExists(atPath: staging.path) { try fm.removeItem(at: staging) }
        let legacy: NotebookSnapshot
        if fm.fileExists(atPath: legacyURL.path) {
            let data = try Data(contentsOf: legacyURL)
            guard let decoded = try? Self.decoder.decode(NotebookSnapshot.self, from: data) else {
                throw Failure.invalidLegacy
            }
            guard decoded.version == 1 else { throw Failure.unsupportedLegacy }
            legacy = normalized(decoded, owner: deviceID)
            // Preserve an independent known-good copy before any migration work.
            let backupURL = root.appendingPathComponent("notebook-legacy-v1.json")
            if !fm.fileExists(atPath: backupURL.path) {
                try fm.copyItem(at: legacyURL, to: backupURL)
            }
        } else {
            legacy = NotebookSnapshot()
        }

        do {
            do {
                let scratch = try SQLiteNotebookDatabase(path: staging, photosRoot: photos, deviceID: deviceID, useWAL: false)
                try scratch.save(legacy)
                try scratch.validateIntegrity()
                let roundTrip = try scratch.loadSnapshot()
                guard roundTrip.entries.count == legacy.entries.count,
                      Set(roundTrip.entries.map(\.id)) == Set(legacy.entries.map(\.id)),
                      (roundTrip.checkIns ?? []).count == (legacy.checkIns ?? []).count,
                      (roundTrip.deletions ?? []).count == (legacy.deletions ?? []).count,
                      Set(roundTrip.checkedDays) == Set(legacy.checkedDays) else {
                    throw Failure.schema("迁移前后记录或打卡数量不一致")
                }
            } // close staging connection before rename
            try fm.moveItem(at: staging, to: url)
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
        let db = try SQLiteNotebookDatabase(path: url, photosRoot: photos, deviceID: deviceID, useWAL: true)
        try db.validateIntegrity()
        return (db, try db.loadSnapshot())
    }

    private static func normalized(_ original: NotebookSnapshot, owner: String) -> NotebookSnapshot {
        var result = original
        var counter = result.counter ?? 0
        for i in result.entries.indices {
            if result.entries[i].authorDeviceID == nil {
                result.entries[i].authorDeviceID = owner
            }
            if result.entries[i].revision == nil {
                counter += 1
                result.entries[i].revision = counter
            }
        }
        var checks = result.checkIns ?? []
        for day in Set(result.checkedDays) where !checks.contains(where: { $0.deviceID == owner && $0.day == day }) {
            counter += 1
            checks.append(DeviceCheckIn(deviceID: owner, day: day, revision: counter, checked: true))
        }
        result.checkIns = checks
        result.checkedDays = Array(Set(checks.filter { $0.deviceID == owner && $0.checked }.map(\.day)))
        result.counter = counter
        // Old opaque device UUID is NOT proof of the peer's cryptographic identity.
        // Keep only in migration metadata; never auto-trust it as an authenticated partner.
        result.linkedPeerID = nil
        return result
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

    private func createTables() throws {
        try execute("""
        CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS memory (
            id TEXT PRIMARY KEY, author TEXT NOT NULL, event_day TEXT NOT NULL,
            revision INTEGER NOT NULL, payload BLOB NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_memory_day ON memory(event_day);
        CREATE TABLE IF NOT EXISTS memory_photo (
            memory_id TEXT NOT NULL, filename TEXT NOT NULL,
            sha256 TEXT, byte_count INTEGER NOT NULL, missing INTEGER NOT NULL DEFAULT 0,
            position INTEGER NOT NULL, PRIMARY KEY(memory_id, position)
        );
        CREATE TABLE IF NOT EXISTS checkin (
            actor_day TEXT PRIMARY KEY, owner TEXT NOT NULL, day TEXT NOT NULL,
            checked INTEGER NOT NULL, revision INTEGER NOT NULL, payload BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS tombstone (
            id TEXT PRIMARY KEY, author TEXT NOT NULL, revision INTEGER NOT NULL,
            payload BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS point_event (
            event_key TEXT PRIMARY KEY, owner TEXT NOT NULL,
            kind TEXT NOT NULL, delta INTEGER NOT NULL, day TEXT NOT NULL,
            CHECK(delta BETWEEN -10 AND 10)
        );
        CREATE INDEX IF NOT EXISTS idx_points_owner_day ON point_event(owner,day);
        CREATE TABLE IF NOT EXISTS wish (
            id TEXT PRIMARY KEY, owner TEXT NOT NULL, status TEXT NOT NULL, payload BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS voucher (
            id TEXT PRIMARY KEY, issuer TEXT NOT NULL, receiver TEXT,
            route TEXT, state TEXT NOT NULL, payload BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS draw_chance_grant (
            grant_id TEXT PRIMARY KEY, sender TEXT NOT NULL, receiver TEXT NOT NULL,
            quantity INTEGER NOT NULL CHECK(quantity BETWEEN 1 AND 99),
            operation_id TEXT NOT NULL UNIQUE, signature BLOB NOT NULL,
            CHECK(sender <> receiver)
        );
        CREATE TABLE IF NOT EXISTS draw_chance_spend (
            draw_id TEXT PRIMARY KEY, grant_id TEXT NOT NULL,
            slot_index INTEGER NOT NULL, receiver TEXT NOT NULL, voucher_id TEXT NOT NULL UNIQUE,
            UNIQUE(grant_id,slot_index)
        );
        CREATE TABLE IF NOT EXISTS operation_outbox (
            operation_id TEXT PRIMARY KEY, recipient TEXT NOT NULL, payload_hash TEXT NOT NULL,
            state TEXT NOT NULL, payload BLOB NOT NULL
        );
        CREATE TABLE IF NOT EXISTS operation_inbox (
            operation_id TEXT PRIMARY KEY, sender TEXT NOT NULL, payload_hash TEXT NOT NULL,
            result TEXT NOT NULL, receipt BLOB
        );
        -- Untrusted files never populate spendable grant/voucher tables.
        CREATE TABLE IF NOT EXISTS recovery_archive (
            id TEXT NOT NULL, kind TEXT NOT NULL, payload BLOB NOT NULL,
            PRIMARY KEY(id,kind)
        );
        -- Issuer-side confirmed draw facts prevent a partner from reusing a granted slot.
        CREATE TABLE IF NOT EXISTS issuer_draw_claim (
            draw_id TEXT PRIMARY KEY,
            grant_id TEXT NOT NULL, slot_index INTEGER NOT NULL,
            voucher_id TEXT NOT NULL UNIQUE,
            UNIQUE(grant_id,slot_index)
        );
        """)
        let version = try scalarText("SELECT value FROM meta WHERE key='schema_version'")
        if version == nil {
            try execute("INSERT INTO meta(key,value) VALUES('schema_version','1')")
        } else if version != "1" {
            throw Failure.schema("数据库版本不受支持")
        }
    }

    func validateIntegrity() throws {
        guard try scalarText("PRAGMA integrity_check") == "ok" else {
            throw Failure.schema("SQLite 完整性校验未通过")
        }
    }

    func loadSnapshot() throws -> NotebookSnapshot {
        var result = NotebookSnapshot()
        result.entries = try blobs("SELECT payload FROM memory ORDER BY event_day DESC")
            .map { try Self.decoder.decode(MemoryEntry.self, from: $0) }
        result.checkIns = try blobs("SELECT payload FROM checkin")
            .map { try Self.decoder.decode(DeviceCheckIn.self, from: $0) }
        result.deletions = try blobs("SELECT payload FROM tombstone")
            .map { try Self.decoder.decode(DeletedMemory.self, from: $0) }
        result.checkedDays = (result.checkIns ?? []).filter {
            $0.deviceID == deviceID && $0.checked
        }.map(\.day)
        result.counter = Int(try scalarText("SELECT value FROM meta WHERE key='counter'") ?? "0") ?? 0
        // Legacy linkage never becomes a trusted pairing automatically.
        result.linkedPeerID = nil
        return result
    }

    /// Transitional compatibility writer; serialised by @MainActor NotebookStore.
    /// The memory/check-in snapshot and awarded point events commit together or roll back.
    func save(_ snapshot: NotebookSnapshot, awards: [PointRecord] = [], updatedWish: MomentWish? = nil,
              importedWishes: [MomentWish] = [], importedSharedWishes: [MomentWish] = [],
              importedDrafts: [MomentVoucher] = [],
              archivedVouchers: [MomentVoucher] = [], archivedGrants: [GiftGrant] = [],
              archivedDraws: [DrawOutcome] = []) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            try execute("DELETE FROM memory_photo")
            try execute("DELETE FROM memory")
            try execute("DELETE FROM checkin")
            try execute("DELETE FROM tombstone")

            for memory in snapshot.entries {
                let data = try Self.encoder.encode(memory)
                let day = Calendar.current.notebookDayKey(memory.date)
                try execute("INSERT INTO memory(id,author,event_day,revision,payload) VALUES(?,?,?,?,?)",
                            [.text(memory.id.uuidString), .text(memory.authorDeviceID ?? deviceID),
                             .text(day), .integer(Int64(memory.revision ?? 0)), .blob(data)])
                for (index, filename) in memory.photos.enumerated() {
                    let url = photosRoot.appendingPathComponent((filename as NSString).lastPathComponent)
                    let bytes = try? Data(contentsOf: url)
                    let digest = bytes.map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
                    try execute("INSERT INTO memory_photo(memory_id,filename,sha256,byte_count,missing,position) VALUES(?,?,?,?,?,?)",
                                [.text(memory.id.uuidString), .text(filename), .text(digest ?? ""),
                                 .integer(Int64(bytes?.count ?? 0)), .integer(bytes == nil ? 1 : 0),
                                 .integer(Int64(index))])
                }
            }
            for check in snapshot.checkIns ?? [] {
                let data = try Self.encoder.encode(check)
                try execute("INSERT INTO checkin(actor_day,owner,day,checked,revision,payload) VALUES(?,?,?,?,?,?)",
                            [.text(check.key), .text(check.deviceID), .text(check.day),
                             .integer(check.checked ? 1 : 0), .integer(Int64(check.revision)), .blob(data)])
            }
            for marker in snapshot.deletions ?? [] {
                try execute("INSERT INTO tombstone(id,author,revision,payload) VALUES(?,?,?,?)",
                            [.text(marker.id.uuidString), .text(marker.authorDeviceID),
                             .integer(Int64(marker.revision)), .blob(try Self.encoder.encode(marker))])
            }
            try execute("INSERT OR REPLACE INTO meta(key,value) VALUES('counter',?)",
                        [.text(String(snapshot.counter ?? 0))])
            for award in awards {
                guard (-10...10).contains(award.delta) else { throw Failure.schema("非法积分变动") }
                try execute("INSERT OR IGNORE INTO point_event(event_key,owner,kind,delta,day) VALUES(?,?,?,?,?)",
                            [.text(award.eventKey), .text(deviceID), .text(award.kind),
                             .integer(Int64(award.delta)), .text(award.day)])
            }
            if let updatedWish { try saveWish(updatedWish) }
            for wish in importedWishes {
                guard wish.ownerID == deviceID, wish.isValid else { throw Failure.schema("备份心愿归属无效") }
                try execute("""
                    INSERT OR IGNORE INTO wish(id,owner,status,payload) VALUES(?,?,?,?)
                    """, [.text(wish.id.uuidString), .text(deviceID),
                          .text(wish.completed ? "done" : "wanted"),
                          .blob(try Self.encoder.encode(wish))])
            }
            for wish in importedSharedWishes {
                guard wish.ownerID != deviceID, UUID(uuidString: wish.ownerID) != nil,
                      wish.isValid else { throw Failure.schema("共享心愿归属无效") }
                try execute("""
                    INSERT OR IGNORE INTO wish(id,owner,status,payload) VALUES(?,?,?,?)
                    """, [.text(wish.id.uuidString), .text(wish.ownerID),
                          .text(wish.completed ? "done" : "wanted"),
                          .blob(try Self.encoder.encode(wish))])
            }
            for coupon in importedDrafts {
                guard coupon.issuerID == deviceID, coupon.state == .draft,
                      coupon.route == nil, coupon.receiverID == nil,
                      coupon.isValid else { throw Failure.schema("备份草稿券状态无效") }
                try execute("""
                    INSERT OR IGNORE INTO voucher(id,issuer,receiver,route,state,payload)
                    VALUES(?,?,NULL,NULL,'draft',?)
                    """, [.text(coupon.id.uuidString), .text(deviceID),
                          .blob(try Self.encoder.encode(coupon))])
            }
            for voucher in archivedVouchers {
                try archive(kind: "voucher", id: voucher.id.uuidString, value: voucher)
            }
            for grant in archivedGrants {
                try archive(kind: "grant", id: grant.id.uuidString, value: grant)
            }
            for draw in archivedDraws {
                try archive(kind: "draw", id: draw.drawID.uuidString, value: draw)
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func archive<T: Encodable>(kind: String, id: String, value: T) throws {
        try execute("INSERT OR IGNORE INTO recovery_archive(id,kind,payload) VALUES(?,?,?)",
                    [.text(id), .text(kind), .blob(try Self.encoder.encode(value))])
    }

    func archivedEntitlementCount() throws -> Int {
        Int(try scalarText("SELECT COUNT(*) FROM recovery_archive") ?? "0") ?? 0
    }

    func exportGrants() throws -> [GiftGrant] {
        var all: [GiftGrant] = []
        try query("SELECT grant_id,sender,receiver,quantity,operation_id,signature FROM draw_chance_grant") { stmt in
            guard let idText = sqlite3_column_text(stmt,0),
                  let sender = sqlite3_column_text(stmt,1),
                  let receiver = sqlite3_column_text(stmt,2),
                  let opText = sqlite3_column_text(stmt,4),
                  let signature = sqlite3_column_blob(stmt,5),
                  let id = UUID(uuidString: String(cString:idText)),
                  let opID = UUID(uuidString:String(cString:opText)) else {
                throw Failure.schema("机会账本存在无效标识")
            }
            let sig = Data(bytes: signature, count: Int(sqlite3_column_bytes(stmt,5)))
            all.append(GiftGrant(id:id, senderID:String(cString:sender),
                                 receiverID:String(cString:receiver),
                                 quantity:Int(sqlite3_column_int(stmt,3)),
                                 operationID:opID, signature:sig))
        }
        return all
    }

    func exportRecoveryArchive<T: Decodable>(kind: String, as type: T.Type) throws -> [T] {
        var records: [T] = []
        try query("SELECT payload FROM recovery_archive WHERE kind=?", [.text(kind)]) { stmt in
            guard let ptr = sqlite3_column_blob(stmt,0) else {
                throw Failure.schema("备份恢复归档有无效内容")
            }
            let data = Data(bytes:ptr,count:Int(sqlite3_column_bytes(stmt,0)))
            records.append(try Self.decoder.decode(T.self,from:data))
        }
        return records
    }

    func pointBalance() throws -> Int {
        Int(try scalarText("SELECT COALESCE(SUM(delta),0) FROM point_event WHERE owner=?",
                           [.text(deviceID)]) ?? "0") ?? 0
    }

    func pointEvents() throws -> [PointRecord] {
        var output: [PointRecord] = []
        try query("SELECT event_key,kind,delta,day FROM point_event WHERE owner=? ORDER BY day DESC,event_key DESC",
                  [.text(deviceID)]) { stmt in
            let key = String(cString: sqlite3_column_text(stmt, 0))
            let kind = String(cString: sqlite3_column_text(stmt, 1))
            let amount = Int(sqlite3_column_int(stmt, 2))
            let day = String(cString: sqlite3_column_text(stmt, 3))
            output.append(PointRecord(eventKey: key, kind: kind, delta: amount, day: day))
        }
        return output
    }

    func hasPointAward(_ key: String) throws -> Bool {
        try scalarText("SELECT event_key FROM point_event WHERE event_key=?", [.text(key)]) != nil
    }

    /// Used only to preserve original legacy provenance for explicit future re-pairing.
    func preserveLegacyPeerID(_ peer: String?) throws {
        guard let peer else { return }
        try execute("INSERT OR IGNORE INTO meta(key,value) VALUES('legacy_peer_id',?)", [.text(peer)])
    }

    private enum Value {
        case text(String), integer(Int64), blob(Data)
    }

    private func bind(_ stmt: OpaquePointer, _ values: [Value]) throws {
        for (i, value) in values.enumerated() {
            let index = Int32(i + 1)
            let result: Int32
            switch value {
            case .text(let string):
                result = string.withCString { ptr in
                    sqlite3_bind_text(stmt, index, ptr, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
                }
            case .integer(let number):
                result = sqlite3_bind_int64(stmt, index, number)
            case .blob(let data):
                result = data.withUnsafeBytes { bytes in
                    sqlite3_bind_blob(stmt, index, bytes.baseAddress, Int32(bytes.count),
                                      unsafeBitCast(-1, to: sqlite3_destructor_type.self))
                }
            }
            guard result == SQLITE_OK else { throw Failure.sqlite(message()) }
        }
    }

    private func query(_ sql: String, _ parameters: [Value] = [],
                       callback: (OpaquePointer) throws -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let statement = stmt else {
            throw Failure.sqlite(message())
        }
        defer { sqlite3_finalize(statement) }
        try bind(statement, parameters)
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { break }
            guard code == SQLITE_ROW else { throw Failure.sqlite(message()) }
            try callback(statement)
        }
    }

    private func execute(_ sql: String, _ parameters: [Value] = []) throws {
        if parameters.isEmpty && sql.contains(";") && sql.contains("CREATE TABLE") {
            var err: UnsafeMutablePointer<CChar>?
            let result = sqlite3_exec(handle, sql, nil, nil, &err)
            defer { if let err { sqlite3_free(err) } }
            guard result == SQLITE_OK else {
                throw Failure.sqlite(err.map { String(cString: $0) } ?? message())
            }
            return
        }
        try query(sql, parameters) { _ in }
    }

    private func blobs(_ sql: String, _ params: [Value] = []) throws -> [Data] {
        var result: [Data] = []
        try query(sql, params) { stmt in
            guard let pointer = sqlite3_column_blob(stmt, 0) else {
                throw Failure.schema("缺少内容数据")
            }
            let length = Int(sqlite3_column_bytes(stmt, 0))
            result.append(Data(bytes: pointer, count: length))
        }
        return result
    }

    private func scalarText(_ sql: String, _ values: [Value] = []) throws -> String? {
        var value: String?
        try query(sql, values) { stmt in
            if let pointer = sqlite3_column_text(stmt, 0) {
                value = String(cString: pointer)
            }
        }
        return value
    }

    private func message() -> String {
        String(cString: sqlite3_errmsg(handle))
    }
}


// MARK: - V7 domain repositories and transactional draw engine

extension SQLiteNotebookDatabase {
    func loadWishes(owner: String) throws -> [MomentWish] {
        var result: [MomentWish] = []
        try query("SELECT payload FROM wish WHERE owner=?", [.text(owner)]) { statement in
            guard let ptr = sqlite3_column_blob(statement, 0) else { return }
            let bytes = Int(sqlite3_column_bytes(statement, 0))
            let data = Data(bytes: ptr, count: bytes)
            result.append(try Self.decoder.decode(MomentWish.self, from: data))
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveWish(_ wish: MomentWish) throws {
        guard wish.isValid else { throw MomentsDomainError.invalidWish }
        guard wish.ownerID == deviceID else { throw MomentsDomainError.notOwner }
        let payload = try Self.encoder.encode(wish)
        try execute("""
            INSERT INTO wish(id,owner,status,payload) VALUES(?,?,?,?)
            ON CONFLICT(id) DO UPDATE SET status=excluded.status,payload=excluded.payload
            WHERE wish.owner=excluded.owner
            """, [.text(wish.id.uuidString), .text(wish.ownerID),
                  .text(wish.completed ? "done" : "wanted"), .blob(payload)])
    }

    func loadSharedWishes() throws -> [MomentWish] {
        var result: [MomentWish] = []
        try query("SELECT payload FROM wish WHERE owner!=?", [.text(deviceID)]) { statement in
            guard let ptr = sqlite3_column_blob(statement, 0) else { return }
            let data = Data(bytes: ptr, count: Int(sqlite3_column_bytes(statement, 0)))
            result.append(try Self.decoder.decode(MomentWish.self, from: data))
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveSharedWish(_ wish: MomentWish, expectedSender: String) throws {
        guard wish.ownerID == expectedSender, expectedSender != deviceID,
              wish.isValid else { throw MomentsDomainError.identityRequired }
        if let old = try scalarText("SELECT owner FROM wish WHERE id=?",
                                     [.text(wish.id.uuidString)]),
           old != expectedSender { throw MomentsDomainError.duplicateExchange }
        try execute("""
            INSERT INTO wish(id,owner,status,payload) VALUES(?,?,?,?)
            ON CONFLICT(id) DO UPDATE SET status=excluded.status,payload=excluded.payload
            WHERE wish.owner=excluded.owner
            """, [.text(wish.id.uuidString), .text(expectedSender),
                  .text(wish.completed ? "done" : "wanted"),
                  .blob(try Self.encoder.encode(wish))])
    }

    func deleteWish(_ id: UUID) throws {
        try execute("DELETE FROM wish WHERE id=? AND owner=?",
                    [.text(id.uuidString), .text(deviceID)])
    }

    func loadVouchers() throws -> [MomentVoucher] {
        var result: [MomentVoucher] = []
        try query("SELECT payload FROM voucher WHERE issuer=? OR receiver=?",
                  [.text(deviceID), .text(deviceID)]) { statement in
            guard let ptr = sqlite3_column_blob(statement, 0) else { return }
            let len = Int(sqlite3_column_bytes(statement, 0))
            result.append(try Self.decoder.decode(MomentVoucher.self,
                                                   from: Data(bytes: ptr, count: len)))
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    func loadVoucher(id: UUID) throws -> MomentVoucher? {
        var record: MomentVoucher?
        try query("SELECT payload FROM voucher WHERE id=?", [.text(id.uuidString)]) { stmt in
            guard let ptr = sqlite3_column_blob(stmt, 0) else { return }
            record = try Self.decoder.decode(MomentVoucher.self,
                                             from: Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0))))
        }
        return record
    }

    func upsertVoucher(_ voucher: MomentVoucher) throws {
        guard voucher.isValid else { throw MomentsDomainError.invalidVoucher }
        guard voucher.issuerID == deviceID || voucher.receiverID == deviceID else {
            throw MomentsDomainError.notOwner
        }
        try writeVoucher(voucher)
    }

    private func writeVoucher(_ voucher: MomentVoucher) throws {
        let payload = try Self.encoder.encode(voucher)
        try execute("""
            INSERT INTO voucher(id,issuer,receiver,route,state,payload) VALUES(?,?,?,?,?,?)
            ON CONFLICT(id) DO UPDATE SET route=excluded.route,state=excluded.state,payload=excluded.payload
            WHERE voucher.issuer=excluded.issuer
            """, [.text(voucher.id.uuidString), .text(voucher.issuerID),
                  .text(voucher.receiverID ?? ""), .text(voucher.route?.rawValue ?? ""),
                  .text(voucher.state.rawValue), .blob(payload)])
    }

    func deleteVoucherDraft(_ id: UUID) throws {
        guard let voucher = try loadVoucher(id: id), voucher.issuerID == deviceID,
              voucher.state == .draft else { throw MomentsDomainError.invalidState }
        try execute("DELETE FROM voucher WHERE id=?", [.text(id.uuidString)])
    }

    func chanceBalance(peerID: String) throws -> Int {
        let granted = Int(try scalarText("""
            SELECT COALESCE(SUM(quantity),0) FROM draw_chance_grant
            WHERE receiver=? AND sender=?
            """, [.text(deviceID), .text(peerID)]) ?? "0") ?? 0
        let spent = Int(try scalarText("""
            SELECT COUNT(*) FROM draw_chance_spend s
            JOIN draw_chance_grant g ON s.grant_id=g.grant_id
            WHERE s.receiver=? AND g.sender=?
            """, [.text(deviceID), .text(peerID)]) ?? "0") ?? 0
        return max(0, granted - spent)
    }

    func receiveBatch(operationID: UUID, senderID: String, hash: String,
                      voucher: MomentVoucher?, grant: GiftGrant?) throws -> Bool {
        guard senderID != deviceID, !hash.isEmpty else { throw MomentsDomainError.identityRequired }
        if let recorded = try scalarText(
            "SELECT payload_hash FROM operation_inbox WHERE operation_id=?",
            [.text(operationID.uuidString)]) {
            guard recorded == hash else { throw MomentsDomainError.duplicateExchange }
            let state = try scalarText("SELECT result FROM operation_inbox WHERE operation_id=?",
                                       [.text(operationID.uuidString)])
            if state == "accepted" { return false }
            guard state == "pending" else { throw MomentsDomainError.duplicateExchange }
        }
        if let voucher {
            // A voucher has a single issuance identity. A new operation may not
            // re-deliver a voucher that was already received/drawn/redeemed.
            guard try loadVoucher(id: voucher.id) == nil else {
                throw MomentsDomainError.duplicateExchange
            }
            guard voucher.issuerID == senderID, voucher.receiverID == deviceID,
                  voucher.state == .pool || voucher.state == .usable,
                  voucher.route != nil, voucher.isValid else {
                throw MomentsDomainError.invalidVoucher
            }
        }
        if let grant {
            guard grant.senderID == senderID, grant.receiverID == deviceID,
                  grant.operationID == operationID,
                  (1...99).contains(grant.quantity), !grant.signature.isEmpty else {
                throw MomentsDomainError.duplicateExchange
            }
        }
        try execute("BEGIN IMMEDIATE")
        do {
            if let voucher { try writeVoucher(voucher) }
            if let grant {
                try execute("""
                    INSERT INTO draw_chance_grant(grant_id,sender,receiver,quantity,operation_id,signature)
                    VALUES(?,?,?,?,?,?)
                    """, [.text(grant.id.uuidString), .text(grant.senderID),
                          .text(grant.receiverID), .integer(Int64(grant.quantity)),
                          .text(operationID.uuidString), .blob(grant.signature)])
            }
            try execute("""
                INSERT INTO operation_inbox(operation_id,sender,payload_hash,result)
                VALUES(?,?,?,'accepted')
                ON CONFLICT(operation_id) DO UPDATE SET result='accepted'
                WHERE operation_inbox.payload_hash=excluded.payload_hash
                """, [.text(operationID.uuidString), .text(senderID), .text(hash)])
            try execute("COMMIT")
            return true
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Exact-once local draw. A confirmed, previously received pool voucher and one
    /// grant slot must both exist. A failed transaction never consumes either.
    func drawOne(drawID: UUID = UUID(), peerID: String,
                 chooseIndex: (Int) -> Int = { Int.random(in: 0..<$0) }) throws -> DrawOutcome {
        if let old = try existingDraw(drawID: drawID) { return old }
        guard try scalarText("SELECT value FROM meta WHERE key='recovery_locked'") != "1" else {
            throw MomentsDomainError.recoveryLocked
        }

        var vouchers: [MomentVoucher] = []
        try query("SELECT payload FROM voucher WHERE receiver=? AND issuer=? AND state='pool'",
                  [.text(deviceID), .text(peerID)]) { stmt in
            guard let ptr = sqlite3_column_blob(stmt, 0) else { return }
            let voucher = try Self.decoder.decode(MomentVoucher.self,
                        from: Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0))))
            if voucher.state == .pool && voucher.route == .pool && voucher.receiverID == deviceID {
                vouchers.append(voucher)
            }
        }
        guard !vouchers.isEmpty else { throw MomentsDomainError.emptyPool }
        vouchers.sort { $0.id.uuidString < $1.id.uuidString }

        // Stable slot allocation across overlapping grants.
        var available: [(grant: UUID, slot: Int)] = []
        try query("""
            SELECT grant_id,quantity FROM draw_chance_grant
            WHERE receiver=? AND sender=? ORDER BY grant_id ASC
            """, [.text(deviceID), .text(peerID)]) { stmt in
            let grant = String(cString: sqlite3_column_text(stmt, 0))
            guard let grantID = UUID(uuidString: grant) else { return }
            let count = Int(sqlite3_column_int(stmt, 1))
            for slot in 0..<count { available.append((grantID,slot)) }
        }
        let occupied: Set<String> = try {
            var set = Set<String>()
            try query("SELECT grant_id,slot_index FROM draw_chance_spend WHERE receiver=?",
                      [.text(deviceID)]) { stmt in
                let grant = String(cString: sqlite3_column_text(stmt, 0))
                let slot = sqlite3_column_int(stmt, 1)
                set.insert(grant + ":" + String(slot))
            }
            return set
        }()
        guard let slot = available.first(where: {
            !occupied.contains($0.grant.uuidString + ":" + String($0.slot))
        }) else { throw MomentsDomainError.noDrawChances }

        let selectedIndex = chooseIndex(vouchers.count)
        guard vouchers.indices.contains(selectedIndex) else { throw MomentsDomainError.outOfRange }
        var selected = vouchers[selectedIndex]
        selected.state = .usable
        selected.claimOperationID = drawID
        selected.updatedAt = .now
        try execute("BEGIN IMMEDIATE")
        do {
            // Changing voucher status in this same transaction is crucial.
            try execute("""
                INSERT INTO draw_chance_spend(draw_id,grant_id,slot_index,receiver,voucher_id)
                VALUES(?,?,?,?,?)
                """, [.text(drawID.uuidString), .text(slot.grant.uuidString),
                      .integer(Int64(slot.slot)), .text(deviceID),
                      .text(selected.id.uuidString)])
            try writeVoucher(selected)
            try execute("COMMIT")
            return DrawOutcome(drawID: drawID, grantID: slot.grant,
                               slotIndex: slot.slot, voucherID: selected.id)
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func existingDraw(drawID: UUID) throws -> DrawOutcome? {
        var old: DrawOutcome?
        try query("""
            SELECT grant_id,slot_index,voucher_id FROM draw_chance_spend WHERE draw_id=?
            """, [.text(drawID.uuidString)]) { statement in
            guard let grant = sqlite3_column_text(statement, 0),
                  let voucher = sqlite3_column_text(statement, 2),
                  let grantID = UUID(uuidString: String(cString: grant)),
                  let voucherID = UUID(uuidString: String(cString: voucher)) else { return }
            old = DrawOutcome(drawID: drawID, grantID: grantID,
                              slotIndex: Int(sqlite3_column_int(statement, 1)),
                              voucherID: voucherID)
        }
        return old
    }

    func lockEntitlementsAfterRecovery() throws {
        try execute("INSERT OR REPLACE INTO meta(key,value) VALUES('recovery_locked','1')")
    }

    func completeVerifiedRecovery() throws {
        try execute("INSERT OR REPLACE INTO meta(key,value) VALUES('recovery_locked','0')")
    }
}


// MARK: - Trusted peer identity and durable offline exchange journal

extension SQLiteNotebookDatabase {
    func loadTrust() throws -> MomentsPairTrust? {
        guard let encoded = try scalarText("SELECT value FROM meta WHERE key='verified_pair'"),
              let bytes = Data(base64Encoded: encoded) else { return nil }
        return try MomentsWireCodec.decoder.decode(MomentsPairTrust.self, from: bytes)
    }

    func saveVerifiedTrust(_ pair: MomentsPairTrust) throws {
        guard UUID(uuidString: pair.peerDeviceID) != nil,
              pair.fingerprint == MomentsSigningIdentity.fingerprint(pair.publicKey),
              pair.peerDeviceID != deviceID, pair.epoch >= 1 else {
            throw MomentsDomainError.identityRequired
        }
        if let previous = try loadTrust(), previous.fingerprint != pair.fingerprint {
            // Partner replacement requires a separate explicit re-pair/recovery flow.
            throw MomentsDomainError.identityRequired
        }
        let bytes = try MomentsWireCodec.encoder.encode(pair)
        try execute("INSERT OR REPLACE INTO meta(key,value) VALUES('verified_pair',?)",
                    [.text(bytes.base64EncodedString())])
    }

    func queueOutgoing(_ envelope: SignedGiftEnvelope,
                       preparing voucher: MomentVoucher? = nil,
                       completingIncoming: (UUID,String)? = nil) throws {
        let op = envelope.unsigned
        guard op.senderID == deviceID,
              op.operationID.uuidString.count > 0 else {
            throw MomentsDomainError.identityRequired
        }
        let bytes = try MomentsWireCodec.encoder.encode(envelope)
        guard bytes.count <= 3_000_000 else { throw MomentsDomainError.outOfRange }
        try execute("BEGIN IMMEDIATE")
        do {
            if let voucher {
                let sending = voucher.issuerID == deviceID &&
                    voucher.deliveryOperationID == op.operationID && voucher.state == .sending
                let redemption = voucher.redemptionOperationID == op.operationID &&
                    (voucher.state == .pendingRedemption || voucher.state == .awaitingReceipt)
                guard sending || redemption else { throw MomentsDomainError.invalidState }
                try writeVoucher(voucher)
            }
            try execute("""
                INSERT INTO operation_outbox(operation_id,recipient,payload_hash,state,payload)
                VALUES(?,?,?,'pending',?)
                """, [.text(op.operationID.uuidString), .text(op.recipientID),
                      .text(envelope.payloadHash), .blob(bytes)])
            if let completed = completingIncoming {
                try execute("""
                    UPDATE operation_inbox SET result='accepted'
                    WHERE operation_id=? AND payload_hash=? AND result='pending'
                    """, [.text(completed.0.uuidString), .text(completed.1)])
                guard sqlite3_changes(handle) == 1 else {
                    throw MomentsDomainError.duplicateExchange
                }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Includes accepted items: an ACKed draw report must not be recreated
    /// after restart, or a duplicate operation_id blocks reconnection flushing.
    func hasOutgoingOperation(_ id: UUID) throws -> Bool {
        try scalarText("SELECT operation_id FROM operation_outbox WHERE operation_id=?",
                       [.text(id.uuidString)]) != nil
    }

    func pendingOutbox() throws -> [SignedGiftEnvelope] {
        var result: [SignedGiftEnvelope] = []
        try query("SELECT payload FROM operation_outbox WHERE state!='accepted' ORDER BY rowid") { stmt in
            guard let ptr = sqlite3_column_blob(stmt, 0) else { return }
            let data = Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0)))
            result.append(try MomentsWireCodec.decoder.decode(SignedGiftEnvelope.self, from: data))
        }
        return result
    }

    func completeOutgoing(_ receipt: SignedGiftReceipt) throws {
        let id = receipt.body.operationID
        let hash = try scalarText("SELECT payload_hash FROM operation_outbox WHERE operation_id=?",
                                  [.text(id.uuidString)])
        guard hash == receipt.body.payloadHash, receipt.body.status == "accepted" else {
            throw MomentsDomainError.duplicateExchange
        }
        try execute("BEGIN IMMEDIATE")
        do {
            try execute("UPDATE operation_outbox SET state='accepted' WHERE operation_id=?",
                        [.text(id.uuidString)])
            var vouchers = try loadVouchers()
            if let position = vouchers.firstIndex(where: {
                $0.issuerID == deviceID && $0.deliveryOperationID == id && $0.state == .sending
            }) {
                vouchers[position].state = vouchers[position].route == .pool ? .pool : .usable
                vouchers[position].updatedAt = .now
                try writeVoucher(vouchers[position])
            }
            // A signed receipt of RedemptionApproval proves the recipient has
            // applied it, so issuer may finally display "redeemed".
            let envelopes = try pendingOutboxByID(id)
            if envelopes?.unsigned.payload.kind == .redeemApproval,
               let voucherID = envelopes?.unsigned.payload.voucherID,
               var voucher = try loadVoucher(id: voucherID),
               voucher.issuerID == deviceID && voucher.state == .awaitingReceipt {
                voucher.state = .redeemed
                voucher.updatedAt = .now
                try writeVoucher(voucher)
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func pendingOutboxByID(_ id: UUID) throws -> SignedGiftEnvelope? {
        var value: SignedGiftEnvelope?
        try query("SELECT payload FROM operation_outbox WHERE operation_id=?",
                  [.text(id.uuidString)]) { stmt in
            guard let ptr = sqlite3_column_blob(stmt, 0) else { return }
            value = try MomentsWireCodec.decoder.decode(SignedGiftEnvelope.self,
                           from: Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0))))
        }
        return value
    }

    /// Signed envelope already validated by the coordinator. UI acceptance is separate.
    func stageIncoming(_ envelope: SignedGiftEnvelope) throws -> Bool {
        let unsigned = envelope.unsigned
        guard unsigned.recipientID == deviceID else { throw MomentsDomainError.identityRequired }
        if let existing = try scalarText("SELECT payload_hash FROM operation_inbox WHERE operation_id=?",
                                         [.text(unsigned.operationID.uuidString)]) {
            guard existing == envelope.payloadHash else { throw MomentsDomainError.duplicateExchange }
            return false
        }
        let bytes = try MomentsWireCodec.encoder.encode(envelope)
        guard bytes.count <= 3_000_000 else { throw MomentsDomainError.outOfRange }
        try execute("""
            INSERT INTO operation_inbox(operation_id,sender,payload_hash,result,receipt)
            VALUES(?,?,?,'pending',?)
            """, [.text(unsigned.operationID.uuidString), .text(unsigned.senderID),
                  .text(envelope.payloadHash), .blob(bytes)])
        return true
    }

    func pendingInbox() throws -> [SignedGiftEnvelope] {
        var result: [SignedGiftEnvelope] = []
        try query("SELECT receipt FROM operation_inbox WHERE result='pending' ORDER BY rowid") { stmt in
            guard let ptr = sqlite3_column_blob(stmt, 0) else { return }
            let data = Data(bytes: ptr, count: Int(sqlite3_column_bytes(stmt, 0)))
            result.append(try MomentsWireCodec.decoder.decode(SignedGiftEnvelope.self, from: data))
        }
        return result
    }

    func acceptedInbox(for sender: String) throws -> [SignedGiftEnvelope] {
        var result: [SignedGiftEnvelope] = []
        try query("""
            SELECT receipt FROM operation_inbox
            WHERE result='accepted' AND sender=? ORDER BY rowid DESC LIMIT 200
            """, [.text(sender)]) { statement in
            guard let pointer = sqlite3_column_blob(statement, 0) else { return }
            let data = Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, 0)))
            result.append(try MomentsWireCodec.decoder.decode(SignedGiftEnvelope.self, from: data))
        }
        return result
    }

    func acceptedIncomingHash(opID: UUID) throws -> String? {
        try scalarText("""
            SELECT payload_hash FROM operation_inbox WHERE operation_id=? AND result='accepted'
            """, [.text(opID.uuidString)])
    }

    func markIncomingAccepted(opID: UUID, hash: String) throws {
        try execute("""
            UPDATE operation_inbox SET result='accepted' WHERE operation_id=? AND payload_hash=?
            """, [.text(opID.uuidString), .text(hash)])
    }

    /// Signed, peer-authenticated draw report; it only updates issuer's view.
    /// Does not move receiver's chance balance or give issuer any control of draw.
    func applyDrawReport(_ outcome: DrawOutcome, from peer: String) throws {
        guard peer != deviceID,
              var voucher = try loadVoucher(id: outcome.voucherID),
              voucher.issuerID == deviceID, voucher.receiverID == peer,
              voucher.route == .pool else { throw MomentsDomainError.invalidState }

        // A valid draw MUST spend a slot this issuer actually granted to that
        // particular peer. The issuer has its own signed original in the outbox;
        // this is not inferred from receiver-controlled message fields.
        let originals = try blobs("SELECT payload FROM operation_outbox WHERE recipient=?",
                                  [.text(peer)])
        var issuedCount: Int?
        for bytes in originals {
            let original = try MomentsWireCodec.decoder.decode(SignedGiftEnvelope.self, from: bytes)
            if let grant = original.unsigned.payload.grant,
               grant.id == outcome.grantID,
               grant.senderID == deviceID, grant.receiverID == peer {
                issuedCount = grant.quantity
                break
            }
        }
        guard let issuedCount, outcome.slotIndex >= 0, outcome.slotIndex < issuedCount else {
            throw MomentsDomainError.duplicateExchange
        }

        if let existingVoucher = try scalarText(
            "SELECT voucher_id FROM issuer_draw_claim WHERE draw_id=?",
            [.text(outcome.drawID.uuidString)]) {
            guard existingVoucher == outcome.voucherID.uuidString,
                  voucher.claimOperationID == outcome.drawID else {
                throw MomentsDomainError.duplicateExchange
            }
            return
        }
        guard voucher.claimOperationID == nil,
              voucher.state == .pool || voucher.state == .sending else {
            throw MomentsDomainError.duplicateExchange
        }
        voucher.claimOperationID = outcome.drawID
        voucher.state = .usable
        voucher.updatedAt = .now
        try execute("BEGIN IMMEDIATE")
        do {
            try execute("""
                INSERT INTO issuer_draw_claim(draw_id,grant_id,slot_index,voucher_id)
                VALUES(?,?,?,?)
                """, [.text(outcome.drawID.uuidString), .text(outcome.grantID.uuidString),
                      .integer(Int64(outcome.slotIndex)), .text(outcome.voucherID.uuidString)])
            try writeVoucher(voucher)
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Applies a signed issuer approval to the recipient's coupon and the inbox
    /// in ONE SQLite transaction. If the app crashes before sending its ACK,
    /// a repeated approval finds the already-accepted inbox item.
    @discardableResult
    func applyRedemptionApproval(_ envelope: SignedGiftEnvelope) throws -> Bool {
        let op = envelope.unsigned
        guard op.recipientID == deviceID,
              op.payload.kind == .redeemApproval,
              let voucherID = op.payload.voucherID else {
            throw MomentsDomainError.invalidState
        }
        if let existing = try acceptedIncomingHash(opID:op.operationID) {
            guard existing == envelope.payloadHash else {
                throw MomentsDomainError.duplicateExchange
            }
            return false
        }
        guard var voucher = try loadVoucher(id:voucherID),
              voucher.receiverID == deviceID, voucher.issuerID == op.senderID,
              voucher.state == .pendingRedemption,
              voucher.redemptionOperationID == op.payload.redemptionRequestID else {
            throw MomentsDomainError.invalidState
        }
        voucher.state = .redeemed
        voucher.updatedAt = .now
        try execute("BEGIN IMMEDIATE")
        do {
            _ = try stageIncoming(envelope)
            try writeVoucher(voucher)
            try markIncomingAccepted(opID:op.operationID, hash:envelope.payloadHash)
            try execute("COMMIT")
            return true
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func updateVoucherState(_ id: UUID, expected: VoucherState,
                            next: VoucherState, operation: UUID?) throws {
        guard var voucher = try loadVoucher(id: id),
              voucher.state == expected else {
            throw MomentsDomainError.invalidState
        }
        voucher.state = next
        voucher.updatedAt = .now
        if let operation { voucher.redemptionOperationID = operation }
        try writeVoucher(voucher)
    }

    func listDraws() throws -> [DrawOutcome] {
        var list: [DrawOutcome] = []
        try query("SELECT draw_id,grant_id,slot_index,voucher_id FROM draw_chance_spend") { st in
            guard let a = sqlite3_column_text(st,0), let b = sqlite3_column_text(st,1),
                  let d = sqlite3_column_text(st,3),
                  let draw = UUID(uuidString: String(cString:a)),
                  let grant = UUID(uuidString: String(cString:b)),
                  let voucher = UUID(uuidString: String(cString:d)) else { return }
            list.append(DrawOutcome(drawID: draw, grantID: grant,
                                    slotIndex: Int(sqlite3_column_int(st,2)),
                                    voucherID: voucher))
        }
        return list
    }
}


// MARK: - V8.1 journal staging integration
// Explicit opt-in only. Not called at startup or by existing V7 UI.
// The old connection, point ledger and wish transaction are reused.
// Caller must serialize on NotebookStore's main actor; do not retain repo.
extension SQLiteNotebookDatabase {
    func withJournalRepository<T>(_ body: (JournalRepository, JournalMediaStore) throws -> T) throws -> T {
        let media = JournalMediaStore(root: photosRoot.deletingLastPathComponent()
            .appendingPathComponent("JournalMedia", isDirectory: true))
        let repo = JournalRepository(db: handle, owner: deviceID, verifyMedia: media.verify,
            fulfillWish: { [unowned self] wishID, pageID in
                guard var wish = try self.loadWishes(owner: self.deviceID).first(where: { $0.id == wishID }) else {
                    throw MomentsDomainError.notOwner
                }
                if wish.completed {
                    guard wish.fulfilledJournalPageID == pageID else { throw JournalDataError.conflict }
                    return
                }
                wish.completed = true
                wish.fulfilledJournalPageID = pageID
                wish.updatedAt = .now
                // saveWish uses the same connection; no nested BEGIN.
                try self.saveWish(wish)
            })
        try repo.installSchema()
        return try body(repo, media)
    }
}
