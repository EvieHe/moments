# Moments TestFlight one-time setup

This document is intentionally limited to the one-time Apple setup needed to make `.github/workflows/testflight.yml` fully automatic. After this is complete, normal Moments releases do not require connecting an iPhone to Xcode.

## What is already automated

The repository already contains a manual GitHub Actions workflow named **Upload Moments to TestFlight**. Once the Apple credentials below are configured, it will:

1. check that all required Apple delivery credentials are present;
2. require Xcode 26 or newer;
3. generate the Xcode project with XcodeGen;
4. authenticate `xcodebuild` with an App Store Connect API key;
5. archive the Release build for generic iOS;
6. use automatic cloud signing/provisioning;
7. assign a unique build number from the GitHub Actions run number;
8. upload the archive to App Store Connect / TestFlight.

The API private key is materialized only inside the ephemeral GitHub Actions runner and must never be committed to the repository.

## Apple prerequisites

TestFlight distribution requires an active Apple Developer Program membership. A free Apple Account is enough for local Xcode installation on a personal iPhone, but not for TestFlight/App Store Connect distribution.

Before the first upload:

- accept any pending Apple Developer/App Store Connect agreements;
- register or make available the bundle ID `com.eviehe.moments`;
- create an iOS app record in App Store Connect before uploading the first build;
- keep the App Store Connect app record bundle ID identical to `com.eviehe.moments`.

Suggested first app record values:

- Platform: iOS
- Name: Moments
- Bundle ID: `com.eviehe.moments`
- SKU: `moments-ios-001`
- Primary language: choose the language intended for the first App Store listing

## Create the App Store Connect API key

In App Store Connect, open **Users and Access → Integrations → App Store Connect API**.

If API access has not yet been enabled, the Account Holder must request access first. Once available, create an API key with enough permission to manage signing/distribution for Moments (Developer or an appropriately scoped higher role).

Record these values:

- Key ID
- Issuer ID
- downloaded `.p8` private key
- Apple Developer Team ID

The `.p8` private key can only be downloaded once. Store it securely and never commit it.

## Add GitHub Actions repository secrets

In the `EvieHe/moments` repository, configure these four Actions secrets:

| Secret | Value |
| --- | --- |
| `APPLE_TEAM_ID` | Apple Developer Team ID |
| `APP_STORE_CONNECT_KEY_ID` | API Key ID |
| `APP_STORE_CONNECT_ISSUER_ID` | API Issuer ID |
| `APP_STORE_CONNECT_PRIVATE_KEY_B64` | base64 of the downloaded `.p8` file |

On macOS, convert the private key to the required one-line secret with:

```bash
base64 -i AuthKey_<KEY_ID>.p8 | tr -d '\n'
```

Paste only the command output into `APP_STORE_CONNECT_PRIVATE_KEY_B64`.

## First TestFlight delivery

After the four secrets are configured, delivery can be started in either of two ways:

1. manually run **Upload Moments to TestFlight** from GitHub Actions; or
2. update the repository root file `.testflight-trigger` on `feat/mvp-v1-cloudbase`.

The second option exists so the connected GitHub workflow can be triggered without asking the tester to operate Xcode or repeat release steps. Push-triggered builds use marketing version `1.0.0`; manual dispatch can override the marketing version.

A successful run means the archive was signed and submitted to App Store Connect. Apple still needs to process the uploaded build before it becomes visible in TestFlight.

## Normal workflow after one-time setup

For subsequent acceptance builds the desired process is:

```text
code change
→ backend CI + iOS CI
→ automatic regression checks
→ trigger TestFlight delivery for an acceptance candidate (workflow dispatch or `.testflight-trigger`)
→ GitHub Actions signs and uploads
→ tester installs/updates from TestFlight
```

No local certificate or provisioning profile should be committed to GitHub, and routine releases should not require manually connecting the iPhone to Xcode.
