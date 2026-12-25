#!/bin/sh
# Builds native bottom controls and the iOS Photos picker plugin (ios/photo_picker) into
# client/addons/bb_photo_picker/, so iOS builds open Photos when a player
# picks a logo (Founder) or card art (Designer). Run on the Mac once, and
# again after ios/photo_picker/src changes; then export as usual
# (tools/ios-export.sh or tools/ios-release.sh).
# Needs Xcode and scons (brew install scons). The first run downloads and
# builds godot-cpp (a few minutes); later runs reuse it.
set -eu
cd "$(dirname "$0")/.."
root=$(pwd)
work="$root/build/photo_picker"
cpp="$work/godot-cpp"
out="$root/client/addons/bb_photo_picker"
name=libbb_photo_picker
# godot-cpp made for Godot 4.5 loads in 4.5 and later (4.6 included).
cpp_ref=${GODOT_CPP_REF:-godot-4.5-stable}

command -v scons >/dev/null || { echo "scons is missing: brew install scons"; exit 1; }
command -v xcodebuild >/dev/null || { echo "Xcode is missing"; exit 1; }
mkdir -p "$work"
if [ ! -d "$cpp" ]; then
	git clone --depth 1 --branch "$cpp_ref" https://github.com/godotengine/godot-cpp "$cpp"
fi

# lib_for <scons args...>: builds godot-cpp once for that target, prints the .a
lib_for() {
	(cd "$cpp" && scons platform=ios target=template_release "$@" -j"$(sysctl -n hw.ncpu)" >/dev/null)
}
lib_for arch=arm64
lib_for arch=x86_64 ios_simulator=yes
device_lib=$(ls "$cpp"/bin/libgodot-cpp.ios.template_release.arm64.a)
sim_lib=$(ls "$cpp"/bin/libgodot-cpp.ios.template_release.x86_64*.a | head -n 1)

# build <sdk> <arch> <min-version flag> <godot-cpp lib> <out dir>
build() {
	mkdir -p "$5"
	xcrun -sdk "$1" clang++ -std=c++17 -fobjc-arc -O2 -arch "$2" "$3" \
		-dynamiclib -DTHREADS_ENABLED -DGDEXTENSION -DNDEBUG \
		-I"$cpp/include" -I"$cpp/gen/include" -I"$cpp/gdextension" \
		ios/photo_picker/src/*.mm "$4" \
		-framework Foundation -framework UIKit -framework QuartzCore -framework PhotosUI -framework ImageIO -framework CoreGraphics \
		-install_name "@rpath/$name.dylib" -o "$5/$name.dylib"
}
build iphoneos arm64 -miphoneos-version-min=14.0 "$device_lib" "$work/device"
# Simulator builds are x86_64 (see tools/ios-export.sh).
build iphonesimulator x86_64 -mios-simulator-version-min=14.0 "$sim_lib" "$work/simulator"

rm -rf "$out/bin"
mkdir -p "$out/bin"
xcodebuild -create-xcframework \
	-library "$work/device/$name.dylib" \
	-library "$work/simulator/$name.dylib" \
	-output "$out/bin/$name.ios.xcframework" >/dev/null
# WHY written here, not committed: on other platforms (the editor, Android,
# CI) Godot reports an error for an extension with no library for them.
cat > "$out/bb_photo_picker.gdextension" <<GDEXT
[configuration]
entry_symbol = "bb_photo_picker_init"
compatibility_minimum = "4.5"

[libraries]
ios.debug = "res://addons/bb_photo_picker/bin/$name.ios.xcframework"
ios.release = "res://addons/bb_photo_picker/bin/$name.ios.xcframework"
GDEXT
echo "Built $out. Export for iOS as usual; native controls and Photos are available."
