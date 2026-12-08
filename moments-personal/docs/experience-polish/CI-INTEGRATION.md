# iOS CI integration ownership and delivery
Updated 2026-12-08. Integration owner owns integration/ios-v1, common code, CI policy, failure triage, test and artifact verification. Specialist owners retain their branch and business requirements; never push into another live branch without coordination. No automated release. No source branch deleted or force-pushed.
## Pinned candidate inputs
- feat/moments-personal 949a0ae (base; checkpoint only).
- feat/vector-kit-visual-polish 3fea957 (descends vector-template-kit-v1 and vector-kit-native-components; earlier refs superseded as delivery candidates).
- feat/sticker-library-batch a965021 (actual tested code 9599421; docs-only descendants; full 47958624878 Linux/both SDKs/unit green, UI pending at inspection).
- feat/object-atlas-layout a95f65b (draft PR #5; native both SDKs passed, known old template assertion / localization failure and launch timeout). Preserve Atlas source and UI tests; integration uses same shared template proposal/apply; do not mark Atlas accepted.
- notebooks-architecture already ancestor of main iOS; no duplicate gate. Android/miniprogram and release preparation are separate; not included.
- ci/moments-runner-efficiency 12ea18f independently changes workflow/runner scripts. Inspect its failure-first gate and measured lane policy before adoption; do not replace test coverage while new integrated source is unverified.
## Ownership and acceptance
Every fix has a ledger ID, exact failing test and root cause (or unresolved diagnosis). Shared fix lands once on integration, specialist can synchronize a reviewed patch; no force pushes or blind cherry-picks. Current integration candidate is not a production release. Use existing iteration, explicit checkpoint and full release scopes per AGENTS.md; full gate is mandatory after shared code/persistence/routing/merged branches. No deleted/skipped tests, no weakened assertions, no repeated obsolete snapshots. Compare exact SHA before retries and distinguish runner queue/cancel/launch failure from actual app behavior. Verify full inventory, both SDK builds, unit, every UI shard, real native screenshots/export, data preservation, physical-only gates before release.
## Common repair and known risks
- SL explicit logical center (preferVisibleGeometry:false), plus template successful target select/reveal and test diagnostics retained. This is a shared business fix, requires native UI reproduction.
- Template text old incorrect title assertion already corrected in f36f472; do not reintroduce it from Atlas. Existing full test matrix retained.
- Atlas resource/review candidate mismatch: add exact Chinese draft key to R01-COPY-CANDIDATES.json alongside en/zh resource; translation still pending user review.
- Atlas shape sampling full bitmap coordinates intentionally kept; other templates exact alpha trim. Atlas alternative preview uses cancellable async and stale variant protection. No destructive media or changed existing layout.
- No integration merge to main until full successful gate and visual checks. Prior failed UI paths (placement, independent text cold restart, batch reverse sweep, notebook confirm, Atlas alternative) remain open until actual passing tests.
