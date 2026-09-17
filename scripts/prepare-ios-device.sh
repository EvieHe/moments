#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IOS_DIR="$ROOT_DIR/ios"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This helper must be run on macOS because iPhone builds require Xcode." >&2
  exit 1
fi

if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "Xcode is required. Install Xcode, open it once, then run this script again." >&2
  exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  if command -v brew >/dev/null 2>&1; then
    echo "Installing XcodeGen..."
    brew install xcodegen
  else
    echo "XcodeGen is required. Install Homebrew or XcodeGen, then run this script again." >&2
    exit 1
  fi
fi

cd "$IOS_DIR"
echo "Generating Moments.xcodeproj..."
xcodegen generate

echo "Opening Moments.xcodeproj..."
open Moments.xcodeproj

cat <<'EOF'

Moments is ready for device signing.

In Xcode:
1. Xcode > Settings > Apple Accounts: sign in with your Apple Account if needed.
2. Select the Moments project, then target Moments > Signing & Capabilities.
3. Keep Automatically manage signing enabled and choose your Team.
4. If Xcode reports the bundle identifier is unavailable, change it to a unique identifier.
5. Connect/unlock your iPhone, enable Developer Mode if iOS asks, and choose it as the run destination.
6. Press Run.

The app is configured to use the real CloudBase backend; it does not silently fall back to local JSON when online configuration is missing.
EOF
