# Shared by tools/ios-photo-picker.sh and tools/ios-store.sh, which build the
# app's own iOS plugins (GDExtensions). Sourced from the repo root, not run.
# The caller sets `name` (the library, e.g. libbb_store) and `sources` (its
# .mm files).
root=$(pwd)
# Where the first plugin put it; shared, so it is built once.
cpp="$root/build/photo_picker/godot-cpp"
# godot-cpp made for Godot 4.5 loads in 4.5 and later (4.6 included).
cpp_ref=${GODOT_CPP_REF:-godot-4.5-stable}
# A plugin must target the same iOS version as the app.
min=$(sed -n 's/^application\/min_ios_version="\(.*\)"$/\1/p' client/export_presets.cfg)
[ -n "$min" ] || { echo "application/min_ios_version is missing from client/export_presets.cfg"; exit 1; }
command -v scons >/dev/null || { echo "scons is missing: brew install scons"; exit 1; }
command -v xcodebuild >/dev/null || { echo "Xcode is missing"; exit 1; }

# Builds godot-cpp for iPhones and the simulator (x86_64, see tools/ios-export.sh).
build_godot_cpp() {
	mkdir -p "$(dirname "$cpp")"
	[ -d "$cpp" ] || git clone --depth 1 --branch "$cpp_ref" https://github.com/godotengine/godot-cpp "$cpp"
	for target in "arch=arm64" "arch=x86_64 ios_simulator=yes"; do
		# shellcheck disable=SC2086 # two arguments in the second
		(cd "$cpp" && scons platform=ios target=template_release ios_min_version="$min" $target -j"$(sysctl -n hw.ncpu)" >/dev/null)
	done
	device_lib=$(ls "$cpp"/bin/libgodot-cpp.ios.template_release.arm64.a)
	sim_lib=$(ls "$cpp"/bin/libgodot-cpp.ios.template_release.x86_64*.a | head -n 1)
}

# build_one <sdk> <arch> <min-version flag> <godot-cpp lib> <out dir> <platform> [clang arguments]
# Writes a .framework and its .dSYM. WHY not a plain .dylib: Godot would wrap
# it in a framework whose Info.plist always says iOS 14.0, whatever the preset
# says. The dSYM lets App Store Connect read crash reports from the plugin.
build_one() {
	sdk=$1 arch=$2 min_flag=$3 lib=$4 dir=$5 platform=$6
	shift 6
	fw="${dir:?}/$name.framework"
	rm -rf "${dir:?}/$name.framework" "${dir:?}/$name.framework.dSYM"
	mkdir -p "$fw"
	# shellcheck disable=SC2086 # sources is a list
	xcrun -sdk "$sdk" clang++ -std=c++17 -fobjc-arc -O2 -g -arch "$arch" "$min_flag" \
		-dynamiclib -DTHREADS_ENABLED -DGDEXTENSION -DNDEBUG \
		-I"$cpp/include" -I"$cpp/gen/include" -I"$cpp/gdextension" \
		$sources "$lib" "$@" \
		-install_name "@rpath/$name.framework/$name" -o "$fw/$name"
	# clang leaves the dSYM next to the binary; it must not ship inside it.
	mv "$fw/$name.dSYM" "$dir/$name.framework.dSYM"
	xcrun strip -S "$fw/$name"
	cat > "$fw/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>en</string>
	<key>CFBundleExecutable</key><string>$name</string>
	<key>CFBundleIdentifier</key><string>com.talmeshali.bigbusiness.framework.$(echo "$name" | tr _ -)</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>$name</string>
	<key>CFBundlePackageType</key><string>FMWK</string>
	<key>CFBundleShortVersionString</key><string>1.0</string>
	<key>CFBundleVersion</key><string>1</string>
	<key>CFBundleSupportedPlatforms</key><array><string>$platform</string></array>
	<key>MinimumOSVersion</key><string>$min</string>
</dict>
</plist>
PLIST
}

# Packs the device and simulator builds of <name>.framework into an
# xcframework: pack <name> <device dir> <simulator dir> <target folder> <target file>
pack() {
	rm -rf "${4:?}/${5:?}"
	xcodebuild -create-xcframework \
		-framework "$2/$1.framework" -debug-symbols "$2/$1.framework.dSYM" \
		-framework "$3/$1.framework" -debug-symbols "$3/$1.framework.dSYM" \
		-output "$4/$5" >/dev/null
}
