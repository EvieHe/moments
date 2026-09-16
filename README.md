# Moments

A private, beautiful timeline for everyday life — record photos, words, mood and time, and share selected spaces with people you care about.

## MVP

- iOS app built with SwiftUI
- Timeline and calendar views
- Create a moment with text, mood, time and photos
- Personal and shared spaces
- Tencent CloudBase backend for China-first availability

## Architecture

```text
iOS / SwiftUI
    |
    | HTTPS
    v
CloudBase HTTP API / HTTP Functions
    |-- Auth
    |-- Database
    |-- Cloud Storage
    `-- Shared-space authorization
```

See `docs/architecture.md` and `docs/mvp.md` for the implementation plan.
