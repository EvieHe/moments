# Moments 1.0 MVP

## User loop

1. Sign in.
2. Create or enter a personal space.
3. Add a moment with text, mood, time and photos.
4. Revisit it in Timeline.
5. Find it again in Calendar.
6. Invite one person into a shared space.
7. Both people can add and revisit moments.

## P0 screens

- Onboarding / Sign in
- Timeline
- Create Moment
- Calendar
- Space
- Settings / Delete Account

## P0 acceptance criteria

- First-time user can reach the app shell without manual database setup.
- A text-only moment can be created and survives app restart.
- A photo moment can upload to private cloud storage and render again.
- Timeline sorts by `occurredAt` descending.
- Calendar marks days that contain at least one moment.
- A space member can read the space; a non-member cannot.
- Invite code can add exactly one authorized user to a shared space.
- Account deletion removes the user's private data according to the product deletion policy.

## Explicitly not 1.0

- AI writing or AI chat
- Public profiles / discovery
- Comments / likes
- Weather / music enrichment
- Video
- Android / Web
- Widgets
- Annual recap
- Advanced themes

## Delivery order

1. App shell + local mock data
2. CloudBase auth adapter
3. CloudBase API client
4. Create Moment
5. Timeline
6. Photo upload
7. Calendar
8. Shared Space + invite
9. Delete account / privacy
10. TestFlight and App Store submission
