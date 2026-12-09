import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif
import SQLite3

let owner = UUID().uuidString, peer = UUID().uuidString
let zone = TimeZone(secondsFromGMT: 0)!
let now = ISO8601DateFormatter().date(from: "2026-11-30T12:00:00Z")!
let today = "2026-11-30", yesterday = "2026-11-29"
let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: folder) }
let path = folder.appendingPathComponent("fixture.sqlite").path
func open() -> OpaquePointer {
    var raw: OpaquePointer?; precondition(sqlite3_open(path, &raw) == SQLITE_OK)
    return raw!
}
var db = open()
func sql(_ text: String) throws {
    guard sqlite3_exec(db, text, nil, nil, nil) == SQLITE_OK else { throw JournalDataError.sqlite(String(cString: sqlite3_errmsg(db))) }
}
func count(_ query: String) throws -> Int {
    var stmt: OpaquePointer?; guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK, let stmt else { throw JournalDataError.invalid }
    defer { sqlite3_finalize(stmt) }
    guard sqlite3_step(stmt) == SQLITE_ROW else { throw JournalDataError.invalid }
    return Int(sqlite3_column_int64(stmt, 0))
}
try sql("PRAGMA foreign_keys=ON; CREATE TABLE memory(id TEXT PRIMARY KEY,author TEXT,event_day TEXT,revision INTEGER,payload BLOB); CREATE TABLE point_event(event_key TEXT PRIMARY KEY,owner TEXT,kind TEXT,delta INTEGER,day TEXT); CREATE TABLE wish(id TEXT PRIMARY KEY,page TEXT);")
let asset = JournalMedia(sha: String(repeating: "a", count: 64), kind: .sticker, bytes: 42, width: 200, height: 100)
let photo = JournalMedia(sha: String(repeating: "b", count: 64), kind: .photo, bytes: 43, width: 100, height: 200)
let missing = JournalMedia(sha: String(repeating: "c", count: 64), kind: .sticker, bytes: 44, width: 100, height: 100)
func repo(_ who: String = owner) -> JournalRepository {
    JournalRepository(db: db, owner: who, zone: zone, now: { now }, verifyMedia: { item in
        guard item == asset || item == photo else { throw JournalDataError.missingAsset }
    }, fulfillWish: { wish, page in
        guard try count("SELECT COUNT(*) FROM wish WHERE id='\(wish.uuidString)'") == 1 else { throw JournalDataError.notFound }
        try sql("UPDATE wish SET page='\(page.uuidString)' WHERE id='\(wish.uuidString)'")
    })
}
var r = repo(); try r.installSchema(); try r.installSchema()
var checks = 0
func check(_ condition: @autoclosure () throws -> Bool, _ name: String) throws {
    guard try condition() else { fatalError(name) }; checks += 1; print("PASS \(name)")
}
func fails(_ expected: JournalDataError? = nil, _ name: String, _ body: () throws -> Void) throws {
    do { try body(); fatalError("unexpected success: \(name)") }
    catch { if let expected { guard error as? JournalDataError == expected else { fatalError("\(name): \(error)") } }; checks += 1; print("PASS \(name)") }
}
let session = UUID()
func request(_ day: String? = today, _ media: JournalMedia = asset, id: UUID = UUID(), point: CGPoint? = nil, revision: Int? = nil, page: UUID? = nil) -> JournalQuickDrop {
    JournalQuickDrop(id: id, day: day, media: media, point: point, expectedRevision: revision, sourceSession: session, expectedPageID: page)
}
let a = request(); let first = try r.drop(a)
try check(r.page(day: today)?.elements.count == 1 && count("SELECT COUNT(*) FROM point_event") == 1, "first drop creates day and earns once")
try check(r.drop(a) == first && r.page(day: today)?.elements.count == 1, "same operation replay")
try fails(.conflict, "same ID different intent") { _ = try r.drop(request(yesterday, id: a.id)) }
let b = try r.drop(request()); let p = try r.page(day: today)!
try check(p.id == first.pageID && p.elements.count == 2 && p.elements[0] == first.element, "append same day preserves old element")
try check(!p.elements[0].occupied.insetBy(dx: -12, dy: -12).intersects(p.elements[1].occupied), "auto layout avoids overlap")
try check(count("SELECT COUNT(*) FROM journal_media") == 1 && r.stickers().count == 1, "deduplicate bytes and collection")
try check(count("SELECT SUM(delta) FROM point_event") == 3, "first memory reward unique")
let manual = try r.drop(request(today, photo, point: CGPoint(x: 200, y: 220), revision: p.revision, page: p.id))
try check(manual.element?.rect.midX == 200 && manual.element?.rect.midY == 220, "precise placement")
try fails(.conflict, "stale precise revision") { _ = try r.drop(request(today, point: .zero, revision: p.revision, page: p.id)) }
try fails(.conflict, "wrong precise page identity") { _ = try r.drop(request(today, point: .zero, revision: p.revision + 1, page: UUID())) }
try fails(.invalid, "future day rejected") { _ = try r.drop(request("2026-12-01")) }
try fails(.invalid, "invalid date rejected") { _ = try r.drop(request("2026-02-30")) }
let oldPage = try r.drop(request(yesterday)); try check(count("SELECT SUM(delta) FROM point_event") == 3, "historical drop no points")
try check(r.undoDrop(oldPage.operation).undone && r.page(day: yesterday) == nil, "undo removes new empty page")
try check(r.undoDrop(oldPage.operation).undone, "undo idempotent")
try check(r.undoDrop(b.operation).undone && r.page(day: today)?.elements.count == 2, "undo removes only original insertion")
try check(r.stickers().count == 1 && count("SELECT SUM(delta) FROM point_event") == 3, "undo preserves collection and reward")
let c = try r.drop(request(nil)); try check(c.day == nil && r.stickers().count == 1 && count("SELECT COUNT(*) FROM journal_page") == 1, "collection only")
try r.archiveSticker(asset.key)
try check(r.stickers().isEmpty && count("SELECT COUNT(*) FROM journal_page_asset WHERE asset_id='\(asset.key)'") == 1, "archive keeps historical reference")
try fails(nil, "foreign key prevents deleting referenced media") { try sql("DELETE FROM journal_media WHERE id='\(asset.key)'") }
try fails(.missingAsset, "invalid media rolls back") { _ = try r.drop(request(yesterday, missing)) }
try check(r.page(day: yesterday) == nil && count("SELECT COUNT(*) FROM journal_media") == 2, "failed media leaves no new facts")
try sql("CREATE TRIGGER fail_drop BEFORE INSERT ON journal_drop BEGIN SELECT RAISE(ABORT,'injected'); END;")
try fails(nil, "failed operation insert rolls back whole drop") { _ = try r.drop(request(yesterday)) }
try check(r.page(day: yesterday) == nil && r.stickers().isEmpty, "rollback includes collection and page")
try sql("DROP TRIGGER fail_drop")
var draftPage = try r.page(day: today)!
let txt = JournalElement(id: UUID(), kind: .text, mediaKey: nil, text: "真实记录", rect: CGRect(x: 16, y: 350, width: 200, height: 50))
draftPage.elements.append(txt)
let draft = JournalDraft(session: UUID(), baseRevision: draftPage.revision, page: draftPage)
try r.saveDraft(draft)
try check(r.draft(day: today) == draft && r.page(day: today)?.elements.count == 2, "draft isolated from published page")
try fails(.draftExists, "quick drop protects draft") { _ = try r.drop(request()) }
try fails(.conflict, "second edit session rejected") { try r.saveDraft(JournalDraft(session: UUID(), baseRevision: draft.baseRevision, page: draftPage)) }
var draftDrop = request()
draftDrop.draftSession = draft.session
let staged = try r.drop(draftDrop)
try check(staged.inDraft == true && r.draft(day: today)?.page.elements.count == 4 &&
          r.page(day: today)?.elements.count == 2 && r.stickers().isEmpty,
          "explicit draft drop appends without publishing or collecting")
