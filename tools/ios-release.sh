#!/bin/sh
# Exports the iOS preset as a RELEASE Xcode project for TestFlight, in its own
# folder (build/ios-release) so no debug or simulator leftovers get archived.
#
#   tools/ios-release.sh            bump the build number, then export
#   tools/ios-release.sh --no-bump  export with the current build number
#
# App Store Connect refuses a build number it has seen before, so by default
# this adds 1 to application/version in client/export_presets.cfg; commit that
# change after the upload. Then open build/ios-release/BigBusiness.xcodeproj,
# pick "Any iOS Device (arm64)" and Product > Archive (docs/testflight.md).
set -eu
cd "$(dirname "$0")/.."
godot=${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}
presets=client/export_presets.cfg
out=build/ios-release
log=build/ios-release.log
plist=$out/BigBusiness/BigBusiness-Info.plist

fail() { echo "ios-release: $*" >&2; exit 1; }

# The iOS preset's line for an option, e.g. opt application/version -> 1
opt() {
	awk -v key="$1" '
		/^\[preset\.[0-9]+\]$/ { section = "head" }
		/^\[preset\.[0-9]+\.options\]$/ { section = "options" }
		section == "head" && $0 == "platform=\"iOS\"" { ios = 1; next }
		section == "head" && /^platform=/ { ios = 0 }
		ios && section == "options" && index($0, key "=") == 1 {
			v = substr($0, length(key) + 2); gsub(/^"|"$/, "", v); print v; exit
		}' "$presets"
}

build=$(opt application/version)
case $build in
	''|*[!0-9]*) fail "application/version in $presets is '$build', expected a whole number" ;;
esac

min_ios=$(opt application/min_ios_version)
[ "${min_ios%%.*}" -ge 15 ] 2>/dev/null \
	|| fail "application/min_ios_version in $presets is '$min_ios', App Store Connect needs 15.0 or later from April 2027"

[ -x "$godot" ] || fail "Godot not found at $godot (set GODOT=/path/to/Godot)"

# Debug builds may carry the pretend store's key; a build for players may not.
grep -q '^const REVENUECAT_TEST_KEY := ""' client/scripts/game/app_info.gd \
	|| fail "empty REVENUECAT_TEST_KEY in client/scripts/game/app_info.gd first (docs/store-setup.md)"

# A failed export after the bump leaves a skipped build number; that is fine,
# App Store Connect only needs each upload to be higher than the last.
if [ "${1:-}" != "--no-bump" ]; then
	next=$((build + 1))
	# Only the iOS preset's line: the Android presets use version/code.
	perl -0pi -e 's/(platform="iOS".*?\n\[preset\.\d+\.options\].*?\napplication\/version=)"\d+"/${1}"'"$next"'"/s' "$presets"
	[ "$(opt application/version)" = "$next" ] || fail "could not bump the build number in $presets"
	build=$next
fi

rm -rf "$out"
mkdir -p "$out"
echo "Exporting with Godot (full output: $log)..."
status=0
"$godot" --headless --path client --export-release "iOS" "../$out/BigBusiness.ipa" >"$log" 2>&1 || status=$?
# The Photos picker and store plugins are iOS only, so Godot on the Mac always
# reports that it cannot load them. The export is unaffected; show only other errors
# (each with its "at:" line) and check below that the plugin was exported.
awk '
	/^[[:space:]]+at: / { if (show) print; show = 0; next }
	{ show = /ERROR:/ && !/bb_(photo_picker|store)\.gdextension/ }
	show { print }' "$log" >&2
if [ "$status" -ne 0 ]; then
	tail -n 20 "$log" >&2
	fail "Godot export failed (exit $status), see $log"
