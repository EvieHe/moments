# Moments · Monthly Memory Cover

This branch iterates on the existing Moments home page. There is **no separate carousel screen, no preview entry, and no second navigation flow**.

The home calendar previously showed one large photo cover from the current month. When the month contains two or more photo memories, that very same position now displays an interactive, layered memory carousel. One photo retains the existing single-cover composition; zero photos retain the original date-led cover.

- All carousel cards are existing MemoryEntry data and device-local images; no remote photos, fake journal items, or network requests.
- Tapping the center card opens the existing EntryDetail sheet. Tapping a side card focuses it.
- Auto-advance happens every ~5.6 seconds while the calendar is active, and defers after user interaction.
- Horizontal swiping rotates cards without deliberately hijacking vertical scrolling. Manual pause available.
- Autoplay stops when the app backgrounds, a detail opens, or VoiceOver / Reduce Motion is active.
- The daily calendar, writing, backups and nearby-device sync remain untouched.

Quick local preview:
1. git fetch origin && git switch feat/moments-carousel-preview
2. cd moments-local && xcodegen generate && open MomentsLocal.xcodeproj
3. Run the Moments scheme in iPhone Simulator.
4. Create at least two entries with photographs in the same calendar month to see the carousel.

Only build verification is expected for this preview; no unit-test work is required.
