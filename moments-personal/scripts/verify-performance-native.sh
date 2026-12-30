#!/bin/bash
set -euo pipefail
# Run on a Mac from the checked-out candidate or baseline. A supplied device
# or simulator is not erased; the test app uses an isolated synthetic store.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DESTINATION="${1:-}"
REPORT="${2:-$ROOT/PerformanceReport}"
if [[ -z "$DESTINATION" ]]; then
  echo 'Usage: verify-performance-native.sh "platform=iOS,id=DEVICE_UDID" [report-directory]' >&2
  echo 'Or: "platform=iOS Simulator,id=SIMULATOR_UDID"' >&2
  exit 2
fi
for tool in xcodebuild xcodegen python3; do command -v "$tool" >/dev/null; done
mkdir -p "$REPORT"
REPORT="$(cd "$REPORT" && pwd)"
cd "$ROOT"
git rev-parse HEAD > "$REPORT/source.txt"
xcodebuild -version >> "$REPORT/source.txt"
printf '%s\n' "$DESTINATION" >> "$REPORT/source.txt"
xcodegen generate
ARGS=(-project MomentsPersonal.xcodeproj -scheme MomentsPersonal -configuration Debug -destination "$DESTINATION" -derivedDataPath "$REPORT/DerivedData" -parallel-testing-enabled NO)
if [[ "$DESTINATION" == *"Simulator"* ]]; then ARGS+=(CODE_SIGNING_ALLOWED=NO); fi
xcodebuild "${ARGS[@]}" build-for-testing 2>&1 | tee "$REPORT/build.log"
RUN="$(find "$REPORT/DerivedData/Build/Products" -name '*.xctestrun' -print -quit)"
[[ -n "$RUN" ]]
python3 - "$RUN" <<'PY'
import plistlib,sys
path=sys.argv[1]
with open(path,'rb') as f: obj=plistlib.load(f)
def visit(v):
    if isinstance(v,dict):
        if 'TestBundlePath' in v or 'TestHostPath' in v:
            v.setdefault('EnvironmentVariables',{})['MOMENTS_RUN_PERF_BENCHMARK']='1'
        for child in v.values(): visit(child)
    elif isinstance(v,list):
        for child in v: visit(child)
visit(obj)
with open(path,'wb') as f: plistlib.dump(obj,f)
PY
xcodebuild test-without-building -xctestrun "$RUN" -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testPerformanceDensePagerAndReader \
  -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testPerformanceAuthoredArrivalMixedDensity \
  -resultBundlePath "$REPORT/Performance.xcresult" 2>&1 | tee "$REPORT/benchmark.log"
# A skipped opt-in test is not a performance result.
grep -E "testPerformanceDensePagerAndReader.*passed" "$REPORT/benchmark.log" >/dev/null
grep -E "testPerformanceAuthoredArrivalMixedDensity.*passed" "$REPORT/benchmark.log" >/dev/null
echo "Results: $REPORT/Performance.xcresult"
