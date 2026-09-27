# Moments iPhone MVP acceptance

This checklist defines the acceptance boundary for the first real-device build. The goal is to verify the online text/mood/time Moments loop before photo storage and Shared Space UI are added.

## Build identity

- Bundle ID: `com.eviehe.moments`
- Minimum iOS: 17.0
- Backend: Tencent CloudBase environment `moments1-d0ginpt1r80945f2c`
- API: `https://moments1-d0ginpt1r80945f2c.service.tcloudbase.com/moments`
- Authentication for this milestone: CloudBase anonymous auth with Keychain-persisted session

## P0 — installation and startup

- [ ] App installs on a physical iPhone.
- [ ] App launches without crashing.
- [ ] No local/mock fallback is used if the backend configuration is broken; a visible error is shown instead.
- [ ] First launch can authenticate and load the Personal Space from the online backend.
- [ ] Killing and reopening the app keeps the same anonymous account/session.

## P0 — create and persist a Moment

- [ ] Tap the floating `+` button.
- [ ] Enter text.
- [ ] Select or clear a mood.
- [ ] Set an occurrence date/time.
- [ ] Tap Save once; duplicate records are not created by the UI.
- [ ] The sheet closes only after a successful save.
- [ ] The new Moment appears in Timeline.
- [ ] Pull-to-refresh keeps the Moment visible.
- [ ] Force-quit and reopen the app; the Moment is still present.

## P0 — Calendar retrieval

- [ ] Open Calendar.
- [ ] The day containing the saved Moment has a dot.
- [ ] Tap that day.
- [ ] The saved text, mood and time are shown.
- [ ] Moving to adjacent months does not crash or corrupt the selected day.

## P0 — online-data proof

Use a distinctive test record such as `iphone acceptance <date/time>`.

- [ ] Create it on the iPhone.
- [ ] Force-quit the app.
- [ ] Reopen with network enabled and verify it remains.
- [ ] The app must not silently switch to LocalMomentRepository when CloudBase is unreachable.

## P1 — interaction and layout review

Review on the actual target iPhone, not only Simulator:

- [ ] Timeline title, day headers and cards have comfortable hierarchy and spacing.
- [ ] Floating `+` does not overlap the tab bar or home indicator.
- [ ] TextEditor remains usable with the keyboard visible.
- [ ] Save/Cancel buttons remain reachable with the keyboard open.
- [ ] Saving shows progress and prevents repeated taps.
- [ ] Calendar cells have comfortable hit targets.
- [ ] Long Moment text wraps without clipping or horizontal scrolling.
- [ ] Dynamic safe areas (notch/Dynamic Island/home indicator) do not cover content.

## Explicitly out of scope for this milestone

These are intentionally not part of this acceptance build and should not be treated as defects yet:

- Photo upload/persistence
- Shared Space invite/join UI
- Sign in with Apple
- Account deletion
- TestFlight/App Store distribution
- AI features

## Exit criteria

This milestone passes when a physical iPhone can complete this loop against the production-like CloudBase backend:

`launch → authenticate → Personal Space → create Moment → Timeline → Calendar → force quit → reopen → Moment still exists`
