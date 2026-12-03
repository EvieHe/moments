# Technical design

## Data model target
Versioned Notebook → keyed JournalPage(day, finish, logicalWidth, logicalHeight, ordered objects). Object has stable UUID, kind, logical center/size/rotation/z-order/locked; payload Text(content, typography, width), Photo(media digest, crop, frame), Sticker(material digest, source digest, edge style/width/shadow). Media immutable content-addressed. Library metadata independent from instances (created, optional name, source day, last-used); source photo survives while referenced. No destructive image rewriting. Paper height grows without renormalizing existing coordinates; same renderer for read/edit/export. Initial migration uses existing text, photos and normalized 340pt sticker zone to reconstruct prior appearance; old files retained until validated. Versioned decode defaults and fixture tests required; never silently discard data.

## Operations
Single command boundary for add/move/transform/style/arrange/duplicate/lock/remove/transfer/paper. A gesture produces one command on end; live transform is transient. Undo/redo scoped to editing session, redo cleared after a new command; preserve unrelated dates and library semantics. Cross-date moves atomic, copy new UUID. Failed persistence must not present success; retry idempotent, discard explicit. Durable pending import/drop recovery across process death is a separate requirement. Validate all dates, transforms, IDs and media references. No empty visible journal.

## Persistence and performance
Stage immutable media before atomic manifest commit; orphan collection only after safe reference scan (pages, library, drafts, undo/recently-deleted, pending operations). Serialized writer, off-main image decode/resize/hash/encode and IO; UI updates after completion, preserve drafts on background. Thumbnail cache cost-limited. Do not weaken existing synchronous draft durability before replacement is proven. Backup versioned manifest plus streamed media archive with checksum validation, atomic restore and rollback; old JSON import remains supported. No silent 180MB failure; expose size/progress/cancel. Privacy lock via device auth, local files with protection.

## Architecture
Separate navigation, editor scene, paper renderer, object gestures, asset tray, capture state machine, store/command history, image pipeline. Existing PersonalCapture/CaptureTouchHost remains window-level primary gesture owner. All normal routes share one store. Stable logical frame and explicit source/target/current dates. No debug-only path for actual feature tests. Build CI on macOS Xcode; test fixtures and real media integration. Real iPhone checks distinct.

## Increment strategy
First compatible additions to existing PersonalLayer are permitted only as explicitly labeled transitional work (optional Codable fields or custom defaults); final unified object migration is not considered complete until all 3 object kinds share renderer and command model. Existing tests must remain green.
