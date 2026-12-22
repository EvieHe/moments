#!/bin/bash
set -euo pipefail
# P2 already contains the same synthetic benchmark, so use unchanged test
# scenarios on both snapshots. Neither checkout modifies a live working tree.
ROOT="$(git rev-parse --show-toplevel)"
DESTINATION="${1:-}"
REPORT="${2:-}"
CANDIDATE="${3:-HEAD}"
BASE="${4:-d4b5115f26ed2cc9821732fe0ca89b37cba123d1}"
if [[ -z "$DESTINATION" || -z "$REPORT" ]]; then
  echo 'Usage: verify-performance-ab.sh "platform=iOS,id=UDID" /absolute/report-dir [candidate] [base]' >&2
  exit 2
fi
for tool in xcodebuild xcodegen python3; do command -v "$tool" >/dev/null; done
mkdir -p "$REPORT"
REPORT="$(cd "$REPORT" && pwd)"
WORK="$(mktemp -d)"
cleanup(){
  git -C "$ROOT" worktree remove --force "$WORK/base" >/dev/null 2>&1 || true
  git -C "$ROOT" worktree remove --force "$WORK/candidate" >/dev/null 2>&1 || true
  rm -rf "$WORK"
}
trap cleanup EXIT
git -C "$ROOT" worktree add --detach "$WORK/base" "$BASE"
git -C "$ROOT" worktree add --detach "$WORK/candidate" "$CANDIDATE"
# Keep device/OS/build mode identical. Do not run both native workloads in
# parallel; they would contend for the same device and invalidate comparison.
bash "$WORK/base/moments-personal/scripts/verify-performance-native.sh" "$DESTINATION" "$REPORT/base"
bash "$WORK/candidate/moments-personal/scripts/verify-performance-native.sh" "$DESTINATION" "$REPORT/candidate"
printf 'Compare %s/base/Performance.xcresult and %s/candidate/Performance.xcresult in Xcode. Record Animation Hitches/Time Profiler/Allocations on the same device; XCTest wall times alone are not frame timing.\n' "$REPORT" "$REPORT"
