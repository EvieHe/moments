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
python3 scripts/ci-enable-benchmarks.py "${RUNS[0]}" "$RUNNER_TEMP/focused-ids.txt"
TEST_STATUS=0
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG" || TEST_STATUS=$?
if [[ ! -d "$RESULT" ]]; then
  if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
  echo "Missing XCTest result bundle"; exit 2
fi
# Use the same strict structured proof as ci-run-tests.sh. A nonzero
# XCTest exit or a structured mismatch always fails; only an unavailable
# structured report may fall back to the existing exact console verifier.
REPORT_UNIT="-"
if [[ -f "$UNIT_PLAN" ]]; then REPORT_UNIT="$UNIT_PLAN"; fi
EVIDENCE="$RUNNER_TEMP/ci-structured-focus.json"
REPORT_STATUS=0
rm -f "$EVIDENCE"
python3 scripts/ci-result-report.py "$RESULT" "$PLAN" "$REPORT_UNIT" "$EVIDENCE" all || REPORT_STATUS=$?
if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
if [[ "$REPORT_STATUS" -ne 0 ]]; then
  if [[ -s "$EVIDENCE" ]]; then
    echo "Structured test evidence does not match the assigned tests."
    exit "$REPORT_STATUS"
  fi
  echo "::warning::Structured result unavailable; checking strict console proof instead."
  python3 scripts/ci-ui-shards.py verify-focus "$PLAN" "$LOG"
  if [[ -f "$UNIT_PLAN" ]]; then
    python3 scripts/ci-ui-shards.py verify-unit "$UNIT_PLAN" "$LOG"
  fi
fi
if [[ -f "$UNIT_PLAN" ]]; then
  echo "Native ${MOMENTS_CI_MODE:-selected}: assigned UI and all native units passed; not full release validation." >> "$GITHUB_STEP_SUMMARY"
else
  echo "Diagnostic UI selection passed; not feature or release acceptance." >> "$GITHUB_STEP_SUMMARY"
fi
