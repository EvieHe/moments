# CloudBase Setup

Moments uses Tencent CloudBase as the China-first backend.

## 1. Create a mainland China CloudBase environment

Create a CloudBase environment in the Tencent Cloud console and enable:

- Document Database (NoSQL)
- Cloud Functions / HTTP Functions
- Cloud Storage (needed by the next media-upload milestone)

Keep the canonical full `EnvId`. Do not use an alias in deployment config.

## 2. Create database collections

Create these collections once:

- `spaces`
- `space_members`
- `moments`
- `invitations`

Recommended indexes for MVP:

- `space_members`: `(userId)` and `(spaceId, userId)`
- `moments`: `(spaceId, occurredAt desc)`
- `invitations`: `(code, status)`

The API always checks `space_members` before returning or mutating private content.

## 3. Create an environment-level API key for CI

Prefer a CloudBase environment-level API key instead of a Tencent Cloud account-level SecretId/SecretKey.

Add two GitHub Actions secrets to `EvieHe/moments`:

- `CLOUDBASE_ENV_ID`
- `CLOUDBASE_API_KEY`

No credentials are committed to the repository.

## 4. Deploy the backend

Run the GitHub Actions workflow:

`Deploy CloudBase backend`

The workflow will:

1. install Node.js 24;
2. install the CloudBase CLI;
3. bundle HTTP-function dependencies;
4. render the canonical EnvId into `cloudbaserc.json`;
5. authenticate with the environment-level API key;
6. deploy the `moments-api` HTTP function;
7. configure the authenticated gateway path `/moments`.

The HTTP function listens on port `9000` as required by CloudBase.

## 5. Obtain the HTTP Gateway URL

After deployment, open CloudBase -> HTTP Gateway and locate the route for `/moments`.

The iOS base URL should end at the gateway prefix, for example:

```text
https://<your-cloudbase-domain>/moments
```

The iOS client appends paths such as `/v1/spaces` and sends the CloudBase user AccessToken as a Bearer token.

## 6. Authentication

Production requests are rejected with HTTP 401 when CloudBase does not provide a user identity.

For local backend-only development, `MOMENTS_DEV_USER_ID` may be set only when `NODE_ENV != production`. Never configure this variable in production.

Sign in with Apple is the intended App Store login provider. The client-side provider configuration and token acquisition are a separate milestone from the app shell and API resource deployment.

## 7. Current backend endpoints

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

Photo upload is intentionally not exposed through a temporary base64 endpoint. It will use private CloudBase Storage in the next milestone.
