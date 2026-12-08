#!/usr/bin/env bash
set -euo pipefail
PLAN="${MOMENTS_CI_UI_PLAN:-$RUNNER_TEMP/ci-inputs/ui-shards.json}"
LOG="$RUNNER_TEMP/MomentsPersonal-focused.log"
RESULT="$RUNNER_TEMP/MomentsPersonal-focused.xcresult"
shopt -s nullglob
RUNS=("$RUNNER_TEMP/MomentsPersonal-build/Build/Products/"*.xctestrun)
[[ ${#RUNS[@]} -eq 1 ]]
python3 scripts/ci-ui-shards.py list-focus "$PLAN" > "$RUNNER_TEMP/focused-ids.txt"
UNIT_PLAN="$RUNNER_TEMP/ci-inputs/unit-tests.json"
if [[ -f "$UNIT_PLAN" ]]; then
  python3 -c 'import json,sys; print("\n".join(json.load(open(sys.argv[1]))))' "$UNIT_PLAN" >> "$RUNNER_TEMP/focused-ids.txt"
fi
FLAGS=()
while IFS= read -r test_id; do FLAGS+=("-only-testing:$test_id"); done < "$RUNNER_TEMP/focused-ids.txt"
[[ ${#FLAGS[@]} -gt 0 ]]
xcrun simctl bootstatus "$MOMENTS_CI_UDID" -b
bash scripts/ci-seed-capture-photo.sh "$RUNNER_TEMP/focused-ids.txt"
TEST_STATUS=0
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG" || TEST_STATUS=$?
if [[ ! -d "$RESULT" ]]; then
  if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
  echo "Missing XCTest result bundle"; exit 2
fi
# Shadow the structured result before the established exact log gate.
REPORT_UNIT="-"
if [[ -f "$UNIT_PLAN" ]]; then REPORT_UNIT="$UNIT_PLAN"; fi
python3 scripts/ci-result-report.py "$RESULT" "$PLAN" "$REPORT_UNIT" "$RUNNER_TEMP/ci-structured-focus.json" all || echo "::warning::Structured result pilot unavailable or mismatched"
# A structured diagnostic cannot promote a failed XCTest process.
if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
python3 scripts/ci-ui-shards.py verify-focus "$PLAN" "$LOG"
if [[ -f "$UNIT_PLAN" ]]; then
  python3 scripts/ci-ui-shards.py verify-unit "$UNIT_PLAN" "$LOG"
  echo "Native ${MOMENTS_CI_MODE:-selected}: assigned UI and all native units passed; not full release validation." >> "$GITHUB_STEP_SUMMARY"
else
  echo "Diagnostic UI selection passed; not feature or release acceptance." >> "$GITHUB_STEP_SUMMARY"
fi