try check(r.dropReceipt(draftDrop.id) == staged && r.drop(draftDrop) == staged &&
          r.draft(day: today)?.page.elements.count == 4, "draft insertion receipt is idempotent")
try check(r.pages().map(\.day) == [today] && repo(peer).pages().isEmpty,
          "list is owner scoped and excludes drafts")
let operation = UUID(); let committed = try r.commitDraft(day: today, session: draft.session, operation: operation)
try check(r.draft(day: today) == nil && r.page(day: today)?.elements.contains(txt) == true, "draft commit atomically publishes")
try check(r.commitDraft(day: today, session: draft.session, operation: operation) == committed, "draft commit replay")
let wish = UUID(); var withWish = JournalPage(id: UUID(), owner: owner, day: yesterday, originZone: zone.identifier, revision: 0)
withWish.elements = [txt]
let wishDraft = JournalDraft(session: UUID(), baseRevision: 0, page: withWish, wishID: wish)
try r.saveDraft(wishDraft)
try fails(.notFound, "wish link failure rolls back draft commit") { _ = try r.commitDraft(day: yesterday, session: wishDraft.session, operation: UUID()) }
try check(r.page(day: yesterday) == nil && r.draft(day: yesterday) == wishDraft, "wish failure retains draft")
try sql("INSERT INTO wish VALUES('\(wish.uuidString)',NULL)")
_ = try r.commitDraft(day: yesterday, session: wishDraft.session, operation: UUID())
try check(count("SELECT COUNT(*) FROM wish WHERE page='\(withWish.id.uuidString)'") == 1, "wish and day linked in same transaction")
let legacy = UUID().uuidString, legacyPeer = UUID().uuidString
try sql("INSERT INTO memory VALUES('\(legacy)','\(owner)','2026-11-28',7,X'7B7D'); INSERT INTO memory VALUES('\(legacyPeer)','\(peer)','2026-11-28',8,X'7B7D')")
try check(r.rebuildLegacyIndex() == 2 && r.rebuildLegacyIndex() == 2, "legacy index rebuild idempotent")
try check(r.legacy(day: "2026-11-28", author: owner).first?.payload == Data([123,125]) && r.legacy(day: "2026-11-28", author: peer).first?.revision == 8, "legacy payload and separate authors retained")
try check(count("SELECT COUNT(*) FROM memory") == 2, "legacy source untouched")
let other = repo(peer)
try check(other.page(day: today) == nil, "owner isolation")
var collision = JournalPage(id: p.id, owner: peer, day: today, originZone: zone.identifier, revision: 0); collision.elements = [txt]
let attack = JournalDraft(session: UUID(), baseRevision: 0, page: collision)
try other.saveDraft(attack)
try fails(nil, "cross-owner page ID collision cannot overwrite") { _ = try other.commitDraft(day: today, session: attack.session, operation: UUID()) }
try check(r.page(day: today)?.owner == owner, "original owner intact")
try check(count("SELECT COUNT(*) FROM pragma_foreign_key_check") == 0, "foreign keys intact")
// Close/reopen actual file. The repository no longer uses the closed handle.
sqlite3_close(db); db = open(); try sql("PRAGMA foreign_keys=ON"); r = repo(); try r.installSchema()
try check(r.drop(a) == first && r.page(day: today)?.elements.contains(txt) == true, "persistent restart and retry")
try check(count("SELECT SUM(delta) FROM point_event") == 3, "persistent reward remains unique")
// J1-B staged conversion against actual SQLite repository, not a separate schema.
let legacyDay = "2026-11-28"
let source = try r.legacySource(day: legacyDay, author: owner)
let item = JournalLegacyItem(record: source[0], createdAt: now, text: "原始记录",
    mood: "calm", photos: [photo, nil])
