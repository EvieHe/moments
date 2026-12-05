# Moments Editor V3 — product scope and feature contract
Status: design in review; no implementation or device acceptance implied. Baseline aaac4001fd5c0a3a4a22a4187cb2baa5c71192c2. This new editor specification supersedes conflicting editor-only prescriptions in editor-v2; browse, capture, share modal, storage safety and earlier accepted paths remain protected. The user's photo shape and adjustable corner requirements are mandatory. Other proposed new capabilities below are design candidates until reviewed; they must not silently disappear.

## Goal
A paper-first freeform journal, not a settings form or professional photo editor. Preserve original content, generous whitespace, restrained neutral English UI, paper-adaptive translucent controls, direct physical gestures. Reuse the stable capture and placement state machine, source-thumbnail transition, drag between dates, saved sticker collection, alignment/zoom, undo and durability. All journal entry routes share the same editor.

## Object capabilities
| ID | Capability | Intended entry | Scope |
|---|---|---|---|
| T01 | Direct inline text, add and edit multiple objects | Text / double tap | Preserve; unify primary and secondary UI |
| T02 | Curated Sans, Serif, Mono, handwriting typefaces; readable CJK fallback | Font | Extend; licensed/system fonts |
| T03 | Font size, bold, italic, underline | Font / Style | Extend |
| T04 | Preset, custom and recently used ink colors | Color | Extend |
| T05 | Letter spacing, line spacing, left/center/right alignment | Layout | Extend |
| T06 | Highlight and text-block background | Style | Extend |
| T07 | Editable title/body/caption/handwritten-label presets | Font/Style | Candidate, no fixed filler text |
| T08 | Automatic intrinsic width and height; cap then wrap; manual width via side handle; Fit text resets to auto | Canvas / Layout | Required |
| S01 | Alpha contour original/white/cream/dark/paper-card, custom edge color and width | Outline | Preserve and extend |
| S02 | Shadow none/soft/raised, opacity, paper backing | Effect | Extend |
| S03 | Horizontal/vertical flip, duplicate | Flip / Copy | Extend |
| S04 | Apply style to other sticker instances | More | Candidate |
| S05 | Source photo, calendar representative, collection and continuous extraction | More / source thumbnail | Preserve |
| P01 | Non-destructive crop, free and common ratios, pan/zoom content, reset | Crop | Preserve and extend |
| P02 | Shape masks: original rectangle, square, circle, star, postage stamp; more shapes only if coherent | Shape | Required |
| P03 | Adjustable corner radius on rectangular/square masks; zero to maximum feasible; rounded corners are independent of border | Shape / Corners | Required |
| P04 | Original/white print/Polaroid/rounded existing frames; compatible frame variants with shape; border color/width if chosen | Frame | Preserve and extend |
| P05 | Limited curated filters, brightness and saturation | Adjust | Candidate; no pro-grade suite |
| P06 | Shadow and opacity | Effect | Extend |
| P07 | Replace original while preserving placement, transform, shape, frame and adjustments; crop revalidated for new aspect | More / Replace | Preserve and extend |
| P08 | View original and extract subject using existing capture path | More / double tap | Preserve |
| C01 | Select, move, pinch-scale, rotate, canvas handles, lock | Canvas | Preserve |
| C02 | Duplicate, delete, reorder step/front/back, cross-day copy/move | More / arrange | Preserve |
| C03 | Accurate numeric scale/rotation for accessibility and precision | More / Transform | Preserve, no duplicate sliders in ordinary styles |
| C04 | Undo/redo, atomic save, failure retry, cancel pending edits, history compatible with old records | Commands | Preserve |
| C05 | Text/camera/photos/sticker library/paper; source thumbnail always independently reachable in capture context | Idle dock | Preserve |

## Photo shape semantics (normative)
A photo shape is a non-destructive clipping mask applied to the current photo content, not the source bytes. Mask, content crop/position, frame, object transform, opacity and shadow are distinct. Circle/square/star/stamp use 1:1 default geometry; original rectangle uses current aspect. Stamp may additionally offer landscape rectangle if reviewed. Shape changes preserve center, rotation, original media, and user crop intent, refit to new bounds without empty holes. Inverse rotation and mask geometry used for gestures. Star uses five balanced points and a restrained inner radius; stamp is a perforated paper edge, not an arbitrary sticker icon or decorative postage text. Corner radius is available only on compatible rectangular geometry, range 0…50% of shorter side; square remains square at zero and can round to circle-like at maximum. For circle/star/stamp, hide or disable incompatible corner control with accessible reason. Shape does not silently discard the previous radius: when switching back restore it. Existing rounded frame must remain visually compatible. Original photo opens unmasked. Actual paper, cover, thumbnail where appropriate, PNG/PDF export and backup use the same persisted shape. Undo restores entire prior composition. No changes to sticker modal source-photo framing.

## Interaction architecture
Idle → selected(kind,id) → inline typing or inspector(section) or transform/crop → selected → idle. One active inspector; no stack of overlapping sheets. Continuous controls preview transiently and commit once at gesture end; discrete changes commit directly; crop supports confirm/cancel. A single editor session coordinates geometry, focus, safe area, selection, commands and appearance. Retain existing draft transactions and media keys until a safe compatible migration is proven.

## Scope gates
Design review → interactive realistic demo → reviewed technical migration plan → production implementation in slices → regression and native screenshot acceptance. No unrelated navigation/calendar redesign; no forced reading-mode change; no extra fake text or sample content in production.
