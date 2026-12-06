class_name PicturePicker
extends Node
## Opens the phone's own picture picker and hands back the chosen picture.
##
## - iOS: the Photos picker, through the small BBPhotoPicker plugin
##   (ios/photo_picker; tools/ios-photo-picker.sh builds it on the Mac).
##   Godot has no native file dialog on iOS, and its own FileDialog cannot
##   reach Photos, so an iOS build without the plugin says so instead.
## - Android: the system picker (Photos, Gallery, Files), asked for
##   pictures only through MIME types.
## - Desktop: the system's open-file dialog.
## Add it as a child, connect `picked` and `failed`, then call `open`.

signal picked(image: Image)
signal failed(message: String)

## Extensions for desktop dialogs; MIME types for Android's picker.
# WHY no spaces: Android passes the MIME part on as is, and " image/png"
# is not a MIME type.
const FILTER := "*.png,*.jpg,*.jpeg,*.webp;Pictures;image/png,image/jpeg,image/webp"
const IOS_SINGLETON := "BBPhotoPicker"
## Pictures are scaled down to this many pixels on their long side: a 48 MP
## camera photo would otherwise take ~200 MB as a Godot Image. The iOS
## plugin scales before handing the picture over.
const MAX_SIDE := 2048
const CANT_OPEN := "That picture could not be opened. Try a PNG or JPEG."
const NO_PICKER := "Picking pictures needs a newer version of the app."

var _file_dialog: FileDialog
## The picker that asked the iOS plugin last, until it answers. WHY:
## Founder and Designer each have a picker, and both listen to the one
## plugin; only the one that asked last takes the answer, even if an
## earlier question never got one.
static var _asking: PicturePicker = null


## Shows the picker. `picked` or `failed` follows; nothing when cancelled.
func open(title: String) -> void:
	if Engine.has_singleton(IOS_SINGLETON):
		var ios: Object = Engine.get_singleton(IOS_SINGLETON)
		if not ios.is_connected("picked", _on_ios_picked):
			ios.connect("picked", _on_ios_picked)
			ios.connect("failed", _on_ios_failed)
			ios.connect("cancelled", _on_ios_cancelled)
		_asking = self
		ios.call("pick", MAX_SIDE)
		return
	if OS.get_name() == "iOS":
		failed.emit(NO_PICKER)
		return
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(title, "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
				PackedStringArray([FILTER]),
				func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
					if ok and paths.size() > 0:
						_deliver(paths[0]))
		return
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.filters = PackedStringArray([FILTER])
		_file_dialog.title = title
		_file_dialog.file_selected.connect(_deliver)
		add_child(_file_dialog)
	_file_dialog.popup_centered_ratio(0.9)


func _on_ios_picked(path: String) -> void:
	if _asking != self:
		return
	_asking = null
	_deliver(path)
	# The plugin's copy lives in the app's temporary folder; it is read now.
	DirAccess.remove_absolute(path)


func _on_ios_failed(_reason: String) -> void:
	if _asking != self:
		return
	_asking = null
	failed.emit(CANT_OPEN)


func _on_ios_cancelled() -> void:
	if _asking == self:
		_asking = null


func _exit_tree() -> void:
	if _asking == self:
		_asking = null


func _deliver(path: String) -> void:
	var img := load_image(path)
	if img == null:
		failed.emit(CANT_OPEN)
		return
	var long_side := maxi(img.get_width(), img.get_height())
	if long_side > MAX_SIDE:
		var f := float(MAX_SIDE) / long_side
		img.resize(maxi(1, roundi(img.get_width() * f)), maxi(1, roundi(img.get_height() * f)), Image.INTERPOLATE_LANCZOS)
	picked.emit(img)


## Reads a picture from a path or an Android content:// address.
## WHY bytes, not Image.load_from_file: Android's picker returns content://
## addresses with no file extension, and load_from_file picks the decoder
## from the extension. The first bytes say what the picture is.
static func load_image(path: String) -> Image:
	return decode(FileAccess.get_file_as_bytes(path))


## The picture in `bytes` (PNG, JPEG or WebP), or null.
static func decode(bytes: PackedByteArray) -> Image:
	if bytes.size() < 12:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47:
		err = img.load_png_from_buffer(bytes)
	elif bytes[0] == 0xFF and bytes[1] == 0xD8:
		err = img.load_jpg_from_buffer(bytes)
	elif bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = img.load_webp_from_buffer(bytes)
	if err != OK or img.is_empty():
		return null
	return img
