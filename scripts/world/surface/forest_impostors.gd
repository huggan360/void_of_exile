class_name ForestImpostors
extends RefCounted
## Shared two-triangle meshes and directional captures for the far forest.
static var _index := {}
static var _materials := {}
static var _quad: QuadMesh


static func material(kind: String) -> ShaderMaterial:
	if _materials.has(kind): return _materials[kind]
	if _index.is_empty():
		var path := "res://props/surface/forest_impostors/index.json"
		if not FileAccess.file_exists(path): return null
		_index = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _index.has(kind): return null
	var info: Dictionary = _index[kind]
	var texture := Image.load_from_file(ProjectSettings.globalize_path(info.texture))
	if texture == null or texture.is_empty(): return null
	texture.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/forest_impostor.gdshader")
	material.set_shader_parameter("atlas", ImageTexture.create_from_image(texture))
	var frames := PackedVector4Array()
	for frame: Array in info.frames:
		frames.append(Vector4(float(frame[0]), float(frame[1]), float(frame[2]), float(frame[3])))
	material.set_shader_parameter("frames", frames)
	_materials[kind] = material
	return material


static func mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad
