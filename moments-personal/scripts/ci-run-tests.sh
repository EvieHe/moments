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
  ui-[0-9])  # ci-ui-shards.py list validates the exact plan bounds.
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
python3 scripts/ci-enable-benchmarks.py "${RUNS[0]}" "$INPUTS/assigned.txt"
TEST_STATUS=0
RECORD_PID=""
if grep -q 'testSelectedCalendarDayShowsFivePhotosBelowCalendar' "$INPUTS/assigned.txt"; then
  # Watch the existing XCTest log. Record only the dedicated depth-rail case;
  # no user content is loaded (the test imports its own fixture).
  touch "$LOG"
  python3 scripts/ci-record-daily-ribbon.py "$LOG" "$MOMENTS_CI_UDID" "$RUNNER_TEMP/DailyRibbon-depth-rail.mp4" &
  RECORD_PID=$!
fi
stop_recording() {
  if [[ -n "$RECORD_PID" ]]; then
    kill -TERM "$RECORD_PID" 2>/dev/null || true
    wait "$RECORD_PID" 2>/dev/null || true
  fi
}
trap stop_recording EXIT
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO \
  -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG" || TEST_STATUS=$?
stop_recording
RECORD_PID=""
if [[ ! -d "$RESULT" ]]; then
  if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
  echo "Missing XCTest result bundle"; exit 2
fi
REPORT_UNIT="-"
if [[ "$RUN_UNITS" == true ]]; then REPORT_UNIT="$INPUTS/unit-tests.json"; fi
EVIDENCE="$RUNNER_TEMP/ci-structured-result.json"
REPORT_STATUS=0
rm -f "$EVIDENCE"
python3 scripts/ci-result-report.py "$RESULT" "$INPUTS/ui-shards.json" "$REPORT_UNIT" "$EVIDENCE" "$INDEX" || REPORT_STATUS=$?
# Never override a failing XCTest process. Prefer exact identities from xcresult
# over console lines that can be split by interleaved simulator diagnostics.
if [[ "$TEST_STATUS" -ne 0 ]]; then exit "$TEST_STATUS"; fi
if [[ "$REPORT_STATUS" -eq 0 ]]; then exit 0; fi
if [[ -s "$EVIDENCE" ]]; then
  echo "Structured test evidence does not match the assigned tests."
  exit "$REPORT_STATUS"
fi
echo "::warning::Structured result unavailable; checking strict console proof instead."
python3 scripts/ci-ui-shards.py verify "$INPUTS/ui-shards.json" "$INDEX" "$LOG"
if [[ "$RUN_UNITS" == true ]]; then
  python3 scripts/ci-ui-shards.py verify-unit "$INPUTS/unit-tests.json" "$LOG"
fi
