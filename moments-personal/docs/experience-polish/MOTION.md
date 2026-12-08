# Global motion and interaction acceptance — Moments
2026-12-03. Approved requirement: dragging, screen changes, returning and dismissing must feel fluid, restrained and refined across the entire app. This document extends EXPERIENCE.md; it is a design contract, not implementation evidence. Preserve accepted V2 behavior. Major changes use a native comparison prototype before replacement.

## Principles
1. Cause precedes effect: the first visible change follows the input, without an artificial wait. Direct manipulation follows the finger exactly; no easing, delayed following or artificial inertia on dragged paper objects.
2. Spatial continuity: enter from a source, exit toward that same source. Use stable item/date IDs; never animate to a recycled cell. If source disappeared, use a short local fade or native navigation fallback rather than flying to an invented location.
3. Interruptible and reversible: dragging again, reversing a swipe, rapid back, tapping another object or system interruption must continue from the currently rendered state without jumping, queuing animations, swallowing legitimate input, corrupting state or duplicating writes.
4. Hierarchy: primary signature lift/return motion is richer; routine actions barely noticeable. No decorative bounce, mandatory delay, page-wide opacity changes during every tap, confetti, automatic sound or gratuitous blur/parallax.
5. Motion communicates action and state, never persistence success before commit. System Reduce Motion substitutes short fade/instant state change, not forced travel; accessible controls remain available.

## Complete surface map
| ID | User interaction | Proposed motion / exit | Acceptance outcome |
|---|---|---|---|
| M01 | Tap or long press an ordinary control | Immediate tint/opacity, subtle press scale only for large tactile surface; no button relocation | No delayed activation; no touch target shrink |
| M02 | Switch Time/Journals/Stickers | Stable tab bar, selected indicator moves or changes tint; content uses short local dissolve, no directional page slide for peer tabs | Each tab restores its own scroll/month/filter; rapid A→B→A no stale content |
| M03 | Calendar month swipe/arrows | Month grid follows horizontal swipe with direction; consistent header/row layout, settle on release | Reverse/cancel retains month; vertical scroll and day taps not stolen |
| M04 | Timeline and cover browsing | Native scroll/deceleration, cover snapping with no additional bouncing or auto scroll | Selection never triggered by horizontal drag; no unexpected reset |
| M05 | Calendar date/cover → journal, Back/swipe back | Cover/page uses source-anchored zoom where appropriate (iOS18+); date tile uses subtle origin expansion or native push; reverse to exact cover/date, native interactive back | Cancel 30–70% back keeps journal; completion restores position; repeated open/back no flash |
| M06 | Global + → today; Done / Back | Short paper reveal from entry with stable background; Done removes editor chrome while paper remains; Back returns prior tab, not arbitrary home | No fake blank page; no focus/scroll reset; pending commit retains context |
| M07 | Photo preview open/close | Shared thumbnail geometry when source visible; preview swipe/close reverse; independent reader mode | Original returns to same paper position; opening read-only source never enters edit |
| M08 | Subject hold and lift | Immediate contour feedback at recognition; subtle depth lift under same pickup anchor; one haptic | Original shape, color, finger identity preserved; no double object |
| M09 | Drag across photo edge and target calendar | Stable held overlay; original shrinks to corner, paper emerges; cross-date hover progress only while valid; reverse without restarting gesture | One finger uninterrupted; stale frames cannot accept drop; invalid release returns to source |
| M10 | Object move/scale/rotate | Render exact finger transform each frame; stable object anchor, no artificial lag/inertia; optional near-zero bounce settle only when needed | Single command per gesture, no competing scroll, no jump between preview and persisted geometry |
| M11 | Select/deselect and align | Bounds/handles fade or tiny scale locally; stable toolbar footprint, guide appears only within hysteresis; one subtle selection feedback on entering guide | No paper shift, no flicker near threshold, no overlapping targets |
| M12 | Sticker tray and style/paper panel open/expand/dismiss | Bottom panel tracks drag; release settles based on velocity and distance; panel backdrop changes continuously, paper stays visible | Cancel restores previous object style, filter and scroll; dragging material out preserves finger |
| M13 | Drop/add/duplicate/delete/undo/redo | Preview settles at exact committed position; new object appears locally, removed object fades locally; undo reverses corresponding change | No false success, no reflow of unrelated elements, no duplicate commit |
| M14 | Reader adjacent date | Interactive horizontal translation with subtle edge reveal; reverse until release | No sheet/zoom conflict, same reading mode, no editing gesture |
| M15 | Keyboard, alerts, system picker, backup/progress, app background | Use system transitions and keyboard avoidance; no redundant custom transitions; pending failure and privacy lock immediate | No clipped input or lost text, no stale pending action, no private content flash |

