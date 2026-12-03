# V2 implementation status (2026-12-03)

Native source baseline e6a692a, [CI run 47059567263](https://github.com/EvieHe/moments/actions/runs/47059567263) verified from job logs: **21/21** (10 store, 5 capture-controller, 6 UI). Browser prototype is separately exercised in 19 scenario groups (see prototype README). Native CI does not verify physical gestures, exact rendered outlines or native media permissions.

| Acceptance | Native | Prototype evidence / residual gap |
|---|---|---|
| A01 | CI PASS for existing note/draft flow | note and serialized reopen; final unified text model open |
| A02 | CODE ONLY direct camera entry | system camera and permission device check open |
| A03 | CODE ONLY direct single-photo entry | actual single/multi file import browser PASS; native multi-photo and cancellation open |
| A04 | CI PASS tap from real store tray and select | tray tap PASS; placement heuristics and visual sizing open |
| A05 | NOT IMPLEMENTED in full | tray drag source present, not tested; multi-add/empty flows open |
| A06 | NOT IMPLEMENTED unified model | multi-photo/objects in prototype, layout stress open |
| B01 | CODE ONLY sticker gesture | browser direct drag PASS; native other kinds and device gestures open |
| B02 | CI PASS persisted sticker scale/angle, style UI | browser resize handle PASS; native handles/all kinds/physical pinch open |
| B03 | CI PASS sticker style persist/cancel | browser style apply/cancel PASS; contour quality/performance and per-instance visual evidence open |
| B04 | NOT IMPLEMENTED native free photo edit | browser import/frame PASS, crop/replace untested |
| B05 | NOT IMPLEMENTED native text object styling | browser text object present, typography/long-content verification open |
| B06 | NOT IMPLEMENTED in full | browser duplicate/arrange/lock PASS |
| B07 | PARTIAL native single operation Undo | browser delete/undo/redo PASS; native unified history open |
| B08 | NOT IMPLEMENTED native transfer | browser copy/move PASS |
| B09 | PARTIAL native existing finish/theme | browser paper/read PASS; native preview/history open |
| C01 | CI PASS existing mocked controller | browser known-subject lift PASS; actual device Vision/hand feel open |
| C02 | CI PASS controller hover/selection and stationary release | browser hover/drop PASS; physical second finger open |
| C03 | CODE ONLY source thumbnail with selection | browser repeat-lift path exercised; native cross-date source semantics open |
| C04 | CI PASS mocked cancellation | browser invalid drop PASS; device system interruption open |
| C05 | CI PASS store idempotency + R1 in-session retry | process-death recovery and actual UI fault injection open |
| D01 | CI PASS same-entry/draft | browser cover/timeline serialized rehydration PASS; full search/location/scroll retention open |
| D02 | NOT IMPLEMENTED native shared renderer/export/recent deletion | prototype read mode only verified; other paths open |
| D03 | PARTIAL native remove preserves placement CI PASS | browser removal PASS; complete management/search/usage open |
| D04 | PARTIAL existing JSON round-trip | large archive and unified migration open |
| D05 | NOT IMPLEMENTED full settings | privacy/space/recently-deleted native open |
| D06 | NOT VERIFIED | browser width overflow check PASS; screenshots at 390 only; device layout/VoiceOver open |
| D07 | NOT VERIFIED | scale and timing measurements open |

Interpretation: partial CI PASS is explicitly limited to the described sub-behavior; it does not close that row or stage. No release gate M1–M5 is fully accepted. Continue from the shared renderer, migration, full command history and media pipeline; do not replace proven native capture with browser sample simulation.

## N2 — collection and journal management increment (CI pending)
Code adds collection search/filter/batch, rename/usage/place today, direct tray capture, sticker duplicate/arrange/lock/transfer/representative, text/date search, month jump, paper preview/default, recently deleted page recovery and media size. Three storage regression tests added. These are partial section 5.1/5.2/5.5/8.1–8.4 implementations, not complete acceptance. Native tray drag, physical gestures, unified photo/text objects, full command history, durable drop recovery, reader export, privacy, scalable backup, cleanup and accessibility remain open. UI tests for new routes not yet added. No claim of latest build until CI concludes.

## N3 — unified paper model and media/text editing (CI pending)
Canonical PersonalPage.items now stores the three object kinds in one ordered array with v1 decode migration, compatibility projections, logical coordinates independent of page height and v2 backups. Added photo multi-import, non-destructive crop/frame/replace, additional text blocks and typography, shared object drawing and transformations, common order/transfer/removal. Added migration and mixed-object round-trip tests. Primary quick note remains an inline TextField while editing; its direct transform/handles, exact read/edit geometry, focus behavior, crop UX, and full history are still open. Latest simulator build not yet verified. The new renderer requires layout and capture regression, especially tall paper, keyboard and old pages. No release row is closed merely by this commit.

## N4 — stable inline writing, editing history and visible drop boundaries (CI pending)
Adds session-scoped undo/redo (atomic persisted snapshots, capped at 60, coalesced typing, redo invalidation), stable primary note field identity, shared scale/rotation handles, width-based paper sizing, and rejects drops on offscreen canvas beneath toolbars using visible viewport. New history/store test and normal-entry independent text undo/redo UI regression. N2 cac3c25 CI 47063697865 passed 24/24 (18 unit + 6 UI); N3/N4 latest CI pending. Still need physical gesture/layout evidence, privacy, large backup, collection drag, export, durable pending drop and more.

## N5 — continuous collection drag and durable pending placement (CI pending)
Editor material tray is now an overlay in the capture coordinate space, with four-column real items, expand/collapse, window-owned long hold and continuous drag into visible paper or cross-date target. Cancellation restores tray and no write. A pending sidecar stages media and exact operation ID/date/position before manifest commit, recovers after cold launch and avoids duplicate commit after interrupted sidecar cleanup. If the device cannot write even the sidecar (e.g. full disk), only in-session retry is possible; this is explicit. Added controller and cold-restart tests. Physical gestures and full screen visual inspection still open. N3 first compile failed on legacy migration expression; ccc79ab splits it; latest CI pending.

## N6a — reading, navigation, privacy and safe cleanup (CI pending)
Adds month/year wheel, calendar and read swipes, remembered Time mode, timeline anchor, draft marker, collection long-press select, safe candidate-based sticker placement, image and multipage raster-PDF export using the same object art, device-auth privacy lock with background re-lock, permanent deletion confirmation, and orphan media cleanup preserving deleted pages and original-photo references. Added cleanup and export tests. Device authentication/share sheet, exact export typography, accessibility, gesture behavior and layout still require evidence. Scalable archive separately pending.

## N6b — streamed backup (CI pending)
Adds framed portable .momentsarchive with per-asset digest validation, bounded one-media-at-a-time streaming, progress and cancellation, atomic manifest replacement after full validation, and backward-compatible JSON import. The default Export backup uses the new archive; legacy JSON remains an explicit fallback. Canceled/invalid imports may leave unreferenced staged media but never replace the existing notebook; explicit cleanup is safe. New archive/corruption test. Native file picker/share, >180 MB actual workload and performance still require verification. Privacy lock protects UI access via device authentication, not independent encryption of exported backups.

## N7a — writing UI regression repair
The f2ef75d CI [47067072195](https://github.com/EvieHe/moments/actions/runs/47067072195) compiled; 26/26 unit and 5/7 UI tests passed. Two writing UI cases failed (7 assertions). Logs reported the inline text field as a Button and reader text was not exposed as StaticText. Separated the inline TextField from selectable object gestures and accessibility actions, restored noninteractive reader text, and kept the arrange-text route. Strengthened typing/value and undo assertions rather than relaxing the failing checks. New CI required before declaring resolution.

## N7b — photo geometry, cross-date context, and expanded regression
Continuous drops select the result, original-photo return follows the last successful destination, and interruption also cancels a hold awaiting analysis. Legacy photo geometry recovers dimensions from original metadata without modifying bytes; photo frames use aspect-preserving insets. Image previews are downsampled to 1600px and cache has 48 MiB cost limit. This reduces decoded memory but does not prove off-main IO or latency targets. New tests cover legacy non-square photos, cross-date original return, collection rename/search/reuse with undo/redo and a 365-day/1000-placement shared-media archive fixture. The fixture is not a >180 MB or 1000 unique image workload. CI pending. Physical gestures and UI layout remain open.

## N8a — preserve selection across route commit
CI 47079750274: 28 unit tests passed, 7/8 UI tests passed, both prior writing regressions passed. 365-day/1000-placement shared-media fixture reported ~0.076s for its combined in-process operations, not device UI latency. The remaining UI failure occurred after collection detail → Place in today, when waiting for Sticker style. Route observer unconditionally cleared the newly selected item. Preserve only selection belonging to destination paper; added separate assertions for visible paper, placement and selected toolbar. New CI pending. No claim of full acceptance.

## N8b — reader boundary and large-archive acceptance (CI pending)
Reader photo opens a dedicated read-only preview, not the mutable capture flow; keeping a new photo selects it for editing. Added normal-entry seeded-photo UI test (reader, style cancellation, relaunch) with retained screenshots and a large archive test that generates independent valid 2048x2048 noise PNGs and requires >180 MB actual file size, per-asset digest verification and complete notebook restoration. This is a simulator stress fixture, not a real-device timing target. New CI required.

## N8c — latest evidence and crop accessibility
CI 47082645680 (132ff3c): 29/29 unit passed, 8/9 UI passed, 37/38 overall. Collection reuse regression now passed. Real archive fixture: 201,578,159 bytes, 16 independently encoded images, ~11.95s combined workload on CI simulator; not real-device latency. Remaining failure is crop-cancel slider value assertion. The prior assertion assumed the system exposes raw crop width as a 100% string, although its range is 0.1...1. Explicitly expose the actual crop width as a meaningful accessibility percentage and assert initial full crop, changed proposal, then restored full crop. This is not a waived failure; rerun required. Motion requirements recorded separately in ../experience-polish/MOTION.md; no global motion overhaul implemented by this commit.

## M09a initial motion feedback (CI pending)
Target entry/open haptic events, progress/outline, shared preview/commit predicate, reduced-motion variant and restrained capture spring; added dwell regression. Prior 47082645680: 29/29 unit and 8/9 UI, collection route passed; 201,578,159-byte archive across 16 valid images passed. The crop UI failure is addressed separately by 9d7817a; latest CI needed. No physical haptic or full motion acceptance claim.
