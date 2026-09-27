# iOS Development

## Requirements

- macOS
- Xcode 16+
- iOS 17+
- XcodeGen

Install XcodeGen if needed:

```bash
brew install xcodegen
```

Generate the project:

```bash
cd ios
xcodegen generate
open Moments.xcodeproj
```

## Local mode

When `MOMENTS_API_BASE_URL` is unset, the app automatically uses `LocalMomentRepository`.

Local mode already persists text, mood and time to Application Support so the app can be designed and tested before CloudBase is ready.

## CloudBase mode

Set the build setting:

```text
MOMENTS_API_BASE_URL=https://<your-cloudbase-domain>/moments
```

The app then switches to `CloudBaseMomentRepository` without changing any feature UI.

A valid CloudBase user AccessToken must be placed in the session store before production API calls. The current branch keeps token acquisition separate from the app shell so Sign in with Apple / CloudBase provider configuration can be implemented cleanly in the next milestone.

## Current UI

- Timeline
- Calendar
- Create Moment
- Space switcher
- Local persistence
- Photo selection and preview

Cloud storage upload, Sign in with Apple and invite-code UI are the next integration steps.
