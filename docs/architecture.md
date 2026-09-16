# Moments Architecture

## Goal

Ship the smallest iOS-first version that supports the complete loop:

`capture -> organize -> revisit -> share`

## System boundary

```text
+---------------------+
| iOS / SwiftUI       |
|                     |
| Timeline / Calendar |
| Create Moment       |
| Shared Space        |
+----------+----------+
           |
           | HTTPS + CloudBase AccessToken
           v
+-----------------------------+
| Tencent CloudBase           |
|                             |
| App Auth                    |
| HTTP API / HTTP Function    |
| Cloud Database              |
| Cloud Storage               |
+-----------------------------+
```

## Principles

1. Native iOS uses CloudBase HTTP APIs; do not embed Web SDK flows into the app.
2. The client never receives Tencent Cloud SecretId/SecretKey.
3. All user content is private by default.
4. Space membership is the authorization boundary.
5. Media objects use opaque storage paths; persisted records store paths rather than long-lived public URLs.
6. 1.0 excludes AI, public social feeds, comments, likes, Android, widgets and video.

## Core resources

### Collections

- `profiles`
- `spaces`
- `space_members`
- `moments`
- `moment_media`
- `invitations`

### Storage layout

```text
moments/{spaceId}/{momentId}/{mediaId}.jpg
```

### API surface

```text
GET    /health
GET    /v1/spaces
POST   /v1/spaces
GET    /v1/spaces/:spaceId/moments
POST   /v1/spaces/:spaceId/moments
DELETE /v1/moments/:momentId
POST   /v1/spaces/:spaceId/invitations
POST   /v1/invitations/:code/join
```

The API layer must resolve the current CloudBase user identity and verify membership before reading or mutating a space.

## Authentication

The iOS app authenticates against CloudBase App Auth over the official HTTP API and sends the resulting AccessToken for subsequent calls. Management credentials remain server-side only.

Sign in with Apple is the target 1.0 user-facing provider. During local development, a development auth provider can be enabled separately so UI work is not blocked by Apple entitlement setup.

## Deployment

- Region: mainland China CloudBase environment.
- Backend: CloudBase HTTP Function or CloudRun service.
- Media: CloudBase Cloud Storage.
- CI: GitHub Actions; no long-lived Tencent Cloud credentials are committed to the repository.

The exact `EnvId` must be explicitly configured for every deployment and runtime environment.
