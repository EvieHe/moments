import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import SQLite3

// J1 foundation. Calls are serialized by NotebookStore on its existing connection.
// The repository borrows that connection; it must never outlive it.
enum JournalDataError: Error, Equatable {
    case sqlite(String), invalid, conflict, draftExists, noSpace, missingAsset, notFound
}

struct JournalMedia: Codable, Equatable {
    enum Kind: String, Codable { case photo, sticker }
    let sha: String
    let kind: Kind
    let bytes: Int
    let width: Int
    let height: Int
    var key: String { kind.rawValue + ":" + sha }
    var filename: String { sha + (kind == .sticker ? ".png" : ".jpg") }
    var valid: Bool {
        sha.utf8.count == 64 && sha.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } &&
        bytes > 0 && bytes <= 15_000_000 && width > 0 && height > 0 && width <= 4096 && height <= 4096
    }
}

struct JournalElement: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case photo, sticker, text }
    let id: UUID
    let kind: Kind
    let mediaKey: String?
    var text: String?
    // Only explicit local creations qualify for first-memory reward. Imported copies do not.
    var importedCopy: Bool = false
    var rect: CGRect
    var rotation: CGFloat = 0
    var scale: CGFloat = 1
    var occupied: CGRect {
        let w = rect.width * scale, h = rect.height * scale
        let c = abs(cos(rotation)), s = abs(sin(rotation))
        let a = w * c + h * s, b = w * s + h * c
        return CGRect(x: rect.midX - a / 2, y: rect.midY - b / 2, width: a, height: b)
    }
    var valid: Bool {
        let r = rect
        guard [r.origin.x, r.origin.y, r.width, r.height, rotation, scale].allSatisfy({ $0.isFinite }),
              r.width > 0, r.height > 0, r.width <= 360, r.height <= 2880,
              scale >= 0.1, scale <= 8, abs(rotation) <= 100, abs(r.midX) <= 4000, abs(r.midY) <= 6000 else { return false }
        switch kind {
        case .text: return mediaKey == nil && !(text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (text?.count ?? 0) <= 5000
        case .photo, .sticker: return mediaKey != nil && text == nil
        }
    }
}

struct JournalPage: Codable, Equatable, Identifiable {
    let id: UUID
    let owner: String
    let day: String
    let originZone: String
    var revision: Int
    var height: CGFloat = 480
    var elements: [JournalElement] = [] // array order is z-order
    var mood: String?
    var documentVersion: Int = 1
    var valid: Bool {
        documentVersion == 1 && revision >= 0 && JournalDay.valid(day) && height >= 480 && height <= 2880 &&
        height.truncatingRemainder(dividingBy: 480) == 0 && elements.count <= 200 &&
        Set(elements.map(\.id)).count == elements.count && elements.allSatisfy { e in
            e.valid && e.occupied.intersects(CGRect(x: 0, y: 0, width: 360, height: height))
        }
    }
}

