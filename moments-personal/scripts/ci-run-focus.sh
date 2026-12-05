#!/usr/bin/env bash
set -euo pipefail
PLAN="$RUNNER_TEMP/ci-inputs/ui-shards.json"
LOG="$RUNNER_TEMP/MomentsPersonal-focused.log"
RESULT="$RUNNER_TEMP/MomentsPersonal-focused.xcresult"
shopt -s nullglob
RUNS=("$RUNNER_TEMP/MomentsPersonal-build/Build/Products/"*.xctestrun)
[[ ${#RUNS[@]} -eq 1 ]]
python3 scripts/ci-ui-shards.py list-focus "$PLAN" > "$RUNNER_TEMP/focused-ids.txt"
FLAGS=()
while IFS= read -r test_id; do FLAGS+=("-only-testing:$test_id"); done < "$RUNNER_TEMP/focused-ids.txt"
[[ ${#FLAGS[@]} -gt 0 ]]
xcrun simctl bootstatus "$MOMENTS_CI_UDID" -b
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG"
test -d "$RESULT"
python3 scripts/ci-ui-shards.py verify-focus "$PLAN" "$LOG"
echo "Selected regression passed; not full release validation." >> "$GITHUB_STEP_SUMMARY"
