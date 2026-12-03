# Interaction and layout contract

## Editor state
Read → Edit idle → Selected(objectID) → Transforming(objectID) / Style / Arrange / Text input → Selected → Idle. Add tray, system camera/library, photo preview and target calendar are explicit substates. Returning restores page, scroll, selection when sensible; sheet cancel has no mutation. Done flushes pending save and hides tools; read and edit render identical paper. Keyboard dismiss returns to selection. A blank new page or empty text object is not persisted as a visible record.

## Gestures and conflict resolution
| Gesture | Object | Empty paper |
|---|---|---|
| Tap | select (locked remains selectable to unlock) | deselect or initial write hint |
| Double tap | text edit / photo or sticker source | none |
| Drag | move immediately, lock target at begin | scroll |
| Two fingers | combined scale/rotation about object center; one transaction | zoom view |
| Handles | scale corners, rotate handle; large hit target | none |
| Long press | contextual actions | add shortcuts |
| Edge swipe | do not steal active transform | read adjacent/back |
During photo lift the primary touch owns the session until end; secondary touch targets dates/month, not transforms. In collection drag the tray must not steal primary touch. Use stable window coordinates and conversion to paper coordinates. Transitions must be interruptible. Prefer 44pt hit regions; avoid overlaying toolbar on landing area. Reduced motion still gives explicit status.

## Placement
Default tap insertion finds free space near viewport center, extends paper if needed. Multi-select import arranges with deterministic spacing. Existing contents never shift unexpectedly. Drop preview equals persisted transform; clamp/extend based on rotated bounds, not unrotated rectangle. After success select the object, show feedback + Undo; original thumbnail remains tappable even while selection is active. On invalid release no writes; retry holds media, date and idempotency key until resolved. Preserve entry origin, current editing date and target independently. Source photo remains accessible after relaunch for each sticker.

## Style
Style tray uses live thumbnails, no full-page navigation. Sticker edge choices original/white/cream/dark/paper-card; width 1–6 logical pt; shadow toggle; default narrow white and subtle shadow. Contour generated from alpha, not rectangular border or four-offset shadows. Photo frame/crop preserve original. Text defaults legible; offer few font/color controls. Apply each gesture as one undo unit, not every frame. Style changes preview live and commit on completion; Cancel restores previous. Locked objects cannot transform but remain unlockable.

## Layout quality gate
Near-white neutral UI; paper texture subtle; rough follows theme. Four-column material grid at all supported iPhone widths, short English dates, no decorative labels. At 320/375/390/430pt widths, keyboard, safe areas and sheet detents: controls reachable, no clipped text, no overlap with active drag, no unintended scroll jumps. Long Chinese/English content and Dynamic Type must remain usable; VoiceOver alternatives for placement and transforms. Reading never exposes selection handles. No synthetic sample assets in production.