enum JournalDay {
    static func key(_ date: Date, zone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    static func valid(_ key: String) -> Bool {
        localDate(key, zone: TimeZone(secondsFromGMT: 0)!) != nil
    }

    static func localDate(_ key: String, zone: TimeZone = .current) -> Date? {
        guard key.utf8.count == 10 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.isLenient = false
        guard let date = formatter.date(from: key), formatter.string(from: date) == key else { return nil }
        return date
    }
}

struct JournalDraft: Codable, Equatable {
    let session: UUID
    let baseRevision: Int
    var page: JournalPage
    var wishID: UUID? = nil
}

struct JournalQuickDrop: Codable, Equatable {
    let id: UUID
    let day: String? // nil = collection only
    let media: JournalMedia
    let point: CGPoint? // nil = automatic
    let expectedRevision: Int? // mandatory for precise placement, 0 = new page
    let sourceSession: UUID
    var expectedPageID: UUID? = nil
    var draftSession: UUID? = nil
}

struct JournalDropReceipt: Codable, Equatable {
    let operation: UUID
    let day: String?
    let pageID: UUID?
    let element: JournalElement?
    let revision: Int?
    var undone: Bool = false
    var inDraft: Bool? = nil
}

struct JournalCommitReceipt: Codable, Equatable {
    let operation: UUID
    let session: UUID
    let day: String
    let pageID: UUID
    let revision: Int
    var removed: Bool? = nil
}

struct JournalLegacyRecord: Codable, Equatable {
    let id: String
    let owner: String
    let day: String
    let revision: Int
    let payload: Data // untouched legacy MemoryEntry bytes, including original metadata
}

final class JournalRepository {
    private let db: OpaquePointer
    private let owner: String
    private let zone: TimeZone
    private let now: () -> Date
    private let verifyMedia: (JournalMedia) throws -> Void
    private let fulfillWish: (UUID, UUID) throws -> Void
    private enum Bind { case text(String), blob(Data), int(Int), null }
    private let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()
    private let decoder = JSONDecoder()
    init(db: OpaquePointer, owner: String, zone: TimeZone = .current, now: @escaping () -> Date = Date.init,
         verifyMedia: @escaping (JournalMedia) throws -> Void,
         fulfillWish: @escaping (UUID, UUID) throws -> Void = { _, _ in throw JournalDataError.invalid }) {
        self.db = db; self.owner = owner; self.zone = zone; self.now = now; self.verifyMedia = verifyMedia; self.fulfillWish = fulfillWish
    }
    private var today: String { JournalDay.key(now(), zone: zone) }
    private func failure() -> JournalDataError { .sqlite(String(cString: sqlite3_errmsg(db))) }
    private func run(_ sql: String, _ binds: [Bind] = [], row: ((OpaquePointer) throws -> Void)? = nil) throws {
        var raw: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &raw, nil) == SQLITE_OK, let stmt = raw else { throw failure() }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_bind_parameter_count(stmt) == Int32(binds.count) else { throw JournalDataError.invalid }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (i, b) in binds.enumerated() {
            let n = Int32(i + 1), result: Int32
            switch b {
            case .text(let v): result = sqlite3_bind_text(stmt, n, v, -1, transient)
            case .blob(let v): result = v.withUnsafeBytes { sqlite3_bind_blob(stmt, n, $0.baseAddress, Int32(v.count), transient) }
            case .int(let v): result = sqlite3_bind_int64(stmt, n, Int64(v))
            case .null: result = sqlite3_bind_null(stmt, n)
            }
            guard result == SQLITE_OK else { throw failure() }
        }
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { return }
            guard rc == SQLITE_ROW else { throw failure() }
            try row?(stmt)
        }
    }
    private func bytes(_ stmt: OpaquePointer, _ col: Int32 = 0) -> Data {
        guard let p = sqlite3_column_blob(stmt, col) else { return Data() }
        return Data(bytes: p, count: Int(sqlite3_column_bytes(stmt, col)))
    }
    private func read<T: Decodable>(_ type: T.Type, _ sql: String, _ binds: [Bind] = []) throws -> [T] {
        var result: [T] = []
        try run(sql, binds) { result.append(try self.decoder.decode(type, from: self.bytes($0))) }
        return result
    }
    private func exists(_ sql: String, _ binds: [Bind]) throws -> Bool {
        var yes = false; try run(sql, binds) { _ in yes = true }; return yes
    }
    private func tx<T>(_ body: () throws -> T) throws -> T {
        try run("BEGIN IMMEDIATE")
        do { let value = try body(); try run("COMMIT"); return value }
        catch { try? run("ROLLBACK"); throw error }
    }
    func installSchema() throws {
        try tx {
            // Versioned separately while old UI remains authoritative. No ALTER or DELETE of V7 data.
            for sql in [
                "CREATE TABLE IF NOT EXISTS journal_meta(key TEXT PRIMARY KEY,value TEXT NOT NULL)",
                "CREATE TABLE IF NOT EXISTS journal_page(id TEXT PRIMARY KEY,owner TEXT NOT NULL,day TEXT NOT NULL,revision INTEGER NOT NULL,doc BLOB NOT NULL,UNIQUE(owner,day))",
                "CREATE TABLE IF NOT EXISTS journal_page_activity(owner TEXT NOT NULL,day TEXT NOT NULL,updated REAL NOT NULL,PRIMARY KEY(owner,day))",
                "CREATE TABLE IF NOT EXISTS journal_media(id TEXT PRIMARY KEY,doc BLOB NOT NULL)",
                "CREATE TABLE IF NOT EXISTS journal_page_asset(page_id TEXT NOT NULL REFERENCES journal_page(id) ON DELETE CASCADE,element_id TEXT NOT NULL,asset_id TEXT NOT NULL REFERENCES journal_media(id) ON DELETE RESTRICT,PRIMARY KEY(page_id,element_id))",
                "CREATE TABLE IF NOT EXISTS journal_sticker(owner TEXT NOT NULL,asset_id TEXT NOT NULL REFERENCES journal_media(id) ON DELETE RESTRICT,archived INTEGER NOT NULL DEFAULT 0,last_used REAL NOT NULL,PRIMARY KEY(owner,asset_id))",
                "CREATE TABLE IF NOT EXISTS journal_draft(owner TEXT NOT NULL,day TEXT NOT NULL,doc BLOB NOT NULL,PRIMARY KEY(owner,day))",
                "CREATE TABLE IF NOT EXISTS journal_draft_asset(owner TEXT NOT NULL,day TEXT NOT NULL,asset_id TEXT NOT NULL REFERENCES journal_media(id) ON DELETE RESTRICT,PRIMARY KEY(owner,day,asset_id),FOREIGN KEY(owner,day) REFERENCES journal_draft(owner,day) ON DELETE CASCADE)",
                "CREATE TABLE IF NOT EXISTS journal_drop(id TEXT PRIMARY KEY,owner TEXT NOT NULL,intent BLOB NOT NULL,receipt BLOB NOT NULL)",
                "CREATE TABLE IF NOT EXISTS journal_commit(id TEXT PRIMARY KEY,owner TEXT NOT NULL,receipt BLOB NOT NULL)",
                "CREATE TABLE IF NOT EXISTS journal_legacy_record(id TEXT PRIMARY KEY,owner TEXT NOT NULL,day TEXT NOT NULL,revision INTEGER NOT NULL,doc BLOB NOT NULL)",
                "CREATE INDEX IF NOT EXISTS journal_legacy_day ON journal_legacy_record(owner,day)",
                "CREATE TABLE IF NOT EXISTS journal_migration(owner TEXT NOT NULL,day TEXT NOT NULL,source BLOB NOT NULL,receipt BLOB NOT NULL,PRIMARY KEY(owner,day))"
            ] { try run(sql) }
            try run("INSERT OR IGNORE INTO journal_meta VALUES('schema','1')")
            guard try exists("SELECT 1 FROM journal_meta WHERE key='schema' AND value='1'", []) else { throw JournalDataError.invalid }
        }
    }
    func page(day: String) throws -> JournalPage? {
        try read(JournalPage.self, "SELECT doc FROM journal_page WHERE owner=? AND day=?", [.text(owner), .text(day)]).first
    }
    func draft(day: String) throws -> JournalDraft? {
        try read(JournalDraft.self, "SELECT doc FROM journal_draft WHERE owner=? AND day=?", [.text(owner), .text(day)]).first
    }
    func pages() throws -> [JournalPage] {
        try read(JournalPage.self, """
            SELECT p.doc FROM journal_page p
            LEFT JOIN journal_page_activity a ON a.owner=p.owner AND a.day=p.day
            WHERE p.owner=? ORDER BY a.updated DESC,p.day DESC
            """, [.text(owner)])
    }
    func drafts() throws -> [JournalDraft] {
        try read(JournalDraft.self, "SELECT doc FROM journal_draft WHERE owner=? ORDER BY day DESC", [.text(owner)])
    }
    func dropReceipt(_ id: UUID) throws -> JournalDropReceipt? {
        try read(JournalDropReceipt.self, "SELECT receipt FROM journal_drop WHERE id=? AND owner=?",
                 [.text(id.uuidString), .text(owner)]).first
    }
    private func media(_ key: String) throws -> JournalMedia? {
        try read(JournalMedia.self, "SELECT doc FROM journal_media WHERE id=?", [.text(key)]).first
    }
    private func register(_ asset: JournalMedia) throws {
        guard asset.valid else { throw JournalDataError.invalid }
        try verifyMedia(asset)
        if let old = try media(asset.key) { guard old == asset else { throw JournalDataError.conflict }; return }
        try run("INSERT INTO journal_media VALUES(?,?)", [.text(asset.key), .blob(try encoder.encode(asset))])
    }
    private func checkAssets(_ page: JournalPage) throws {
        for e in page.elements {
            if let key = e.mediaKey {
                guard let asset = try media(key), asset.kind.rawValue == e.kind.rawValue else { throw JournalDataError.missingAsset }
                try verifyMedia(asset)
            }
        }
    }
    private func writePage(_ p: JournalPage) throws {
        guard p.valid, p.owner == owner, !p.elements.isEmpty else { throw JournalDataError.invalid }
        try run("INSERT INTO journal_page VALUES(?,?,?,?,?) ON CONFLICT(owner,day) DO UPDATE SET revision=excluded.revision,doc=excluded.doc WHERE journal_page.id=excluded.id", [.text(p.id.uuidString), .text(owner), .text(p.day), .int(p.revision), .blob(try encoder.encode(p))])
        guard sqlite3_changes(db) == 1 else { throw JournalDataError.conflict }
        try run("""
            INSERT INTO journal_page_activity VALUES(?,?,?)
            ON CONFLICT(owner,day) DO UPDATE SET updated=excluded.updated
            """, [.text(owner), .text(p.day), .int(Int(now().timeIntervalSince1970 * 1000))])
        try run("DELETE FROM journal_page_asset WHERE page_id=?", [.text(p.id.uuidString)])
        for e in p.elements { if let key = e.mediaKey { try run("INSERT INTO journal_page_asset VALUES(?,?,?)", [.text(p.id.uuidString), .text(e.id.uuidString), .text(key)]) } }
    }
    private func collect(_ asset: JournalMedia) throws {
        guard asset.kind == .sticker else { throw JournalDataError.invalid }
        try run("INSERT INTO journal_sticker(owner,asset_id,archived,last_used) VALUES(?,?,0,?) ON CONFLICT(owner,asset_id) DO UPDATE SET archived=0,last_used=excluded.last_used", [.text(owner), .text(asset.key), .int(Int(now().timeIntervalSince1970))])
    }
    private func award(day: String) throws {
        guard day == today else { return }
        // Preserve the existing V7 event identity, including migrated days.
        guard try !exists("SELECT 1 FROM memory WHERE author=? AND event_day=? LIMIT 1", [.text(owner), .text(day)]) else { return }
        try run("INSERT OR IGNORE INTO point_event(event_key,owner,kind,delta,day) VALUES(?,?,'first_memory',3,?)", [.text("first_memory:" + day), .text(owner), .text(day)])
    }
    func drop(_ request: JournalQuickDrop) throws -> JournalDropReceipt {
        let intent = try encoder.encode(request)
        return try tx {
            var previous: (Data, Data)?
            try run("SELECT intent,receipt FROM journal_drop WHERE id=? AND owner=?", [.text(request.id.uuidString), .text(owner)]) { previous = (self.bytes($0, 0), self.bytes($0, 1)) }
            if let previous {
                guard previous.0 == intent else { throw JournalDataError.conflict }
                return try decoder.decode(JournalDropReceipt.self, from: previous.1)
            }
            var targetDraft: JournalDraft?
            if let day = request.day {
                guard JournalDay.valid(day), day <= today else { throw JournalDataError.invalid }
                targetDraft = try draft(day: day)
                guard targetDraft?.session == request.draftSession else {
                    if request.draftSession == nil { throw JournalDataError.draftExists }
                    throw JournalDataError.conflict
                }
            } else {
                guard request.media.kind == .sticker, request.point == nil, request.expectedRevision == nil, request.expectedPageID == nil,
                      request.draftSession == nil else { throw JournalDataError.invalid }
            }
            try register(request.media)
            if request.media.kind == .sticker && targetDraft == nil { try collect(request.media) }
            let receipt: JournalDropReceipt
            if let day = request.day {
                let existing = try page(day: day)
                var p = targetDraft?.page ?? existing ?? JournalPage(id: UUID(), owner: owner, day: day, originZone: zone.identifier, revision: 0)
                guard p.elements.count < 200, p.revision < Int.max else { throw JournalDataError.noSpace }
                guard let size = JournalAutoPlacement.size(aspect: CGFloat(request.media.width) / CGFloat(request.media.height), longEdge: request.media.kind == .photo ? 240 : 120) else { throw JournalDataError.invalid }
                let rect: CGRect
                if let point = request.point {
                    guard request.expectedPageID == (targetDraft?.page.id ?? existing?.id), request.expectedRevision == p.revision, point.x.isFinite, point.y.isFinite,
                          let placed = JournalAutoPlacement.preciseRect(at: point, size: size, pageHeight: p.height)
                    else { throw JournalDataError.conflict }
                    rect = placed
                } else {
                    guard request.expectedRevision == nil, request.expectedPageID == nil, let placement = JournalAutoPlacement.place(size: size, pageHeight: p.height, occupied: p.elements.map(\.occupied)) else { throw JournalDataError.noSpace }
                    p.height = placement.pageHeight; rect = placement.rect
                }
                let element = JournalElement(id: UUID(), kind: request.media.kind == .sticker ? .sticker : .photo, mediaKey: request.media.key, rect: rect)
                p.elements.append(element)
                if var draft = targetDraft {
                    draft.page = p
                    try writeDraft(draft)
                } else {
                    p.revision += 1
                    try writePage(p)
                    try award(day: day)
                }
                receipt = JournalDropReceipt(operation: request.id, day: day, pageID: p.id,
                    element: element, revision: p.revision, inDraft: targetDraft == nil ? nil : true)
            } else { receipt = JournalDropReceipt(operation: request.id, day: nil, pageID: nil, element: nil, revision: nil) }
            try run("INSERT INTO journal_drop VALUES(?,?,?,?)", [.text(request.id.uuidString), .text(owner), .blob(intent), .blob(try encoder.encode(receipt))])
            return receipt
        }
    }
    func moveSticker(_ id: UUID, by delta: CGSize, on displayed: JournalPage, draftSession: UUID?) throws {
        guard delta.width.isFinite, delta.height.isFinite else { throw JournalDataError.invalid }
        try editSticker(id, on: displayed, draftSession: draftSession) { page, index in
            let rect = page.elements[index].rect
            page.elements[index].rect.origin = CGPoint(
                x: min(JournalAutoPlacement.width - rect.width, max(0, rect.minX + delta.width)),
                y: min(page.height - rect.height, max(0, rect.minY + delta.height)))
        }
    }

    func removeSticker(_ id: UUID, on displayed: JournalPage, draftSession: UUID?) throws {
        try editSticker(id, on: displayed, draftSession: draftSession) { page, index in
            page.elements.remove(at: index)
        }
    }

    private func editSticker(_ id: UUID, on displayed: JournalPage, draftSession: UUID?,
                             change: (inout JournalPage, Int) -> Void) throws {
        try tx {
            let draft = try draft(day: displayed.day)
            guard draft?.session == draftSession,
                  var page = try draft?.page ?? self.page(day: displayed.day),
                  page.id == displayed.id, page.revision == displayed.revision,
                  let index = page.elements.firstIndex(where: { $0.id == id && $0.kind == .sticker }),
                  page.elements[index] == displayed.elements.first(where: { $0.id == id })
            else { throw JournalDataError.conflict }

            change(&page, index)
            if var draft {
                draft.page = page
                try writeDraft(draft)
            } else if page.elements.isEmpty {
                try removePage(page)
            } else {
                guard page.revision < Int.max else { throw JournalDataError.conflict }
                page.revision += 1
                try writePage(page)
            }
        }
    }

    private func removePage(_ page: JournalPage) throws {
        try run("DELETE FROM journal_page WHERE id=? AND owner=?", [.text(page.id.uuidString), .text(owner)])
        try run("DELETE FROM journal_page_activity WHERE day=? AND owner=?", [.text(page.day), .text(owner)])
    }

    func undoDrop(_ id: UUID) throws -> JournalDropReceipt {
        try tx {
            guard var receipt = try read(JournalDropReceipt.self, "SELECT receipt FROM journal_drop WHERE id=? AND owner=?", [.text(id.uuidString), .text(owner)]).first else { throw JournalDataError.notFound }
            if receipt.undone { return receipt }
            guard let day = receipt.day, let element = receipt.element else { throw JournalDataError.conflict }
            var draft = try draft(day: day)
            guard draft == nil || receipt.inDraft == true,
                  var page = try draft?.page ?? self.page(day: day), page.id == receipt.pageID,
                  let index = page.elements.firstIndex(where: { $0.id == element.id }),
                  page.elements[index] == element else { throw JournalDataError.conflict }
            page.elements.remove(at: index)
            if draft != nil {
                draft?.page = page
                if let draft { try writeDraft(draft) }
            } else if page.elements.isEmpty {
                try removePage(page)
            } else {
                guard page.revision < Int.max else { throw JournalDataError.conflict }
                page.revision += 1
                try writePage(page)
            }
            receipt.undone = true
            try run("UPDATE journal_drop SET receipt=? WHERE id=? AND owner=?", [.blob(try encoder.encode(receipt)), .text(id.uuidString), .text(owner)])
            return receipt
        }
    }
    func saveDraft(_ draft: JournalDraft, assets: [JournalMedia] = []) throws {
        try tx {
            for asset in assets { try register(asset) }
            try writeDraft(draft)
        }
    }
    private func writeDraft(_ draft: JournalDraft) throws {
        let p = draft.page
        guard p.owner == owner, p.valid, p.day <= today, p.revision == draft.baseRevision else { throw JournalDataError.invalid }
        let current = try page(day: p.day)
        guard (current?.revision ?? 0) == draft.baseRevision, current == nil || current?.id == p.id else { throw JournalDataError.conflict }
        if let old = try self.draft(day: p.day), old.session != draft.session { throw JournalDataError.conflict }
        try checkAssets(p)
        try run("INSERT INTO journal_draft VALUES(?,?,?) ON CONFLICT(owner,day) DO UPDATE SET doc=excluded.doc", [.text(owner), .text(p.day), .blob(try encoder.encode(draft))])
        try run("DELETE FROM journal_draft_asset WHERE owner=? AND day=?", [.text(owner), .text(p.day)])
        for key in Set(p.elements.compactMap(\.mediaKey)) {
            try run("INSERT INTO journal_draft_asset VALUES(?,?,?)", [.text(owner), .text(p.day), .text(key)])
        }
    }
    func commitDraft(day: String, session: UUID, operation: UUID, removeEmptyPage: Bool = false) throws -> JournalCommitReceipt {
        try tx {
            if let old = try read(JournalCommitReceipt.self, "SELECT receipt FROM journal_commit WHERE id=? AND owner=?", [.text(operation.uuidString), .text(owner)]).first {
                guard old.day == day, old.session == session, (old.removed == true) == removeEmptyPage else { throw JournalDataError.conflict }
                return old
            }
            guard let draft = try draft(day: day), draft.session == session else { throw JournalDataError.conflict }
            var p = draft.page
            let existing = try page(day: day)
            guard p.owner == owner, p.valid, p.day == day,
                  removeEmptyPage == p.elements.isEmpty,
                  !removeEmptyPage || (existing != nil && draft.wishID == nil),
                  p.revision == draft.baseRevision, (existing?.revision ?? 0) == draft.baseRevision,
                  existing == nil || existing?.id == p.id, p.revision < Int.max else { throw JournalDataError.conflict }
            try checkAssets(p)
            for element in p.elements where element.kind == .sticker {
                guard let key = element.mediaKey, let asset = try media(key) else { throw JournalDataError.missingAsset }
                try collect(asset)
            }
            p.revision += 1
            if removeEmptyPage {
                try removePage(p)
            } else {
                try writePage(p)
                if p.elements.contains(where: { !$0.importedCopy }) { try award(day: day) }
                if let wish = draft.wishID { try fulfillWish(wish, p.id) }
            }
            try run("DELETE FROM journal_draft WHERE owner=? AND day=?", [.text(owner), .text(day)])
            let receipt = JournalCommitReceipt(operation: operation, session: session, day: day,
                pageID: p.id, revision: p.revision, removed: removeEmptyPage ? true : nil)
            try run("INSERT INTO journal_commit VALUES(?,?,?)", [.text(operation.uuidString), .text(owner), .blob(try encoder.encode(receipt))])
            return receipt
        }
    }
    func stickers() throws -> [JournalMedia] {
        try read(JournalMedia.self, "SELECT m.doc FROM journal_sticker s JOIN journal_media m ON m.id=s.asset_id WHERE s.owner=? AND s.archived=0 ORDER BY s.last_used DESC,s.asset_id", [.text(owner)])
    }
    func archiveSticker(_ key: String) throws {
        try tx { try run("UPDATE journal_sticker SET archived=1 WHERE owner=? AND asset_id=?", [.text(owner), .text(key)]) }
    }
    func discardDraft(day: String, session: UUID) throws {
        try tx {
            guard let draft = try draft(day: day), draft.session == session else { throw JournalDataError.conflict }
            try run("DELETE FROM journal_draft WHERE owner=? AND day=?", [.text(owner), .text(day)])
        }
    }
    // Stage only the lossless legacy index. No activation, deletion, or fabricated editable conversion.
    func rebuildLegacyIndex() throws -> Int {
        try tx {
            var records: [JournalLegacyRecord] = []
            try run("SELECT id,author,event_day,revision,payload FROM memory ORDER BY id") { stmt in
                guard let a = sqlite3_column_text(stmt, 0), let b = sqlite3_column_text(stmt, 1), let c = sqlite3_column_text(stmt, 2) else { throw JournalDataError.invalid }
                records.append(JournalLegacyRecord(id: String(cString: a), owner: String(cString: b), day: String(cString: c), revision: Int(sqlite3_column_int64(stmt, 3)), payload: self.bytes(stmt, 4)))
            }
            try run("DELETE FROM journal_legacy_record")
            try writeLegacy(records)
            return records.count
        }
    }
    func indexLegacy(_ records: [JournalLegacyRecord]) throws {
        try tx { try writeLegacy(records) }
    }
    private func writeLegacy(_ records: [JournalLegacyRecord]) throws {
            for r in records {
                guard UUID(uuidString: r.id) != nil, UUID(uuidString: r.owner) != nil, JournalDay.valid(r.day), r.revision >= 0, !r.payload.isEmpty else { throw JournalDataError.invalid }
                if let old = try read(JournalLegacyRecord.self, "SELECT doc FROM journal_legacy_record WHERE id=?", [.text(r.id)]).first {
                    guard old.owner == r.owner, old.revision <= r.revision, old.revision != r.revision || old == r else { throw JournalDataError.conflict }
                }
                try run("INSERT INTO journal_legacy_record VALUES(?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET day=excluded.day,revision=excluded.revision,doc=excluded.doc", [.text(r.id), .text(r.owner), .text(r.day), .int(r.revision), .blob(try encoder.encode(r))])
            }
    }
    func legacy(day: String, author: String) throws -> [JournalLegacyRecord] {
        try read(JournalLegacyRecord.self, "SELECT doc FROM journal_legacy_record WHERE owner=? AND day=? ORDER BY id", [.text(author), .text(day)])
    }
}


