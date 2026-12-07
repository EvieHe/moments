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
case "$MOMENTS_CI_SUITE" in
  unit) FLAGS+=("-only-testing:MomentsPersonalTests") ;;
  ui-0-unit|ui-0|ui-1|ui-2|ui-3)
    INDEX="${MOMENTS_CI_SUITE#ui-}"
    INDEX="${INDEX%-unit}"
    if [[ "$MOMENTS_CI_SUITE" == ui-0-unit ]]; then
      FLAGS+=("-only-testing:MomentsPersonalTests")
    fi
    python3 scripts/ci-ui-shards.py list "$INPUTS/ui-shards.json" "$INDEX" > "$INPUTS/assigned.txt"
    while IFS= read -r test_id; do FLAGS+=("-only-testing:$test_id"); done < "$INPUTS/assigned.txt"
    [[ ${#FLAGS[@]} -gt 0 ]]
    ;;
  *) echo "Invalid test suite"; exit 2 ;;
esac
echo "Simulator boot wait begins $(date -u +%FT%TZ)"
xcrun simctl bootstatus "$MOMENTS_CI_UDID" -b
echo "Simulator ready $(date -u +%FT%TZ)"
xcodebuild test-without-building -xctestrun "${RUNS[0]}" \
  -destination "platform=iOS Simulator,id=$MOMENTS_CI_UDID" \
  -parallel-testing-enabled NO \
  -resultBundlePath "$RESULT" "${FLAGS[@]}" 2>&1 | tee "$LOG"
test -d "$RESULT"
if [[ "$MOMENTS_CI_SUITE" == unit ]]; then
  python3 scripts/ci-ui-shards.py verify-unit "$INPUTS/unit-tests.json" "$LOG"
else
  python3 scripts/ci-ui-shards.py verify "$INPUTS/ui-shards.json" "$INDEX" "$LOG"
  if [[ "$MOMENTS_CI_SUITE" == ui-0-unit ]]; then
    python3 scripts/ci-ui-shards.py verify-unit "$INPUTS/unit-tests.json" "$LOG"
  fi
fi
