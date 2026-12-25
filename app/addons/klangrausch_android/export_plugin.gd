@tool
extends EditorPlugin

var _export: Exporter


func _enter_tree() -> void:
	_export = Exporter.new()
	add_export_plugin(_export)


func _exit_tree() -> void:
	remove_export_plugin(_export)
	_export = null


class Exporter extends EditorExportPlugin:
	func _get_name() -> String:
		return "KlangrauschAndroid"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return ["klangrausch_android/klangrausch_android.aar"]