// J1-B staged migration. Live source facts are rechecked inside the same write
// transaction. The old UI continues to read/write V7; do not activate V8 on this
// staging data until backup, reconciliation and native rendering gates pass.
struct JournalLegacyGroup: Equatable {
    let author: String
    let day: String
}

extension JournalRepository {
    func legacySourceGroups() throws -> [JournalLegacyGroup] {
        var groups: [JournalLegacyGroup] = []
        try run("SELECT DISTINCT author,event_day FROM memory ORDER BY event_day,author") { stmt in
            guard let author = sqlite3_column_text(stmt, 0), let day = sqlite3_column_text(stmt, 1)
            else { throw JournalDataError.invalid }
            let group = JournalLegacyGroup(author: String(cString: author), day: String(cString: day))
            guard UUID(uuidString: group.author) != nil, JournalDay.valid(group.day)
            else { throw JournalDataError.invalid }
            groups.append(group)
        }
        return groups
    }

    func legacySource(day: String, author: String) throws -> [JournalLegacyRecord] {
        guard JournalDay.valid(day), UUID(uuidString: author) != nil else { throw JournalDataError.invalid }
        var records: [JournalLegacyRecord] = []
        try run("SELECT id,author,event_day,revision,payload FROM memory WHERE author=? AND event_day=? ORDER BY id",
                [.text(author), .text(day)]) { stmt in
            guard let id = sqlite3_column_text(stmt, 0), let who = sqlite3_column_text(stmt, 1),
                  let key = sqlite3_column_text(stmt, 2) else { throw JournalDataError.invalid }
            records.append(JournalLegacyRecord(id: String(cString: id), owner: String(cString: who),
                day: String(cString: key), revision: Int(sqlite3_column_int64(stmt, 3)), payload: self.bytes(stmt, 4)))
        }
        return records
    }