## Motion tokens (initial tuning hypotheses, not measured)
- Micro feedback: 80–120 ms, opacity/tint or 0.98 press on suitable surfaces.
- Selection and local toolbar change: 120–180 ms, no layout reflow.
- Lift / alignment / local settle: 180–260 ms, near-zero or small spring bounce (candidate 0–0.08), velocity-continuous.
- Sheet/route transition: 250–350 ms nominal, spring with little/no bounce; native system transitions use native timing. Duration is not input lockout.
- Direct drag / resize / rotate: no time-based interpolation of pointer position; use live affine transform. Scroll native, not custom fake inertia.
- Reduce Motion: no long travel or zoom, simple 80–150 ms crossfade or immediate update, retain actionable status.

## Implementation contract
- Centralize motion policy and tokens; use narrowly scoped animation transactions. Avoid blanket .animation on root/capture.finger. Maintain a stable rendering identity across photo, paper, target calendar; separate fast transform publisher from business state.
- For iOS18+ assess native interactive zoom/navigation transition with stable source IDs; iOS17 fallback matched geometry or interactive coordinator. Native slide on newer iOS is preferred for ordinary push/pop. Do not impose custom navigation on active capture. Check gesture cancellation and lifecycle order; don't commit model changes from animation completion callbacks.
- Sheet detents prefer native where no continuous cross-route drag is needed; custom tray retains window gesture owner. Track progress with drag distance, release with velocity-aware spring. Snapshot presentation state only for reversible visual transitions; durable data transaction is independent.
- No animation begins on a delayed timer merely to look polished. Asynchronous decode, filtering, storage and haptics are off the frame-critical path where possible. If operation outlasts response budget, display immediate pending feedback and preserve recovery.

## Acceptance matrix
Each M01–M15 requires an ordinary entry and exit, reverse/cancel where applicable, and rapid repeated operation. Record before/after short screen recordings or simulator screenshots for key states; a still image does not establish fluidity. Native UI tests cover route/data outcomes, cancellation and no duplicate state; controller tests cover held gestures and geometry. Use Instruments / signposts for latency and hitch evidence. Physical two-finger coordination, 60/120Hz frame feel and haptic intensity are device-only. 
- M-A: 20 repeated enter/back, tray open/close, tab switch and rapid reversal cycles; no flash, stuck overlay, missed action, stale destination or data change after cancel.
- M-B: 20 consecutive lift/drop/source returns, cross-date and invalid release; same finger owner, no ghost, <=2pt preview/commit position mismatch under same viewport.
- M-C: move, pinch and rotate together, release one finger, re-grab, interrupt, lock, undo; one committed command, no scroll conflict.
- M-D: test 320/375/390/430pt layouts, all themes, keyboard, 6-row calendar, many objects, Reduce Motion and VoiceOver. Test small selection handles and large content.
- M-E: profile on named simulator/device; p95 visible feedback <=100ms, warm page open <=300ms, frame budgets 16.7ms/60Hz or 8.3ms/120Hz where supported; report hitch time and memory. These are goals not results. No subjective 'premium' claim without side-by-side review.

