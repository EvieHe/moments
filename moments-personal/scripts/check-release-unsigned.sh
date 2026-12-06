#!/usr/bin/env bash
# REL02/REL12 diagnostic only. No signing, upload, installation, or data mutation.
# Run from Mac with Xcode 26+ and XcodeGen: bash moments-personal/scripts/check-release-unsigned.sh
set -euo pipefail
cd "$(git rev-parse --show-toplevel)/moments-personal"
printf 'Source: %s\n' "$(git rev-parse HEAD)"
command -v xcodegen >/dev/null
command -v xcodebuild >/dev/null
xcodebuild -version
sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
major="${sdk%%.*}"
[[ "$major" =~ ^[0-9]+$ ]] && (( major >= 26 )) || { echo "iOS 26 SDK or later required"; exit 1; }
xcode_major="$(xcodebuild -version | awk '/^Xcode / {split($2,a,".");print a[1];exit}')"
[[ "$xcode_major" =~ ^[0-9]+$ ]] && (( xcode_major >= 26 )) || { echo "Xcode 26 or later required"; exit 1; }
work="$(mktemp -d "${TMPDIR:-/tmp}/moments-release.XXXXXXXX")"
echo "Diagnostic outputs retained at $work"
# Generate in a scratch checkout copy, never overwrite user's generated Xcode project.
mkdir -p "$work/source"
git archive HEAD -- moments-personal | tar -x -C "$work/source"
cd "$work/source/moments-personal"
plutil -lint App/PrivacyInfo.xcprivacy
xcodegen generate
xcodebuild -project MomentsPersonal.xcodeproj -scheme MomentsPersonal -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$work/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build | tee "$work/build.log"
app="$work/DerivedData/Build/Products/Release-iphoneos/MomentsPersonal.app"
test -d "$app"
test -f "$app/PrivacyInfo.xcprivacy"
plutil -lint "$app/PrivacyInfo.xcprivacy"
cmp App/PrivacyInfo.xcprivacy "$app/PrivacyInfo.xcprivacy" || {
  # Xcode may reserialize a plist. Verify semantic equality rather than byte identity.
  /usr/bin/python3 -c 'import plistlib,sys; assert plistlib.load(open(sys.argv[1],"rb")) == plistlib.load(open(sys.argv[2],"rb"))' App/PrivacyInfo.xcprivacy "$app/PrivacyInfo.xcprivacy"
}
plist="$app/Info.plist"
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist")" == com.eviehe.moments.personal ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$plist")" == 1.0.0 ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print MinimumOSVersion' "$plist")" == 17.0 ]]
/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$plist"
for key in NSCameraUsageDescription NSPhotoLibraryAddUsageDescription NSFaceIDUsageDescription; do
  [[ -n "$(/usr/libexec/PlistBuddy -c "Print $key" "$plist")" ]]
done
echo "Unsigned Release build + manifest presence/config diagnostic passed. NOT signed archive, full regression, complete privacy audit, device acceptance or upload approval."
