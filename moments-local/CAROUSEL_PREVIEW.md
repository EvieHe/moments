# Moments · Card Carousel Interaction Preview

Git branch: feat/moments-carousel-preview

This isolated branch exists for visual and tactile review in the iPhone simulator. Debug builds launch a five-card 3D carousel with automatic looping, swipes, a pause control and a detail sheet. Tap "进入 App" to open Moments. Release builds open Moments directly.

No demonstration records are written to the user's notebook. Existing storage and nearby sync functionality remain unchanged.

## Quick preview (no tests)

1. git fetch origin && git switch feat/moments-carousel-preview
2. cd moments-local && xcodegen generate && open MomentsLocal.xcodeproj
3. Select Moments and an iPhone simulator in Xcode; press Run.

Demo photographs are loaded from Unsplash over the Internet. Offline, the cards use gradient fallbacks and remain interactive.

## Interaction rules

- Center card has highest visual priority. Two side cards overlap with moderate 3D perspective and subtle depth.
- Spring animation lasts about 0.68 seconds. The automatic interval is 5.2 seconds.
- Manual swipes pause automatic advances long enough for reading; tapping a side card focuses it and tapping the center card opens its details.
- The user can pause animation at any time. Auto rotation stops when a detail is open, the app is backgrounded, VoiceOver is running, or Reduce Motion is enabled.
- No source images or animation assets are copied from the referenced Dribbble work.

This is a concept implementation, not a merged production feature. Wait for the user's visual approval before wiring real diary data.
