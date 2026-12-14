class_name BootPlate
extends Control
## One layered art plate (assets/ui/boot/plates): sky, far, mid and near
## layers drawn at their own depths. `travel` moves the camera toward the
## plate's focus point, so nearer layers grow faster (parallax) and the near
## layer flies past the camera. The launch cinematic dives through these and
## the launch loading screen drifts slowly over them.
const DIR := "res://assets/ui/boot/plates/"
const LAYERS := ["0_sky", "1_far", "2_mid", "3_near"]
## Distance of each layer from the camera at travel 0.
const DEPTHS := [6.0, 3.2, 2.0, 1.35]

var id := ""
var caption := ""
## The point the camera flies toward, in normalized image coordinates.
var focus := Vector2(0.5, 0.5)
var travel := 0.0:
	set(value):
		travel = value
		queue_redraw()
var _paths: PackedStringArray = []
var _textures: Array[Texture2D] = []


static func catalog() -> Array:
	var file := FileAccess.open(DIR + "plates.json", FileAccess.READ)
	if file == null: return []
	var data: Variant = JSON.parse_string(file.get_as_text())
	var plates := []
	# Keyed by plate id, in montage order.
	if data is Dictionary:
		for id: String in data:
			var entry: Dictionary = data[id]
			entry.id = id
			plates.append(entry)
	return plates


## Null when the plate's layers are missing.
static func make(entry: Dictionary) -> BootPlate:
	var plate := BootPlate.new()
	plate.id = str(entry.get("id", ""))
	plate.caption = str(entry.get("caption", ""))
	var spot: Variant = entry.get("focus", [0.5, 0.5])
	if spot is Array and spot.size() == 2: plate.focus = Vector2(spot[0], spot[1])
	for layer: String in LAYERS:
		var path := "%s%s_%s.webp" % [DIR, plate.id, layer]
		if not ResourceLoader.exists(path):
			plate.free()
			return null
		plate._paths.append(path)
	# Decode on a worker while the starfield plays; the first draw collects them.
	for path in plate._paths: ResourceLoader.load_threaded_request(path)
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://shaders/boot_plate.gdshader")
	plate.material = shade
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return plate


func set_reveal(center: Vector2, radius: float, flash := 0.0) -> void:
	var shade := material as ShaderMaterial
	shade.set_shader_parameter("reveal_center", center)
	shade.set_shader_parameter("reveal_radius", radius)
	shade.set_shader_parameter("reveal_soft", maxf(60.0, size.length() * 0.06))
	shade.set_shader_parameter("flash", flash)
	shade.set_shader_parameter("screen_size", size)


func open_fully() -> void:
	set_reveal(size * 0.5, size.length() * 4.0)


func layer_scale(index: int) -> float:
	var depth: float = DEPTHS[index]
	return depth / maxf(0.12, depth - travel)


## Where the focus point currently is on screen (where the next plate opens).
func focus_on_screen() -> Vector2:
	return _layer_rect(2).position + focus * _layer_rect(2).size


func _loaded() -> bool:
	if _textures.size() < _paths.size():
		for path in _paths: _textures.append(ResourceLoader.load_threaded_get(path) as Texture2D)
	return _textures.size() == LAYERS.size() and not _textures.has(null)


func _layer_rect(index: int) -> Rect2:
	if not _loaded(): return Rect2(Vector2.ZERO, size)
	var texture := _textures[index]
	var image := Vector2(texture.get_size())
	var cover := maxf(size.x / image.x, size.y / image.y)
	var drawn := image * cover * layer_scale(index)
	# Ease the view from the middle of the picture toward the focus, but never
	# past the picture's edges.
	var pull := smoothstep(0.0, 1.0, clampf(travel * 1.6, 0.0, 1.0)) * 0.85 + 0.15
	var look := Vector2(0.5, 0.5).lerp(focus, pull)
	var half := size * 0.5 / drawn
	look = look.clamp(half, Vector2.ONE - half)
	return Rect2(size * 0.5 - look * drawn, drawn)


func _draw() -> void:
	if not _loaded(): return
	for index in _textures.size():
		var tint := Color.WHITE
		if index == 3:
			# The near layer passes the camera: gone before it blurs.
			tint.a = 1.0 - smoothstep(2.4, 3.6, layer_scale(index))
			if tint.a <= 0.0: continue
		draw_texture_rect(_textures[index], _layer_rect(index), false, tint)