    // Returns the staged receipt only if the authoritative V7 records are
    // still identical. No automatic overwrite of staged/edited pages.
    func legacyMigration(day: String, author: String) throws -> JournalLegacyReceipt? {
        var stored: (Data, Data)?
        try run("SELECT source,receipt FROM journal_migration WHERE owner=? AND day=?", [.text(author), .text(day)]) {
            stored = (self.bytes($0, 0), self.bytes($0, 1))
        }
        guard let stored else { return nil }
        let source = try decoder.decode([JournalLegacyRecord].self, from: stored.0)
        guard try legacySource(day: day, author: author) == source else { throw JournalDataError.conflict }
        return try decoder.decode(JournalLegacyReceipt.self, from: stored.1)
    }

    func stageLegacy(_ plan: JournalLegacyPlan) throws -> JournalLegacyReceipt {
        try tx {
            guard !plan.records.isEmpty, try legacySource(day: plan.day, author: plan.owner) == plan.records,
                  plan.links.count == plan.records.count,
                  Set(plan.links.map(\.memoryID)) == Set(plan.records.map(\.id)) else { throw JournalDataError.conflict }
            if let old = try legacyMigration(day: plan.day, author: plan.owner) { return old }
            if plan.owner == owner {
                guard try page(day: plan.day) == nil, try draft(day: plan.day) == nil else { throw JournalDataError.conflict }
            }
            if let p = plan.page {
                let ids = plan.links.flatMap(\.elementIDs)
                guard plan.owner == owner, p.owner == owner, p.day == plan.day, p.revision == 1,
                      plan.readOnlyReason == nil, ids.count == p.elements.count,
                      Set(ids) == Set(p.elements.map(\.id)), p.elements.allSatisfy(\.importedCopy),
                      Set(plan.assets.map(\.key)) == Set(p.elements.compactMap(\.mediaKey)) else { throw JournalDataError.invalid }
                for asset in plan.assets { try register(asset) }
                try checkAssets(p)
                try writePage(p)
                // Migration is not new creation: intentionally no award(), wish mutation or collection.
            } else {
                guard plan.readOnlyReason != nil, plan.assets.isEmpty,
                      plan.links.allSatisfy({ $0.elementIDs.isEmpty }) else { throw JournalDataError.invalid }
            }
            // Preserve exact source records independently of the mutable V7 index.
            let receipt = JournalLegacyReceipt(owner: plan.owner, day: plan.day,
                pageID: plan.page?.id, links: plan.links, readOnlyReason: plan.readOnlyReason)
            try run("INSERT INTO journal_migration VALUES(?,?,?,?)", [.text(plan.owner), .text(plan.day),
                .blob(try encoder.encode(plan.records)), .blob(try encoder.encode(receipt))])
            return receipt
        }
    }

    func stagedLegacySource(day: String, author: String) throws -> [JournalLegacyRecord] {
        try read([JournalLegacyRecord].self, "SELECT source FROM journal_migration WHERE owner=? AND day=?",
                 [.text(author), .text(day)]).first ?? []
    }
}
