-- M4 design-only SQLite schema draft for Moments V7.
-- NOT production code; reviewed/optimized before M5 integration.
-- Local transaction rules reside in UseCases. PRAGMA foreign_keys=ON per connection.
PRAGMA foreign_keys = ON;
PRAGMA journal_mode = WAL;

CREATE TABLE IF NOT EXISTS schema_meta (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS pairing (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    local_public_key BLOB NOT NULL,
    local_fingerprint TEXT NOT NULL,
    peer_fingerprint TEXT,
    pair_epoch INTEGER NOT NULL DEFAULT 0 CHECK(pair_epoch >= 0),
    verified_at TEXT
);

CREATE TABLE IF NOT EXISTS memory (
    id TEXT PRIMARY KEY,
    author_key TEXT NOT NULL,
    event_day TEXT NOT NULL,
    timezone_id TEXT NOT NULL,
    body TEXT NOT NULL DEFAULT '',
    mood TEXT,
    revision INTEGER NOT NULL CHECK(revision >= 1),
    deleted_at TEXT,
    source TEXT NOT NULL DEFAULT 'local' CHECK(source IN ('local','explicit_share','legacy')),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_memory_day ON memory(event_day DESC);
CREATE INDEX IF NOT EXISTS idx_memory_author_day ON memory(author_key,event_day);

CREATE TABLE IF NOT EXISTS memory_photo (
    id TEXT PRIMARY KEY,
    memory_id TEXT NOT NULL REFERENCES memory(id) ON DELETE CASCADE,
    filename TEXT NOT NULL,
    sha256 TEXT NOT NULL,
    bytes INTEGER NOT NULL CHECK(bytes > 0),
    sort_index INTEGER NOT NULL CHECK(sort_index >= 0),
    UNIQUE(memory_id,sort_index)
);

CREATE TABLE IF NOT EXISTS checkin (
    id TEXT PRIMARY KEY,
    owner_key TEXT NOT NULL,
    local_day TEXT NOT NULL,
    timezone_id TEXT NOT NULL,
    revision INTEGER NOT NULL CHECK(revision >= 1),
    checked INTEGER NOT NULL DEFAULT 1 CHECK(checked IN (0,1)),
    created_at TEXT NOT NULL,
    UNIQUE(owner_key,local_day)
);

CREATE TABLE IF NOT EXISTS point_event (
    id TEXT PRIMARY KEY,
    owner_key TEXT NOT NULL,
    event_key TEXT NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN ('checkin','first_memory','checkin_undo')),
    delta INTEGER NOT NULL CHECK(delta BETWEEN -10 AND 10),
    local_day TEXT NOT NULL,
    created_at TEXT NOT NULL,
    UNIQUE(owner_key,event_key)
);
CREATE INDEX IF NOT EXISTS idx_point_date ON point_event(owner_key,local_day DESC);

CREATE TABLE IF NOT EXISTS wish (
    id TEXT PRIMARY KEY,
    owner_key TEXT NOT NULL,
    title TEXT NOT NULL CHECK(length(trim(title)) > 0),
    city TEXT,
    theme TEXT,
    tags_json TEXT NOT NULL DEFAULT '[]',
    detail TEXT,
    status TEXT NOT NULL DEFAULT 'wanted' CHECK(status IN ('wanted','done')),
    fulfilled_memory_id TEXT REFERENCES memory(id) ON DELETE SET NULL,
    source TEXT NOT NULL DEFAULT 'local' CHECK(source IN ('local','explicit_share')),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_wish_owner_status ON wish(owner_key,status);

CREATE TABLE IF NOT EXISTS voucher (
    id TEXT PRIMARY KEY,
    issuer_key TEXT NOT NULL,
    receiver_key TEXT,
    title TEXT NOT NULL CHECK(length(trim(title)) > 0),
    body TEXT NOT NULL DEFAULT '',
    route TEXT CHECK(route IS NULL OR route IN ('direct','pool')),
    state TEXT NOT NULL DEFAULT 'draft'
       CHECK(state IN ('draft','pending_delivery','pool','usable','pending_redemption','redeemed')),
    current_op_id TEXT,
    claim_op_id TEXT,
    redemption_op_id TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_voucher_receiver_state ON voucher(receiver_key,state);
CREATE INDEX IF NOT EXISTS idx_voucher_issuer_state ON voucher(issuer_key,state);
CREATE UNIQUE INDEX IF NOT EXISTS unq_voucher_claim ON voucher(claim_op_id) WHERE claim_op_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS unq_voucher_redemption ON voucher(redemption_op_id) WHERE redemption_op_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS operation_log (
    op_id TEXT PRIMARY KEY,
    actor_key TEXT NOT NULL,
    recipient_key TEXT NOT NULL,
    action TEXT NOT NULL,
    pair_epoch INTEGER NOT NULL CHECK(pair_epoch >= 0),
    payload_hash TEXT NOT NULL,
    related_object_id TEXT,
    state TEXT NOT NULL CHECK(state IN ('prepared','sending','await_ack','accepted','rejected','retryable','conflict')),
    retry_count INTEGER NOT NULL DEFAULT 0 CHECK(retry_count >= 0),
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_operation_status ON operation_log(recipient_key,state);

CREATE TABLE IF NOT EXISTS exchange_inbox (
    op_id TEXT PRIMARY KEY,
    sender_key TEXT NOT NULL,
    payload_hash TEXT NOT NULL,
    pair_epoch INTEGER NOT NULL,
    applied_at TEXT NOT NULL,
    result TEXT NOT NULL CHECK(result IN ('accepted','rejected','conflict'))
);

CREATE TABLE IF NOT EXISTS exchange_receipt (
    op_id TEXT NOT NULL,
    ack_by_key TEXT NOT NULL,
    payload_hash TEXT NOT NULL,
    result TEXT NOT NULL CHECK(result IN ('accepted','rejected','conflict')),
    signature BLOB NOT NULL,
    signed_at TEXT NOT NULL,
    PRIMARY KEY(op_id,ack_by_key)
);

CREATE TABLE IF NOT EXISTS draw_chance_grant (
    grant_id TEXT PRIMARY KEY,
    sender_key TEXT NOT NULL,
    receiver_key TEXT NOT NULL,
    qty INTEGER NOT NULL CHECK(qty BETWEEN 1 AND 99),
    operation_id TEXT NOT NULL,
    pair_epoch INTEGER NOT NULL CHECK(pair_epoch >= 0),
    signature BLOB NOT NULL,
    received_at TEXT NOT NULL,
    CHECK(sender_key <> receiver_key),
    UNIQUE(operation_id)
);
CREATE INDEX IF NOT EXISTS idx_grant_receiver ON draw_chance_grant(receiver_key,received_at);

CREATE TABLE IF NOT EXISTS draw_chance_spend (
    draw_op_id TEXT PRIMARY KEY,
    grant_id TEXT NOT NULL REFERENCES draw_chance_grant(grant_id),
    slot_index INTEGER NOT NULL CHECK(slot_index >= 0),
    receiver_key TEXT NOT NULL,
    voucher_id TEXT NOT NULL REFERENCES voucher(id),
    qty INTEGER NOT NULL DEFAULT 1 CHECK(qty = 1),
    consumed_at TEXT NOT NULL,
    UNIQUE(grant_id,slot_index),
    UNIQUE(voucher_id)
);
CREATE INDEX IF NOT EXISTS idx_spend_receiver ON draw_chance_spend(receiver_key);

CREATE TABLE IF NOT EXISTS shared_item (
    item_type TEXT NOT NULL CHECK(item_type IN ('memory','wish')),
    item_id TEXT NOT NULL,
    peer_key TEXT NOT NULL,
    shared_revision INTEGER NOT NULL CHECK(shared_revision >= 1),
    share_op_id TEXT NOT NULL,
    created_at TEXT NOT NULL,
    PRIMARY KEY(item_type,item_id,peer_key,shared_revision)
);

CREATE TABLE IF NOT EXISTS sync_checkpoint (
    peer_key TEXT PRIMARY KEY,
    last_sequence INTEGER NOT NULL DEFAULT 0 CHECK(last_sequence >= 0),
    last_event_id TEXT,
    reconciled_at TEXT
);

-- A local draw (pseudo-transaction, not executable as one prepared statement):
-- BEGIN IMMEDIATE;
--   Verify verified pairing + recoveryUnlocked via application state.
--   Look up available grant slot (grant_id,slot_index); check slot_index < grant.qty.
--   Select actual eligible pool voucher using injected secure random provider.
--   INSERT INTO draw_chance_spend (...)
--   UPDATE voucher SET state='usable',claim_op_id=:drawOp WHERE id=:voucherId AND state='pool';
--   Assert exactly one row updated; insert outbox DrawResult in same transaction.
-- COMMIT; only then reveal the ticket. NEVER write point_event for a draw.
-- Duplicate drawOp: return original row / ticket without charging another slot.
-- Application must also check that receiver_key matches grant and voucher receiver,
-- and grant came from verified peer signature; SQL cannot prove this alone.
