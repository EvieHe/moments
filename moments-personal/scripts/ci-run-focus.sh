#!/usr/bin/env bash
set -euo pipefail
PLAN="$RUNNER_TEMP/focused-tests.json"
LOG="$RUNNER_TEMP/MomentsPersonal-focused.log"
RESULT="$RUNNER_TEMP/MomentsPersonal-focused.xcresult"
python3 - "$PLAN" <<'PY' > "$RUNNER_TEMP/focused-ids.txt"
import json, sys
for item in json.load(open(sys.argv[1])):
    print(item)
PY
FLAGS=()
while IFS= read -r test_id; do FLAGS+=("-only-testing:$test_id"); done < "$RUNNER_TEMP/focused-ids.txt"
[[ ${#FLAGS[@]} -gt 0 ]]
RUNTIME="$(xcrun simctl list runtimes -j | jq -r '[.runtimes[] | select(.isAvailable and (.name | startswith("iOS")))][-1].identifier')"
DEVICE="$(xcrun simctl list devicetypes -j | jq -r '[.devicetypes[] | select(.name | test("^iPhone (16|17)$"))][-1].identifier')"
if [[ -z "$DEVICE" || "$DEVICE" == null ]]; then
  DEVICE="$(xcrun simctl list devicetypes -j | jq -r '[.devicetypes[] | select(.name | startswith("iPhone"))][-1].identifier')"
fi
[[ -n "$RUNTIME" && "$RUNTIME" != null && -n "$DEVICE" && "$DEVICE" != null ]]
UDID="$(xcrun simctl create MomentsPersonal-Focused "$DEVICE" "$RUNTIME")"
trap 'xcrun simctl shutdown "$UDID" || true; xcrun simctl delete "$UDID" || true' EXIT
xcrun simctl boot "$UDID"
# Compile while the simulator boots, then run only the explicit cases.
xcodebuild -project MomentsPersonal.xcodeproj -scheme MomentsPersonal \
  -destination "platform=iOS Simulator,id=$UDID" -parallel-testing-enabled NO \
  -derivedDataPath "$RUNNER_TEMP/MomentsPersonal-focused-build" \
  -resultBundlePath "$RESULT" CODE_SIGNING_ALLOWED=NO "${FLAGS[@]}" test 2>&1 | tee "$LOG"
test -d "$RESULT"
python3 scripts/ci-ui-shards.py verify-focus "$PLAN" "$LOG"
