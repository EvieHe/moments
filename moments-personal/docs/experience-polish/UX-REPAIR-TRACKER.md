# Moments user-path repair tracker

Baseline reviewed: a311041ead0f671a3d09672261f0331f60a89bb1. This is the 37-item user-path list plus the reported calendar swipe issue (P0-08). SOURCE means a code change was committed, **not** that device acceptance passed. VERIFY means existing implementation requires actual path verification, not an instruction to rewrite it. PARTIAL means implementation scope remains; DECISION preserves the current approved behavior until product agreement.

Counts: 25 source changes, 2 partial, 10 existing-path verification, 1 product decision. All device acceptance remains unclaimed.

| ID | Path | State | Evidence / next check |
|---|---|---|---|
| P0-01 | First subject lift discoverability | VERIFY | Existing instruction and recognition fallback; assess first-use guidance without permanent extra copy. |
| P0-02 | Continuous lift and drag | VERIFY | Existing capture state machine; check follow-finger, image-to-paper transition and interruption. |
| P0-03 | Cross-date affordance | SOURCE | Held-only Other dates capsule; verify hit geometry. |
| P0-04 | Durable placement feedback | VERIFY | Existing pending placement transaction and retry/discard; check drop feedback after commit. |
| P0-05 | Repeated lift from same original | VERIFY | Existing source session; check zoom and paper offset continuity. |
| P0-06 | Editor sticker categories | SOURCE | Shared category UI, separate search/filter state. |
| P0-07 | Global plus and cancellation | VERIFY | Original route retained; verify photo picker/camera cancellation. |
| P0-08 | Calendar swipe misactivation | SOURCE | Explicit tap-only activation and stale route guards; repeated swipe regression. |
| P1-01 | Direct text creation | SOURCE | Secondary notes use paper inline editor. |
| P1-02 | Multi-photo extraction | SOURCE | Saved-source strip, original batch import retained. |
| P1-03 | Append photo feedback | SOURCE | Append reveal and honest duplicate feedback. |
| P1-04 | Context toolbar | PARTIAL | Pinned Deselect and existing actions retained; full icon/layout polish requires device evaluation. |
| P1-05 | Object transforms | VERIFY | Existing drag, scale, rotation and alignment; check gestures and toolbar stability. |
| P1-06 | Object styles | SOURCE | Shared live preview, retained proposals on failed Apply. |
| P1-07 | Layer order | SOURCE | Arrange icons and boundary-disabled actions. |
| P1-08 | Cross-date transfer | SOURCE | Destination preview and existing atomic undo. |
| P1-09 | Done/Back/Undo | VERIFY | Existing finish/save/history; check failures, unnecessary feedback and return. |
| P1-10 | Calendar month gesture | VERIFY | Gesture arbitration changed; check vertical scroll, canceled and rapid swipes. |
| P1-11 | Calendar scroll return | SOURCE | Vertical offset memory for same month. |
| P1-12 | Read versus edit on open | DECISION | Keep existing editable-open behavior until explicitly approved; no forced reading mode. |
| P1-13 | Journal cover swipe | SOURCE | Tap-only activation; native horizontal snap unchanged. |
| P1-14 | Long cover preview | SOURCE | Readable first viewport for long narrow composition. |
| P1-15 | Cover return | SOURCE | Anchor independent of animation eligibility. |
| P1-16 | Collection add path | SOURCE | Add existing stickers directly from collection. |
| P1-17 | Collection filters | PARTIAL | Separate scope/filter state and visible-selection constraint; final sort/filter semantics and UX evaluation remain. |
| P1-18 | Batch operations | SOURCE | Selection toolbar, scoped selection, clear removal semantics. |
| P1-19 | Sticker drawer art | SOURCE | Adaptive subject proportions and contour shadow. |
| P1-20 | Read-only original | SOURCE | Tap actual photo, separate extract action. |
| P1-21 | Sticker sharing formats | SOURCE | PNG / composite / card; device output check. |
| P2-01 | Timeline | SOURCE | Month grouping and adaptive content. |
| P2-02 | Search results | SOURCE | Actual media and search return anchor. |
| P2-03 | Journal sharing | SOURCE | Frozen export preview and format choice. |
| P2-04 | Theme preview | SOURCE | Actual recent content preview. |
| P2-05 | Paper finish preview | SOURCE | Current content samples and cancel/apply. |
| P2-06 | Deleted journal recovery | SOURCE | Explicit alternate vacant date, no overwrite or automatic merge. |
| P2-07 | Backup | SOURCE | Scope, dated filename, cancellation feedback, restore resets stale UI state; no archive format change. |
| P2-08 | Privacy lock | VERIFY | Existing device authentication and inactive cover; check unlock and context restoration. |
| P2-09 | Failure recovery | VERIFY | Existing retry and pending placement; validate failure injection, no blanket pass. |

## Regression gates
- Calendar: long, short, diagonal, canceled and rapid month swipes; ordinary date tap; cross-date target drag; same-month return.
- Capture: camera and library cancellation; recognition failure; repeated lifts; hover and invalid drop; durable commit and retry; source switching and preservation of original image.
- Editor: primary and secondary text, blank cancellation, transform, layer order, style apply/cancel, undo/redo and leave, keyboard and scroll continuity.
- Browse: multiple-cover swipe/tap/return, long page projection, timeline and search context, collection filter and selection independence.
- Share/data: transparent alpha, composite and card, PNG/PDF preview, alternate-date restore, corrupt/canceled backup, device lock.

Do not mark a path as passed without actual evidence. Preserve the approved calendar, navigation, editor gestures, local data, and share defaults. No global UI restyle in this sweep.


### Follow-up design revision (P1-19 / P1-20 / P1-21)
Approved warm two-part share artwork and persistent source-photo framing supersede the previous ivory composite preview; source/format controls remain outside exported content. Native acceptance remains open.


### Sticker modal follow-up
Removed detail sheet in favor of root overlay with blurred live library, and replaced end-only switch with genuine horizontal translation/snap. Photo gestures are isolated from hero paging. Native device acceptance remains open.
