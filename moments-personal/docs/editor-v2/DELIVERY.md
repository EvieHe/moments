# Delivery and evidence
Baseline R1 e8905e2: GitHub Actions run 47055296894 concluded success. Existing architecture and device gaps remain. Product V2 approved; no V2 behavior is accepted merely by this document.

| Stage | Scope | Exit gate | State |
|---|---|---|---|
| M1 | Complete normal-entry interaction prototype, actual collection, photo import, selection/style/transform/history, persistence, representative navigation and capture simulation | All demo-capable A/B journeys exercised; native-only behaviors labeled | Not complete |
| M2 | Native unified objects, renderer, migration, commands, asset tray, style controls | A01–B09 CI + layout evidence; device gestures separate | Not complete |
| M3 | Integrate uninterrupted real photo lift/cross-date/return/retry | C01–C05 CI + real device | Not complete |
| M4 | Global browsing, search, library management, export/recovery | D01–D03 verified | Not complete |
| M5 | Backup, privacy, performance, accessibility, polish | D04–D07 plus full regression | Not complete |

Maintain a per-commit implementation ledger with exact IDs and limitations. Do not skip M1 review because a feature exists in code. Compatible native fixes can be landed independently while the prototype matures; do not replace proven capture with mock. Before each commit re-read current head, verify changed files, run available tests, and preserve prior functionality. User has approved design, so reversible implementation does not require individual approvals; material product deviations do.

## Native compatibility increment N1a (CI pending)
Direct camera/library and text focus entries; editor four-column library tray taps to auto-place and select; original thumbnail remains accessible while selected. A02/A03/A04/C03 are partial CODE ONLY; physical camera/library, multi-select, tray dragging, collision avoidance beyond fixed candidate spots, unified paper and remaining requirements are open. Added editor-tray entry regression test. This does not satisfy M1 or M2 in full.