fi
[ -f "$plist" ] || fail "export did not write $plist, see $log"
if [ -f client/addons/bb_photo_picker/bb_photo_picker.gdextension ]; then
	plugin=$out/BigBusiness/dylibs/addons/bb_photo_picker/bin/libbb_photo_picker.ios.xcframework/ios-arm64
	[ -d "$plugin/libbb_photo_picker.framework" ] \
		|| fail "the Photos picker plugin is missing from the export: run tools/ios-photo-picker.sh again"
	# A plugin built before the preset's iOS version changed, or without its
	# debug symbols, makes App Store Connect warn or refuse the upload.
	plugin_min=$(plutil -extract MinimumOSVersion raw "$plugin/libbb_photo_picker.framework/Info.plist")
	[ "$plugin_min" = "$min_ios" ] && [ -d "$plugin/dSYMs/libbb_photo_picker.framework.dSYM" ] \
		|| fail "the Photos picker plugin is out of date: run tools/ios-photo-picker.sh, then this again"
else
	echo "Note: no Photos picker plugin in this build (tools/ios-photo-picker.sh builds it)." >&2
fi

if [ -f client/addons/bb_store/bb_store.gdextension ]; then
	plugin=$out/BigBusiness/dylibs/addons/bb_store/ios
	for lib in libbb_store.ios.xcframework/ios-arm64/libbb_store.framework RevenueCat.xcframework/ios-arm64/RevenueCat.framework; do
		[ -d "$plugin/$lib" ] || fail "$(basename "$lib") is missing from the export: run tools/ios-store.sh again"
		[ "$(plutil -extract MinimumOSVersion raw "$plugin/$lib/Info.plist")" = "$min_ios" ] \
			|| fail "$(basename "$lib") is out of date: run tools/ios-store.sh, then this again"
	done
	grep -q '^const REVENUECAT_APPLE_KEY := "appl_' client/scripts/game/app_info.gd \
		|| echo "Note: REVENUECAT_APPLE_KEY in client/scripts/game/app_info.gd is empty, so the shop cannot sell in this build (docs/store-setup.md)." >&2
else
	echo "Note: no store plugin in this build, so the shop cannot sell (tools/ios-store.sh builds it)." >&2
fi

# Checks for the mistakes App Store Connect rejects an upload for.
problems=""
if grep -A1 'UsageDescription</key>' "$plist" | grep -q '<string></string>'; then
	problems="$problems\n- an empty privacy usage description (fill privacy/*_usage_description in the iOS preset)"
fi
grep -A1 'ITSAppUsesNonExemptEncryption' "$plist" | grep -q '<false' \
	|| problems="$problems\n- ITSAppUsesNonExemptEncryption is missing or not false (docs/testflight.md, section 5)"
[ -n "$(opt application/app_store_team_id)" ] \
	|| problems="$problems\n- application/app_store_team_id is empty (your paid team's Team ID)"
[ "$(opt application/short_version)" = "$(sed -n 's/^config\/version="\(.*\)"$/\1/p' client/project.godot)" ] \
	|| problems="$problems\n- application/short_version differs from config/version in client/project.godot"
server=$(sed -n 's/^const SERVER_ADDRESS := "\(.*\)"$/\1/p' client/scripts/game/app_info.gd)
[ -n "$server" ] || problems="$problems\n- SERVER_ADDRESS in client/scripts/game/app_info.gd is empty, so testers would connect to 127.0.0.1"
privacy=$(sed -n 's/^const PRIVACY_URL := "\(.*\)"$/\1/p' client/scripts/game/app_info.gd)
[ -n "$privacy" ] || problems="$problems\n- PRIVACY_URL in client/scripts/game/app_info.gd is empty"

echo
echo "Version $(opt application/short_version) build $build, bundle id $(opt application/bundle_identifier), team $(opt application/app_store_team_id)"
echo "Server: $server"
sdk=$(xcrun --sdk iphoneos --show-sdk-version 2>/dev/null || echo unknown)
echo "iOS $min_ios or later, built with the iOS $sdk SDK"
case $sdk in
	[0-9]|1[0-9]|2[0-6]|[0-9].*|1[0-9].*|2[0-6].*)
		echo "Note: from April 2027 App Store Connect only takes builds made with Xcode 27 or later (docs/testflight.md, section 1)." >&2 ;;
esac
if [ -n "$problems" ]; then
	printf "Fix before uploading:%b\n" "$problems" >&2
	exit 1
fi
echo "Ready: open $out/BigBusiness.xcodeproj, choose Any iOS Device (arm64), then Product > Archive."
