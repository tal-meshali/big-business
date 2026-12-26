#!/bin/sh
# Builds the Android store plugin (android/store) into
# client/addons/bb_store/android/, so Android builds can sell through Google
# Play, and unpacks Godot's Android build template (client/android/), which
# every "Android" export needs. Run once, and again after android/store or the
# Godot version changes; then export with tools/android-release.sh.
# Needs Java 17, the Android SDK (docs/TODO-local.md section B) and Godot with
# its export templates. GODOT and ANDROID_HOME say where they are.
set -eu
cd "$(dirname "$0")/.."
godot=${GODOT:-$HOME/Applications/Godot.app/Contents/MacOS/Godot}
ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
export ANDROID_HOME
version=$("$godot" --version | sed 's/\.official.*//; s/\.custom_build.*//')
case $(uname) in
	Darwin) templates="$HOME/Library/Application Support/Godot/export_templates/$version" ;;
	*) templates="$HOME/.local/share/godot/export_templates/$version" ;;
esac
template="$templates/android_source.zip"
[ -f "$template" ] || { echo "android-store: $template is missing; install the export templates in Godot (Editor > Manage Export Templates)" >&2; exit 1; }

# The same as Godot's Project > Install Android Build Template.
if [ "$(cat client/android/.build_version 2>/dev/null)" != "$version" ]; then
	rm -rf client/android/build
	mkdir -p client/android/build
	unzip -q "$template" -d client/android/build
	chmod +x client/android/build/gradlew
	: > client/android/build/.gdignore
	printf '%s' "$version" > client/android/.build_version
fi

# WHY: with Godot's launch mode Android closes the payment when the player
# leaves for their bank's app to approve it and comes back
# (RevenueCat asks for standard or singleTop).
manifest=$(grep -rl --include=AndroidManifest.xml 'android:name=".GodotApp"' client/android/build | head -n 1)
[ -n "$manifest" ] || { echo "android-store: no activity manifest in the build template" >&2; exit 1; }
sed -i.bak 's/android:launchMode="singleInstancePerTask"/android:launchMode="singleTop"/' "$manifest" && rm -f "$manifest.bak"
grep -q 'android:launchMode="singleTop"' "$manifest" || { echo "android-store: could not set the launch mode in $manifest" >&2; exit 1; }

client/android/build/gradlew -p android/store --console=plain assembleRelease
out=client/addons/bb_store/android
mkdir -p "$out"
# Godot must not try to import what is in there.
: > "$out/.gdignore"
cp android/store/build/outputs/aar/bb-store-release.aar "$out/bb-store.aar"
echo "Built $out/bb-store.aar. Export with tools/android-release.sh."
