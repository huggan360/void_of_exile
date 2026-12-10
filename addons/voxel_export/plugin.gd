@tool
extends EditorPlugin
## Imported VOX scenes do not contain the original bytes used by VoxModel, and
## imported PNGs not the pictures read raw (the forest impostor atlases).
class NativeVoxelExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "NativeVoxelSources"

	func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		# Stamp the source revision into every export, including manual builds.
		var info := {build_id=preload("res://scripts/build_info.gd").source_build_id()}
		add_file("res://build_info.json",JSON.stringify(info).to_utf8_buffer(),false)
		# realm/: the Mother Tree's voxels (realm/surface/mother_tree), missing from exports before 2026-12-08.
		for folder in ["res://creatures", "res://characters", "res://props", "res://obstacles", "res://realm"]:
			_add_sources(folder)
		var atlases := "res://props/surface/forest_impostors"
		for file in DirAccess.get_files_at(atlases):
			if file.ends_with(".png"):
				add_file(atlases.path_join(file), FileAccess.get_file_as_bytes(atlases.path_join(file)), false)

	func _add_sources(folder: String) -> void:
		for file in DirAccess.get_files_at(folder):
			if file.ends_with(".vox"):
				var path := folder.path_join(file)
				add_file(path, FileAccess.get_file_as_bytes(path), false)
		for directory in DirAccess.get_directories_at(folder):
			if directory not in ["staging", "source_32"]:
				_add_sources(folder.path_join(directory))

var _exporter: NativeVoxelExport

func _enter_tree() -> void:
	_exporter = NativeVoxelExport.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
