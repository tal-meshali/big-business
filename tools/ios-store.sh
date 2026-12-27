#!/bin/sh
# Builds the iOS store plugin (ios/store, with RevenueCat's SDK) into
# client/addons/bb_store/, so iOS builds can sell through the App Store. Run
# on the Mac once, and again after ios/store/src or the SDK version below
# changes; then export as usual (tools/ios-export.sh or tools/ios-release.sh).
# Needs Xcode and scons (brew install scons). The first run downloads and
# builds RevenueCat's SDK and godot-cpp (several minutes); later runs reuse them.
set -eu
cd "$(dirname "$0")/.."
. tools/ios-plugin-lib.sh
rc_ref=${REVENUECAT_IOS_REF:-5.81.1}
name=libbb_store
sources="ios/store/src/store.mm"
work="$root/build/ios_store"
out="$root/client/addons/bb_store"
rc="$work/purchases-ios-$rc_ref"

# WHY from source and not RevenueCat's ready-made framework: that one targets
# iOS 13 and an older SDK, which App Store Connect refuses from April 2027
# (tools/ios-check-archive.sh), and it stops the app whenever it is given a
# Test Store key, even in a debug build. The flag lifts that; purchases.gd
# uses such a key in debug builds only.
mkdir -p "$work"
[ -d "$rc" ] || git clone --depth 1 --branch "$rc_ref" https://github.com/RevenueCat/purchases-ios "$rc"

# build_sdk <destination> <arch> <out dir>
build_sdk() {
	stamp="$3/built-$rc_ref-ios$min-$(xcrun --sdk iphoneos --show-sdk-version)"
	if [ -f "$stamp" ]; then return; fi
	archive="$3/sdk.xcarchive"
	rm -rf "${3:?}/RevenueCat.framework" "${3:?}/RevenueCat.framework.dSYM" "${3:?}/sdk.xcarchive"
	mkdir -p "$3"
	xcodebuild -quiet archive -project "$rc/RevenueCat.xcodeproj" -scheme RevenueCat \
		-configuration Release -destination "$1" -archivePath "$archive" \
		-derivedDataPath "$work/derived" ARCHS="$2" ONLY_ACTIVE_ARCH=NO \
		IPHONEOS_DEPLOYMENT_TARGET="$min" SKIP_INSTALL=NO CODE_SIGNING_ALLOWED=NO \
		DEBUG_INFORMATION_FORMAT=dwarf-with-dsym \
		SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) BYPASS_SIMULATED_STORE_RELEASE_CHECK' \
		>"$work/sdk.log" 2>&1 || { tail -n 40 "$work/sdk.log"; exit 1; }
	fw=$(find "$archive/Products" -name RevenueCat.framework -type d | head -n 1)
	[ -n "$fw" ] || { echo "RevenueCat's build left no framework, see $work/sdk.log"; exit 1; }
	cp -R "$fw" "$archive/dSYMs/RevenueCat.framework.dSYM" "$3/"
	touch "$stamp"
}
echo "Building RevenueCat's SDK $rc_ref (minutes the first time)..."
build_sdk 'generic/platform=iOS' arm64 "$work/sdk-device"
build_sdk 'generic/platform=iOS Simulator' x86_64 "$work/sdk-simulator"

build_godot_cpp
set -- -fmodules -fcxx-modules -framework Foundation -framework StoreKit -framework RevenueCat
build_one iphoneos arm64 "-miphoneos-version-min=$min" "$device_lib" "$work/device" iPhoneOS -F"$work/sdk-device" "$@"
build_one iphonesimulator x86_64 "-mios-simulator-version-min=$min" "$sim_lib" "$work/simulator" iPhoneSimulator -F"$work/sdk-simulator" "$@"

mkdir -p "$out/ios"
pack "$name" "$work/device" "$work/simulator" "$out/ios" "$name.ios.xcframework"
pack RevenueCat "$work/sdk-device" "$work/sdk-simulator" "$out/ios" RevenueCat.xcframework
# Written here, not committed: see tools/ios-photo-picker.sh.
cat > "$out/bb_store.gdextension" <<GDEXT
[configuration]
entry_symbol = "bb_store_init"
compatibility_minimum = "4.5"

[libraries]
ios.debug = "res://addons/bb_store/ios/$name.ios.xcframework"
ios.release = "res://addons/bb_store/ios/$name.ios.xcframework"

[dependencies]
ios.debug = { "res://addons/bb_store/ios/RevenueCat.xcframework": "" }
ios.release = { "res://addons/bb_store/ios/RevenueCat.xcframework": "" }
GDEXT
echo "Built $out. Export for iOS as usual; the shop can sell once its key is in app_info.gd (docs/store-setup.md)."
