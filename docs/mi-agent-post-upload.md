# Mi generated post delivery — operations guide

The user-facing tab is https://mi.eviehe.cn/#posts. One post contains ordered generated images, title, body, and tags. The app provides authenticated ZIP download and one-click caption copy.

## Authorized agent delivery

Use the existing isolated `ops/mi-material-studio` branch in EvieHe/moments. Do not put image bytes, caption text, password, upload token, private certificate key, or plaintext metadata into a public commit or workflow log.

1. Generate an ephemeral RSA-3072 certificate and private key in a private local directory. Keep the private key local. Replace only the public certificate in `.github/workflows/mi-post-upload-grant.yml`; a push restricted to that workflow path starts the grant workflow. For an actual upload, the server-side expiry can be at most 15 minutes; the initial acceptance grant was 180 seconds.
2. The workflow uses the existing pinned SSH authorization and encrypts the single-use token to that certificate with CMS AES-256-GCM. Read only the ciphertext marker `MI_POST_GRANT_CIPHERTEXT`, decrypt locally, and keep the token out of logs and messages.
3. Prepare a local ZIP archive with `post.json` and 1–30 images in the intended order. Each image must be PNG/JPEG/WebP/GIF, at most 8 MiB. ZIP limit 128 MiB. Names must be simple ASCII filenames such as `01.png`. The manifest is:

```json
{"title":"Post title","body":"Post body","tags":["tag1","tag2"],"images":["01.png","02.png"]}
```

4. POST the ZIP to `https://mi.eviehe.cn/api/agent/posts` with `Content-Type: application/zip` and `Authorization: Bearer <single-use token>`. Use a local script that reads the decrypted token directly from a private file, not a literal shell command or tool output. HTTP 201 returns an ID and image count. The token is consumed on success and cannot read, delete or change any existing data. Never upload real user data for tests; verify created posts only as authorized.
5. Remove local private key, decrypted token and staging files after the upload. User can access the post via their existing session; do not auto-publish to Xiaohongshu. Do not alter other projects or Caddy.

The deployment workflow is restricted to its own path; grant workflow updates do not redeploy the app. No persistent public writing credential is shared. The live scoped upload, listing, ZIP download, token replay rejection and cleanup were verified in run 51457182395. Grant ciphertext retrieval and HTTPS scoped endpoint validation passed in run 51457500118.
