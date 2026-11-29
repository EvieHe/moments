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

    struct PointRecord: Equatable {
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
    func save(_ snapshot: NotebookSnapshot, awards: [PointRecord] = []) throws {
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
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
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

    private func blobs(_ sql: String) throws -> [Data] {
        var result: [Data] = []
        try query(sql) { stmt in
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
