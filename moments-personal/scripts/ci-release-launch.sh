#!/usr/bin/env bash
# Release startup is a separate real launch gate, not a compilation assertion.
set -euo pipefail
cd "$(dirname "$0")/.."
BUNDLE="${MOMENTS_SMOKE_BUNDLE:-com.eviehe.moments.personal}"
ROOT="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
BUILD="$ROOT/MomentsReleaseSmoke"
CACHE_FLAGS=()
if [[ "${MOMENTS_DISABLE_RELEASE_CAS:-}" != 1 ]]; then
  CACHE_FLAGS=(COMPILATION_CACHE_ENABLE_CACHING=YES COMPILATION_CACHE_ENABLE_DIAGNOSTIC_REMARKS=YES COMPILATION_CACHE_CAS_PATH="$ROOT/MomentsReleaseSmoke-CAS")
fi
UDID=""
# Sim-only fixture support; no fixture is loaded on the cold-launch path.
# Use identical settings below so the UI step reuses the optimized build.
FIXTURE_FLAGS='$(inherited) MOMENTS_RELEASE_UI_FIXTURES'
cleanup() {
  if [[ -n "$UDID" ]]; then
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
  fi
}
trap cleanup EXIT
# Each expensive phase has its own deadline; never consume startup/UI budget in Swift compilation.
budget() { python3 scripts/ci-phase-budget.py "$@"; }
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
RUNTIME="$(xcrun simctl list runtimes -j | jq -r '[.runtimes[] | select(.isAvailable and (.name | startswith("iOS")))][-1].identifier')"
DEVICE="$(xcrun simctl list devicetypes -j | jq -r '[.devicetypes[] | select(.name | test("^iPhone (16|17)$"))][-1].identifier')"
if [[ -z "$DEVICE" || "$DEVICE" == null ]]; then
  DEVICE="$(xcrun simctl list devicetypes -j | jq -r '[.devicetypes[] | select(.name | startswith("iPhone"))][-1].identifier')"
fi
[[ -n "$RUNTIME" && "$RUNTIME" != null && -n "$DEVICE" && "$DEVICE" != null ]]
UDID="$(xcrun simctl create Moments-Release-Smoke "$DEVICE" "$RUNTIME")"
# Compile the optimized app and UI-only runner once using the same destination
# and settings for both smoke phases. No unit bundle or @testable import.
phase_start=$SECONDS
BUILD_ARGS=(-project MomentsPersonal.xcodeproj -scheme MomentsPersonalReleaseSmoke
  -configuration Release -destination "platform=iOS Simulator,id=$UDID"
  -derivedDataPath "$BUILD" ARCHS="$(uname -m)" CODE_SIGNING_ALLOWED=NO
  ENABLE_TESTABILITY=NO SWIFT_ACTIVE_COMPILATION_CONDITIONS="$FIXTURE_FLAGS"
  -parallel-testing-enabled NO)
budget 3000 xcodebuild "${BUILD_ARGS[@]}" ${CACHE_FLAGS[@]+"${CACHE_FLAGS[@]}"} -showBuildTimingSummary build-for-testing \
  2>&1 | tee "$ROOT/MomentsReleaseSmoke-build.log"
echo "Release smoke timing: optimized app and UI runner build-for-testing $((SECONDS-phase_start)) seconds"
phase_start=$SECONDS
APP="$BUILD/Build/Products/Release-iphonesimulator/MomentsPersonal.app"
test -d "$APP"
# build-for-testing only needs the destination ID. Keep the simulated
# device shut down during whole-module optimization on the shared runner.
if [[ "$(xcrun simctl list devices -j | jq -r --arg id "$UDID" '.devices[][] | select(.udid==$id) | .state')" == "Shutdown" ]]; then
  budget 120 xcrun simctl boot "$UDID"
fi
# A fresh iOS runtime may spend >120s in Apple system data migration.
# Bound simulator readiness separately; never extend the app launch assertion.
echo "Waiting for fresh simulator system migration and SpringBoard readiness"
budget 300 xcrun simctl bootstatus "$UDID" -b
budget 90 xcrun simctl install "$UDID" "$APP"
# On a cold runner the installed app's container may still be registering.
# Bound this read independently of the three 30s launch checks below.
echo "Resolving installed Release data container"
DATA="$(budget 90 xcrun simctl get_app_container "$UDID" "$BUNDLE" data)"
[[ -n "$DATA" && -d "$DATA" ]] || { echo "::error::Missing Release data container"; exit 1; }
MARKER="$DATA/tmp/Moments-release-ready"
for attempt in 1 2 3; do
  # The newly installed app has not run yet; later starts follow explicit termination.
  rm -f "$MARKER"
  echo "Release startup attempt $attempt: launching from stopped state"
  launched="$(SIMCTL_CHILD_MOMENTS_RELEASE_SMOKE=1 budget 30 xcrun simctl launch "$UDID" "$BUNDLE")"
  echo "$launched"
  pid="${launched##*: }"
  [[ "$pid" =~ ^[0-9]+$ ]]
  alive() {
    local state
    state="$(ps -p "$pid" -o stat= 2>/dev/null)" || return 1
    [[ -n "$state" && "$state" != *Z* ]]
  }
  for second in {1..30}; do
    if ! alive; then echo "::error::Release startup process died (attempt $attempt)"; exit 1; fi
    [[ -f "$MARKER" ]] && break
    sleep 1
  done
  [[ -f "$MARKER" && "$(cat "$MARKER")" == home-mounted ]] || {
    echo "::error::Release startup did not mount home (attempt $attempt)"; exit 1;
  }
  for second in {1..8}; do
    alive || { echo "::error::Release app died after mounting home (attempt $attempt)"; exit 1; }
    sleep 1
  done
  echo "Release startup attempt $attempt: home mounted and process survived"
  # simctl terminate returning alone is not evidence of a completed process exit.
  # Require the prior PID to be gone before deleting its marker or launching again.
  echo "Release startup attempt $attempt: terminating PID $pid"
  budget 30 xcrun simctl terminate "$UDID" "$BUNDLE"
  for second in {1..30}; do
    if ! alive; then break; fi
    sleep 1
  done
  if alive; then
    echo "::error::Release process did not stop (attempt $attempt, PID $pid)"
    exit 1
  fi
done
echo "Verified Release launch: three cold starts, including same-container relaunches."

# The 52.1 regression was not a launch failure: the first layout dock
# exhausted the device main-thread stack after a successful import.
# Exercise optimized builds beyond the home marker using real editor UI.
# The last cold-start process has already been verified stopped.
echo "Release smoke timing: simulator install and three cold starts $((SECONDS-phase_start)) seconds"
phase_start=$SECONDS
# Use the exact binaries just exercised above; do not implicitly build again.
budget 720 xcodebuild "${BUILD_ARGS[@]}" \
  -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testKitPhotoLayoutSeparateFromStickerTemplates \
  -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testAppliedMultiLayoutRestoresIndividualPhotoAndStickerEditing \
  -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testPhotoReaderPreviewAndStyleCancelPreserveOriginal \
  test-without-building 2>&1 | tee -a "$ROOT/MomentsReleaseSmoke-build.log"
echo "Release smoke timing: three editor UI tests $((SECONDS-phase_start)) seconds"
echo "Verified Release editor smoke: group dock/menu, multi-select, photo editing."
