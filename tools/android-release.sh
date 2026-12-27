#!/bin/sh
# Exports the signed app bundle for Google Play:
#   tools/android-release.sh            bump the version code, then export
#   tools/android-release.sh --no-bump  export with the current one
# Play refuses a version code it has seen before; commit the bump after the
# upload. The upload key stays out of the repo: set
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and _PASSWORD
# (docs/store-setup.md, "Google Play", shows how to make one).
# Needs tools/android-store.sh to have run.
set -eu
cd "$(dirname "$0")/.."
godot=${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}
presets=client/export_presets.cfg
out=build/android/big-business.aab
fail() { echo "android-release: $*" >&2; exit 1; }

[ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:-}" ] && [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:-}" ] && [ -n "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:-}" ] \
	|| fail "set GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER and _PASSWORD (docs/store-setup.md)"
[ -f client/addons/bb_store/android/bb-store.aar ] || fail "the store plugin is missing: run tools/android-store.sh"

# Debug builds may carry the pretend store's key; a build for players may not.
grep -q '^const REVENUECAT_TEST_KEY := ""' client/scripts/game/app_info.gd \
	|| fail "empty REVENUECAT_TEST_KEY in client/scripts/game/app_info.gd first (docs/store-setup.md)"

# The first preset is the Play one.
code=$(sed -n 's/^version\/code=\([0-9]*\)$/\1/p' "$presets" | head -n 1)
if [ "${1:-}" != "--no-bump" ]; then
	code=$((code + 1))
	perl -0pi -e 's/(name="Android"\n.*?\nversion\/code=)\d+/${1}'"$code"'/s' "$presets"
fi
mkdir -p build/android
rm -f build/android/big-business.aab
"$godot" --headless --path client --export-release "Android" "../$out"
[ -f "$out" ] || fail "the export wrote no $out"
# Play asks for the billing permission before it lets products be created.
unzip -p "$out" base/manifest/AndroidManifest.xml | grep -aq 'com.android.vending.BILLING' \
	|| fail "the bundle has no billing permission, so the store plugin is not in it"
echo "Version code $code: upload $out in Play Console > Testing > Internal testing."