let plan = try JournalLegacyPlanner.make(items: [item], owner: owner, day: legacyDay, zone: zone.identifier, editable: true)
let migrated = try r.stageLegacy(plan)
try check(r.page(day: legacyDay)?.elements.map(\.kind) == [.text, .photo, .text], "migration real page layers")
try check(migrated.links.first?.missingPhotoPositions == [1] && migrated.pageID == r.page(day: legacyDay)?.id, "missing photo and link")
let regenerated = try JournalLegacyPlanner.make(items: [item], owner: owner, day: legacyDay, zone: zone.identifier, editable: true)
try check(r.stageLegacy(regenerated) == migrated, "migration retry returns same receipt")
try check(r.stagedLegacySource(day: legacyDay, author: owner) == source && count("SELECT COUNT(*) FROM memory") == 2, "migration preserves source")
try check(count("SELECT SUM(delta) FROM point_event") == 3, "migration never rewards")
let peerRecords = try r.legacySource(day: legacyDay, author: peer)
let peerItem = JournalLegacyItem(record: peerRecords[0], createdAt: now, text: "TA", mood: nil, photos: [nil])
let readOnly = try JournalLegacyPlanner.make(items: [peerItem], owner: peer, day: legacyDay, zone: zone.identifier, editable: false)
let peerReceipt = try r.stageLegacy(readOnly)
try check(peerReceipt.pageID == nil && peerReceipt.readOnlyReason != nil && r.stagedLegacySource(day: legacyDay, author: peer) == peerRecords, "peer read-only preserved")
try sql("UPDATE memory SET revision=8 WHERE id='\(legacy)'")
try fails(.conflict, "stale V7 source rejected") { _ = try r.stageLegacy(plan) }
try check(r.page(day: legacyDay)?.id == migrated.pageID, "stale source does not overwrite")
let otherDay = "2026-11-27", otherID = UUID().uuidString
try sql("INSERT INTO memory VALUES('\(otherID)','\(owner)','\(otherDay)',1,X'7B7D')")
let otherRecords = try r.legacySource(day: otherDay, author: owner)
let otherItem = JournalLegacyItem(record: otherRecords[0], createdAt: now, text: "未迁移", mood: nil, photos: [])
let otherPlan = try JournalLegacyPlanner.make(items: [otherItem], owner: owner, day: otherDay, zone: zone.identifier, editable: true)
try sql("CREATE TRIGGER fail_migration BEFORE INSERT ON journal_migration BEGIN SELECT RAISE(ABORT,'injected'); END;")
try fails(nil, "migration receipt failure rolls back whole page") { _ = try r.stageLegacy(otherPlan) }
try check(r.page(day: otherDay) == nil && r.legacyMigration(day: otherDay, author: owner) == nil, "no half migrated page")
try sql("DROP TRIGGER fail_migration")
sqlite3_close(db)
print("\(checks)/\(checks) passed")
