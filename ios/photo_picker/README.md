# BBPhotoPicker: the iOS Photos picker

Godot has no native file dialog on iOS, and its own FileDialog cannot reach
Photos. This small GDExtension opens Apple's Photos picker
(`PHPickerViewController`, no permission prompt) when a player picks
a Founder logo or Designer card art.

- Source: `src/photo_picker.mm` (Objective-C++ on godot-cpp).
- GDScript side: `client/scripts/ui/picture_picker.gd` uses the
  `BBPhotoPicker` singleton when it exists, and otherwise falls back to
  Godot's FileDialog (Android and desktop use the system dialog).
- API: `pick(max_side)`, then the signal `picked(path)` (a PNG when the
  picture has see-through parts, else a JPEG, in the app's temporary folder,
  scaled to `max_side` on its long side, in sRGB), `failed(reason)`, or
  `cancelled()`.

## Build (on the Mac)

```sh
brew install scons   # once
tools/ios-photo-picker.sh
```

The script downloads godot-cpp into `build/photo_picker/` (first run only),
builds the plugin for iPhones (arm64) and the x86_64 simulator, and writes
`client/addons/bb_photo_picker/` (git-ignored). Then export as usual with
`tools/ios-export.sh` or `tools/ios-release.sh`. Run the script again after
changing `src/` or the preset's `application/min_ios_version`, which the plugin
is built for too. The plugin comes with its debug symbols (dSYM), which Xcode
puts in the archive.

The editor may print "No GDExtension library found for current OS" for this
addon on the Mac and when exporting for Android: the plugin is iOS only, and
nothing else is affected.

## Native bottom controls

This extension also registers `BBBottomControls`. Build with Xcode 26 or newer after changing the native sources. The lobby dock, room buttons and game action row use UIKit with Liquid Glass on iOS 26 and system controls on earlier versions. Without the extension the original Godot buttons remain available.

Run `godot --headless --path client --script res://tests/native_bottom.gd` to check the bridge with a test double. The current x86_64 Godot simulator template runs on iOS 18. Verify the full Liquid Glass experience on an iOS 26 device.

### Dock gesture regression check

On an iOS 26 phone, hold Friends and slowly slide to More. Pause over Shop and again over More. No sheet should open until lift. Release on More and check that only More opens. Repeat in reverse, then repeat with a fast slide. Drag above the bar and release to cancel. Check a normal tap afterwards. Repeat with Shop hidden to verify the remaining tabs still open their own sheets.

Before iOS 26 `UITabBar` has no sliding selection, so `BBDockTouch` moves a soft pill with the finger, with a selection haptic at each tab. The same check applies there. Badges and enabled states change in place, so a finger on the bar keeps its slide.

UIKit tracks the tab selection. A passive touch observer holds callbacks until release and discards off-bar releases. VoiceOver and keyboard selections can commit without a finger on the screen.
