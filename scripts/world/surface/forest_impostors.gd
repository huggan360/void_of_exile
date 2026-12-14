class_name ForestImpostors
extends RefCounted
## Shared two-triangle meshes and directional captures for the far forest.
static var _index := {}
static var _materials := {}
static var _quad: QuadMesh


static var _lock := Mutex.new()


## The capture index (read on the main thread before any worker asks).
static func load_index() -> void:
	if not _index.is_empty(): return
	var path := "res://props/surface/forest_impostors/index.json"
	if FileAccess.file_exists(path): _index = JSON.parse_string(FileAccess.get_file_as_string(path))


static func has_material(kind: String) -> bool:
	_lock.lock()
	var known := _materials.has(kind)
	_lock.unlock()
	return known


## Worker-safe: a kind's capture atlas decoded with its mipmaps, or null.
## Decoding on the main thread stalled a frame by ~20-100 ms per new kind.
static func atlas_image(kind: String) -> Image:
	if not _index.has(kind): return null
	var bytes := FileAccess.get_file_as_bytes(str(_index[kind].texture))
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK or image.is_empty(): return null
	image.generate_mipmaps()
	return image


## A kind's impostor material (null when it has no captures). `atlas`: its
## image already decoded on a worker (atlas_image), else it is read here.
## Worker-safe once load_index() has run, but FarForest makes them on the main
## thread (from an atlas decoded on a worker) so the texture upload is budgeted.
static func material(kind: String, atlas: Image = null) -> ShaderMaterial:
	_lock.lock()
	var known: ShaderMaterial = _materials.get(kind)
	_lock.unlock()
	if known != null: return known
	load_index()
	if not _index.has(kind): return null
	var texture := atlas if atlas != null else atlas_image(kind)
	if texture == null: return null
	var info: Dictionary = _index[kind]
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/forest_impostor.gdshader")
	material.set_shader_parameter("atlas", ImageTexture.create_from_image(texture))
	var frames := PackedVector4Array()
	for frame: Array in info.frames:
		frames.append(Vector4(float(frame[0]), float(frame[1]), float(frame[2]), float(frame[3])))
	material.set_shader_parameter("frames", frames)
	_lock.lock()
	# Two workers may make the same kind at once: the first one kept wins.
	if _materials.has(kind): material = _materials[kind]
	else: _materials[kind] = material
	_lock.unlock()
	return material


static func mesh() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _quad
