# V2 traceable acceptance matrix
Status values: NOT IMPLEMENTED / CODE ONLY / CI PASS / DEVICE PASS / BLOCKED. CI pass does not imply device pass. Each item requires actual entry, expected end state, cancel/failure and cold restart where relevant.

| ID | Scenario / measurable pass condition | Journey |
|---|---|---|
| A01 | + opens today, tap text and type, Done; cold start finds same record from 3 entries; blank doesn't appear | J01 J09 |
| A02 | Camera direct entry, capture, Keep; denial/cancel returns original editor without mutation | J02 |
| A03 | Photos direct entry, one preview and multiple auto-place; cancellation/large/iCloud/error handled | J03 |
| A04 | Sticker tray opens 4 columns of real library, tap adds at free position and selects, no date step | J07 |
| A05 | Collection tray drag retains touch through dismissal, multi-add and empty capture work | J07 |
| A06 | Add several objects of every kind; no overlapping default placement when room; paper grows | J01 J03 J07 |
| B01 | All object kinds move directly, same preview and saved location | J08 |
| B02 | All object kinds pinch and handles scale, rotate freely, combined gesture; restart retains transform | J08 |
| B03 | Sticker contour styles/width/shadow/reset live preview; cancel and persistence; other instance unchanged | J08 |
| B04 | Photo crop/frame/replace and original preview; media unchanged | J08 |
| B05 | Text edit/width/size/font/color/alignment; wrapping and long content | J08 |
| B06 | Duplicate, arrange, lock/unlock all kinds; correct stacking and stable IDs | J08 |
| B07 | Delete/undo/redo and gesture history; one command per gesture, unrelated data intact | J08 |
| B08 | Copy/move to another date, atomic and correct source/target | J08 |
| B09 | Paper preview/change/undo and theme preserve layout/colors | J08 |
| C01 | Real photo long hold → continuous drag out → source retreats → valid paper drop/select; no extra tap | J04 |
| C02 | Hover and second finger date/month, release only in target paper; no stale/duplicate placement | J05 |
| C03 | Original corner accessible while selected; second lift and cross-date repeat; source dates correct | J06 |
| C04 | Invalid/background/system cancellation/recognition error preserve context, no ghost | J04 J05 |
| C05 | Save failure retains source/target/id/position; retry once, discard explicit; process death recovery | J04 |
| D01 | Calendar/Timeline/Covers same records; draft discovery, search/date locate, retained scroll/month | J09 |
| D02 | Read identical paper, adjacent swipe, image/PDF export, whole-page delete/recover | J09 |
| D03 | Collection search/recent/name/usage/source/multi-select/remove; reuse after source deleted; placements intact | J10 |
| D04 | Backup large notebook, checksum, restore/cancel/failure, old data migration, no data loss | J11 |
| D05 | Privacy lock, storage management, recent delete, default paper/theme persistence | J11 |
| D06 | 320/375/390/430pt, keyboard, six-row calendar, long text, many objects, 3 themes, VoiceOver/reduced motion | All |
| D07 | 365 pages/1000 stickers, ordinary feedback ≤100ms, page open target ≤300ms, save ≤500ms or visible progress; measure on named device | All |

## Release gate
Review product completeness by every matrix item, user path from normal entry to cold restart, interaction count, all page states (empty/loading/error/success/cancel), layout screenshots at sizes, gesture interruption, persistence/undo, migration, performance and accessibility. Record test name, commit, CI link, actual device/OS and result. No unchecked capability is advertised as finished. Demo substitutes must be labeled; mocked Vision/fixtures are not real camera or physical touch proof.
