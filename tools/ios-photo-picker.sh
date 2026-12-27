#!/bin/sh
# Builds the iOS plugin (ios/photo_picker: Photos picker, selection tick) into
# client/addons/bb_photo_picker/, so iOS builds open Photos when a player
# picks a logo (Founder) or card art (Designer). Run on the Mac once, and
# again after ios/photo_picker/src changes; then export as usual
# (tools/ios-export.sh or tools/ios-release.sh).
# Needs Xcode and scons (brew install scons). The first run downloads and
# builds godot-cpp (a few minutes); later runs reuse it.
set -eu
cd "$(dirname "$0")/.."
. tools/ios-plugin-lib.sh
name=libbb_photo_picker
sources="ios/photo_picker/src/haptics.mm ios/photo_picker/src/photo_picker.mm"
work="$root/build/photo_picker"
out="$root/client/addons/bb_photo_picker"

build_godot_cpp
set -- -framework Foundation -framework UIKit -framework QuartzCore -framework PhotosUI -framework ImageIO -framework CoreGraphics
build_one iphoneos arm64 "-miphoneos-version-min=$min" "$device_lib" "$work/device" iPhoneOS "$@"
build_one iphonesimulator x86_64 "-mios-simulator-version-min=$min" "$sim_lib" "$work/simulator" iPhoneSimulator "$@"

mkdir -p "$out/bin"
pack "$name" "$work/device" "$work/simulator" "$out/bin" "$name.ios.xcframework"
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
