#!/bin/sh
# Checks an Xcode archive against the App Store Connect upload rules that
# warn or fail only after the upload has started:
#   tools/ios-check-archive.sh path/to/BigBusiness.xcarchive
# - the app and every embedded framework target iOS 15.0 or later, and each
#   Info.plist says the same version as the binary next to it
# - the app is built with the iOS 27 SDK or later (required from April 2027;
#   set MIN_SDK=26 to check a build made with Xcode 26)
# - the app declares the UIScene life cycle, which iOS 27 needs to launch it
# - every binary has its dSYM, so crash reports can be read
set -eu
archive=${1:?usage: tools/ios-check-archive.sh path/to/App.xcarchive}
min_sdk=${MIN_SDK:-27}
min_ios=15
bad=0
problem() { echo "ios-check-archive: $*" >&2; bad=1; }

app=$(find "$archive/Products/Applications" -maxdepth 1 -name '*.app' | head -n 1)
[ -n "$app" ] || { echo "ios-check-archive: no app in $archive" >&2; exit 1; }
symbols=$(find "$archive/dSYMs" -name '*.dSYM' -exec dwarfdump --uuid {} \; 2>/dev/null || true)

for bundle in "$app" "$app"/Frameworks/*.framework; do
	[ -d "$bundle" ] || continue
	name=$(basename "$bundle")
	binary=$bundle/$(plutil -extract CFBundleExecutable raw "$bundle/Info.plist")
	build=$(xcrun vtool -show-build "$binary")
	minos=$(echo "$build" | awk '$1 == "minos" { print $2; exit }')
	sdk=$(echo "$build" | awk '$1 == "sdk" { print $2; exit }')
	plist_min=$(plutil -extract MinimumOSVersion raw "$bundle/Info.plist" 2>/dev/null) || plist_min=nothing
	uuid=$(dwarfdump --uuid "$binary" | awk '{ print $2; exit }')
	echo "$name: iOS $minos or later, iOS $sdk SDK, UUID $uuid"
	[ "${minos%%.*}" -ge "$min_ios" ] || problem "$name targets iOS $minos, needs $min_ios.0 or later"
	[ "$plist_min" = "$minos" ] || problem "$name: Info.plist says $plist_min, the binary says $minos"
	[ "${sdk%%.*}" -ge "$min_sdk" ] || problem "$name is built with the iOS $sdk SDK, needs $min_sdk or later"
	case $symbols in
		*"$uuid"*) ;;
		*) problem "$name has no dSYM for $uuid" ;;
	esac
done
plutil -extract UIApplicationSceneManifest.UISceneConfigurations.UIWindowSceneSessionRoleApplication.0 json -o /dev/null "$app/Info.plist" >/dev/null 2>&1 \
	|| problem "no UIApplicationSceneManifest scene configuration in the app's Info.plist"

[ "$bad" -eq 0 ] || exit 1
echo "Archive OK."
