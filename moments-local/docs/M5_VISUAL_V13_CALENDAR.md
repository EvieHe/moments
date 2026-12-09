# V1.3 · Calendar feedback

- Remove generic calendar panel outline; retain the approved ivory background, selected/today ink rings, existing photos and month swipe.
- Three new generated transparent watercolor crops: month-prev (39×60), month-next (38×60), add-paint (144×140). They are distinct raster assets, not simulated rounded rectangles. Preserve 44pt month controls, 48pt add control, original layout and actions. Source blobs verified against extracted PNGs.
- Render day numbers via Calendar.component(.day, from:) without localized 日 suffix in all date cells and selected-date heading.
- Today uses one exclusive long-press/tap gesture instead of competing Button and long-press recognizers. Stationary hold 0.55s, movement tolerance 16pt. Short tap selects; store one-way checkInIfNeeded prevents repeat holds undoing a check-in. Retain success feedback, point rules, historical date restriction, VoiceOver action and month swipe.
- Added store persistence/idempotency test and asset presence tests. Actual touch/scroll arbitration, appearance and native build still require simulator/device validation. No claim that user-reported gesture issue is verified fixed before physical testing.
