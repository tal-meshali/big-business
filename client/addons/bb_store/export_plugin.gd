@tool
extends EditorPlugin
## Puts the Google Play store plugin (android/store) and RevenueCat's SDK into
## Android exports that build with Gradle. Without the library, which
## tools/android-store.sh builds, or without Gradle (the emulator preset), the
## game exports without a store. iOS needs nothing here: its plugin is the
## .gdextension that tools/ios-store.sh writes beside this file.

var _export: AndroidStore


func _enter_tree() -> void:
	_export = AndroidStore.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class AndroidStore extends EditorExportPlugin:
	## From client/addons, where Godot looks for plugin libraries.
	const LIBRARY := "bb_store/android/bb-store.aar"
	## The version android/store/build.gradle.kts is built against.
	const REVENUECAT := "com.revenuecat.purchases:purchases:10.14.1"

	func _get_name() -> String:
		return "BBStore"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _built() -> bool:
		return FileAccess.file_exists("res://addons/" + LIBRARY)

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([LIBRARY]) if _built() else PackedStringArray()

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([REVENUECAT]) if _built() else PackedStringArray()
