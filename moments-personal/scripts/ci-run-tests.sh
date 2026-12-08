#!/usr/bin/env bash
set -euo pipefail
INPUTS="$RUNNER_TEMP/ci-inputs"
LOG="$RUNNER_TEMP/MomentsPersonal-test.log"
RESULT="$RUNNER_TEMP/MomentsPersonal.xcresult"
# Do not silently run binary products with a different Xcode or CPU architecture.
diff -u "$INPUTS/xcode-version.txt" <(xcodebuild -version)
diff -u "$INPUTS/architecture.txt" <(uname -m)
ditto -x -k "$INPUTS/test-products.zip" "$INPUTS"
shopt -s nullglob
RUNS=("$INPUTS"/Products/*.xctestrun)
[[ ${#RUNS[@]} -eq 1 ]]
FLAGS=()
RUN_UNITS=false
case "$MOMENTS_CI_MODE" in
  full|parallel-checkpoint|repair) ;;
  *) echo "Invalid parallel test mode"; exit 2 ;;
esac
case "$MOMENTS_CI_SUITE" in
  ui-0|ui-1|ui-2|ui-3)
    INDEX="${MOMENTS_CI_SUITE#ui-}"
    python3 scripts/ci-ui-shards.py list "$INPUTS/ui-shards.json" "$INDEX" > "$INPUTS/assigned.txt"
    while IFS= read -r test_id; do FLAGS+=("-only-testing:$test_id"); done < "$INPUTS/assigned.txt"
    [[ ${#FLAGS[@]} -gt 0 ]]
    # Exactly one matrix job executes the full unit target, alongside
    # its UI slice in the same XCTest invocation and isolated simulator.
    if [[ "$INDEX" == 0 && "$MOMENTS_CI_MODE" != repair ]]; then
      test -s "$INPUTS/unit-tests.json"
      FLAGS+=("-only-testing:MomentsPersonalTests")
      RUN_UNITS=true
    fi
    ;;
  *) echo "Invalid test suite"; exit 2 ;;
esac
echo "Simulator boot wait begins $(date -u +%FT%TZ)"
xcrun simctl bootstatus "$MOMENTS_CI_UDID" -b
echo "Simulator ready $(date -u +%FT%TZ)"
bash scripts/ci-seed-capture-photo.sh "$INPUTS/assigned.txt"
TEST_STATUS=0
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO \
  -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG" || TEST_STATUS=$?
if [[ ! -d "$RESULT" ]]; then
  if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
  echo "Missing XCTest result bundle"; exit 2
fi
REPORT_UNIT="-"
if [[ "$RUN_UNITS" == true ]]; then REPORT_UNIT="$INPUTS/unit-tests.json"; fi
python3 scripts/ci-result-report.py "$RESULT" "$INPUTS/ui-shards.json" "$REPORT_UNIT" "$RUNNER_TEMP/ci-structured-result.json" "$INDEX" || echo "::warning::Structured result pilot unavailable or mismatched"
# A structured diagnostic cannot promote a failed XCTest process.
if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
python3 scripts/ci-ui-shards.py verify "$INPUTS/ui-shards.json" "$INDEX" "$LOG"
if [[ "$RUN_UNITS" == true ]]; then
  python3 scripts/ci-ui-shards.py verify-unit "$INPUTS/unit-tests.json" "$LOG"
fi