## Official technical references
- Apple HIG Motion: https://developer.apple.com/design/human-interface-guidelines/motion
- WWDC23 Animate with springs: https://developer.apple.com/videos/play/wwdc2023/10158/
- WWDC24 Enhance your UI animations and transitions: https://developer.apple.com/videos/play/wwdc2024/10145/
- UIKit fluid transitions: https://developer.apple.com/documentation/uikit/enhancing-your-app-with-fluid-transitions
- Apple responsiveness: https://developer.apple.com/documentation/xcode/understanding-user-interface-responsiveness
- Reduced Motion evaluation: https://developer.apple.com/help/app-store-connect/manage-app-accessibility/reduced-motion-evaluation-criteria

Next design artifact: native or explicitly labeled interactive motion prototype comparing baseline and proposed behavior for entry/back, drag/settle, tray/reversal, capture/source return. Do not ship global motion overhaul until comparison and regression gates are met.

## M09a — Held sticker: explicit target acknowledgement
User specifically wants UI and tactile reaction while the finger stays down over a destination. Enter valid date: theme tint, thin outline, 2pt progress; one selection tick (rapid crossing rate limited to 150ms). Dwell: existing 1s retained, no repeated pulses; departure cancels countdown immediately. Completion: one distinct soft impact and restrained spring to target paper; finger stays down, no data write. Second finger date selection shares the same opening feedback. Paper has stronger subtle outline only when actual release is valid; stationary release after opening remains invalid, as are toolbar and offscreen paper. Valid release gives existing success only after durable save; invalid/cancel no success vibration; failure retains retry. Reduced Motion keeps static outline, no countdown travel or route spring. No target resizing or hit-region shift. Haptic APIs: https://developer.apple.com/design/human-interface-guidelines/drag-and-drop and https://developer.apple.com/design/human-interface-guidelines/playing-haptics and https://developer.apple.com/documentation/uikit/uiselectionfeedbackgenerator . Added initial native target feedback and controller regression for repeated events, leaving before dwell, re-entry, opening and invalid stationary release. Physical haptic tuning, one-overlay geometry, reverse navigation and all broader motion gates still open. CI pending.


## M17 — shared paper-first content reveal (2026-12-08)
User-approved iteration: surfaces and templates render first; user artwork follows without modifying layout or delaying interaction. Three profiles of one JournalContentReveal implementation: calendar (230ms, 3pt rise, 91→100%, 12ms bounded stagger), paper/cover (270ms, 5pt rise, 97→100%, 19ms bounded stagger), sticker grid (200ms, 4pt rise, 97→100%, 22ms first visible rows stagger). Calendar adjacent month shows dates/tiles first during native horizontal drag; after commit and settle reveal marks. Outgoing month remains visible; cancelled swipe retains prior content. No animation during held target navigation. Notebook horizontal paging selects the same cover's content phase; opening paper by cover or date uses same modifier on artwork, template decorations/primary input/controls remain stable. On collection entry or category switch artwork uses same reveal; native scrolling applies only a subtle interactive 0.84–1 opacity/4pt edge offset to artwork; never custom inertia or animation on touch regions. Disable effects during selection/pinch/held placement, Reduce Motion immediate. No duplicate store, media model, export renderer or art rendering pipeline. Export and settings previews default immediate. Snapshot stable ID; phase task cancellable.
M18 — density focus correction (IX02): pinch retains original intra-item point and viewport focus; ignore centroid translation on both sticker and notebook density projections; clamp scroll boundaries, centered single-cover mode preserved. Snap with restrained 140ms ease-out. Real grid scroll geometry samples non-published; pinch sticker overlay fixed small thumbnail and fixed 100pt contour raster before scale, no tier oscillation or per-frame contour reraster. Only collect sweep frames while selecting. Paper's separate two-finger pan remains as previously approved IX01; no change to crop or object gestures. Tests cover nonzero centroid drift, all densities and boundaries, reveal bounds, actual existing swipe/pinch/return tests. Native device measure warm 100/1000 tiles and 60/120Hz frame pacing, visual side-by-side, fast reversal, exact placement and accessibility. No claim of measured smoothness before device evidence.
