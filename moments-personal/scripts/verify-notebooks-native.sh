#!/usr/bin/env bash
# Test the committed snapshot in an isolated directory and simulator.
# Never install on a real device, overwrite a local Xcode project or erase
# an existing simulator. Preserve diagnostic logs even when a step fails.
set -euo pipefail
MODE="${1:---focused}"
case "$MODE" in --focused|--all|--build-only) ;; *) echo "Usage: $0 [--focused|--all|--build-only]"; exit 2;; esac
if [[ "$(uname -s)" != Darwin ]]; then echo "Requires macOS with full Xcode and an iOS simulator runtime."; exit 2; fi
for tool in git xcodebuild xcrun xcodegen python3; do
  command -v "$tool" >/dev/null || { echo "Missing $tool. Install Xcode, XcodeGen (brew install xcodegen), and Python 3 as needed."; exit 2; }
done
ROOT="$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/moments-notebooks-build.XXXXXX")"
REPORT="$(mktemp -d "${TMPDIR:-/tmp}/moments-notebooks-report.XXXXXX")"
UDID=""
cleanup() {
  status=$?
  if [[ -n "$UDID" ]]; then
    xcrun simctl shutdown "$UDID" >/dev/null 2>&1 || true
    xcrun simctl delete "$UDID" >/dev/null 2>&1 || true
  fi
  rm -rf "$WORK"
  echo "Exit status: $status"
  echo "Report directory: $REPORT"
  echo "Send diagnostics.log and summary.txt if validation fails."
}
trap cleanup EXIT
# Capture everything, including simulator setup failures.
exec > >(tee "$REPORT/diagnostics.log") 2>&1
echo "Report directory: $REPORT"
git -C "$ROOT" rev-parse HEAD | tee "$REPORT/commit.txt"
git -C "$ROOT" archive HEAD moments-personal | tar -x -C "$WORK"
cd "$WORK/moments-personal"
xcodebuild -version
xcodegen --version
xcodegen generate
xcrun simctl list -j > "$REPORT/simulators.json"
read -r RUNTIME DEVICE < <(python3 - "$REPORT/simulators.json" <<'PY'
import json, sys
data=json.load(open(sys.argv[1]))
runtimes=[r for r in data["runtimes"] if r.get("isAvailable") and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")]
if not runtimes:
    sys.exit("No available iOS simulator runtime. Install one in Xcode Settings > Components.")
def version(r):
    return tuple(int(x) for x in r.get("version","0").split(".") if x.isdigit())
runtime=max(runtimes,key=version)
supported=runtime.get("supportedDeviceTypes") or data["devicetypes"]
phones=[d for d in supported if d["name"].startswith("iPhone")]
if not phones:
    sys.exit("No supported iPhone simulator device type.")
device=next((d for d in phones if d["name"]=="iPhone 17"),next((d for d in phones if d["name"]=="iPhone 16"),phones[-1]))
print(runtime["identifier"],device["identifier"])
PY
)
UDID="$(xcrun simctl create Moments-Notebooks-Validation "$DEVICE" "$RUNTIME")"
xcrun simctl boot "$UDID"
xcrun simctl bootstatus "$UDID" -b
args=(-project MomentsPersonal.xcodeproj -scheme MomentsPersonal
      -destination "platform=iOS Simulator,id=$UDID"
      -parallel-testing-enabled NO -derivedDataPath "$WORK/DerivedData"
      -resultBundlePath "$REPORT/validation.xcresult" CODE_SIGNING_ALLOWED=NO)
action=test
if [[ "$MODE" == --build-only ]]; then
  action=build-for-testing
elif [[ "$MODE" == --focused ]]; then
  args+=(-only-testing:MomentsPersonalTests/PersonalStoreTests
         -only-testing:MomentsPersonalTests/PersonalCaptureTests
         -only-testing:MomentsPersonalUITests/PersonalNavigationTests/testCustomNotebookCreatePageBrowseAndReopen)
fi
set +e
xcodebuild "${args[@]}" "$action" 2>&1 | tee "$REPORT/xcodebuild.log"
result=${PIPESTATUS[0]}
set -e
grep -E 'error:|Executed [0-9]+ tests|TEST (SUCCEEDED|FAILED)|BUILD (SUCCEEDED|FAILED)|Test Case.*failed' "$REPORT/xcodebuild.log" | tail -120 > "$REPORT/summary.txt" || true
cat "$REPORT/summary.txt"
exit "$result"
