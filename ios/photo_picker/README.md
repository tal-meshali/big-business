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

## Selection tick

The extension also registers `BBHaptics` (`src/haptics.mm`), whose `tick()` gives
the phone's own light selection tick. `Sfx.tick()` uses it when a finger passes
from tab to tab; without the extension there is no tick on iPhone.
