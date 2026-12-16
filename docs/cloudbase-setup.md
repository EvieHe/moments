# CloudBase Setup

Moments uses Tencent CloudBase PostgreSQL as the China-first backend.

## Environment

The current development environment is:

```text
moments1-d0ginpt1r80945f2c
```

It is safe to commit the EnvId. The server API Key is **not** safe to commit.

## 1. PostgreSQL schema

The schema is versioned in:

```text
cloudbase/migrations/
```

The initial migration creates:

- `profiles`
- `spaces`
- `space_members`
- `moments`
- `moment_media`
- `invitations`

It also creates indexes, foreign keys, constraints and RLS policies. Business identity uses CloudBase `auth.uid()`; the backend uses the server API Key (`service_role`) and still performs explicit membership/author checks before private reads and writes.

## 2. Authentication

For the first deployable MVP, iOS signs in anonymously through CloudBase HTTP Auth:

```text
POST /auth/v1/signin/anonymously
```

The generated device ID and tokens are persisted locally; expired sessions are refreshed through `/auth/v1/token`. This gives every installation a real CloudBase user identity immediately, so Shared Space can be tested before Sign in with Apple is implemented.

Before first use, ensure **Anonymous Login** is enabled in CloudBase -> Authentication -> Login Methods.

Sign in with Apple will later be bound to the same CloudBase account rather than replacing the data model.

## 3. Server API Key

The CloudBase server API Key maps to PostgreSQL `service_role` and bypasses RLS. It must never appear in iOS code, repository files, screenshots or logs.

In GitHub, add exactly one Actions secret:

```text
Settings -> Secrets and variables -> Actions
CLOUDBASE_API_KEY=<server API Key>
```

The workflow maps that secret to `CLOUDBASE_APIKEY`, which is the environment-variable name read by the CloudBase Node SDK.

If a service-role key has been pasted into a chat or other non-secret surface, rotate/revoke it after the environment is successfully connected.

## 4. Deploy

Run the GitHub Actions workflow:

```text
Deploy CloudBase backend
```

It performs:

1. install Node.js and the latest CloudBase CLI;
2. authenticate to `moments1-d0ginpt1r80945f2c` with the environment API Key;
3. dry-run PostgreSQL migrations;
4. apply pending migrations;
5. verify the six public tables;
6. deploy `moments-api` as an authenticated HTTP Function;
7. call the health endpoint.

The function listens on port `9000` and is exposed at gateway path `/moments`.

## 5. Runtime architecture

```text
iOS SwiftUI
   |
   | CloudBase access_token
   v
CloudBase HTTP Gateway /moments
   |
   v
moments-api (HTTP Function)
   |
   | CLOUDBASE_APIKEY / service_role
   v
CloudBase PostgreSQL
```

The iOS API base URL is already configured as:

```text
https://moments1-d0ginpt1r80945f2c.api.tcloudbasegateway.com/moments
```

## 6. Current endpoints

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

Photo metadata already has a relational table (`moment_media`). Actual private Storage upload/download is the next milestone; do not introduce a temporary public/base64 media endpoint.
