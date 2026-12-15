class_name BootPlate
extends Control
## One layered art plate: sky, far, mid and near layers drawn at their own
## depths. `travel` moves the camera in a straight line toward the plate's
## focus point: the focus stays put on screen, nearer layers grow faster
## (parallax) and the near layer flies past the camera. A straight line toward
## a point inside the picture never shows a layer's edge, so nothing is
## clamped. The launch cinematic dives through assets/ui/boot/intro, the
## launch loading screen drifts slowly over assets/ui/boot/plates.
const PLATES := "res://assets/ui/boot/plates/"
const INTRO := "res://assets/ui/boot/intro/"
const LAYERS := ["0_sky", "1_far", "2_mid", "3_near"]
## Distance of each layer from the camera at travel 0.
const DEPTHS := [6.0, 3.2, 2.0, 1.15]
const MID := 2.0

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


## Camera travel for a steady zoom: the mid layer grows by e^zoom.
static func travel_for_zoom(zoom: float) -> float:
	return MID * (1.0 - exp(-zoom))


static func catalog(dir: String, manifest: String) -> Array:
	var file := FileAccess.open(dir + manifest, FileAccess.READ)
	if file == null: return []
	var data: Variant = JSON.parse_string(file.get_as_text())
	var plates := []
	# Keyed by plate id, in montage order.
	if data is Dictionary:
		for id: String in data:
			var entry: Dictionary = data[id]
			entry.id = id
			entry.dir = dir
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
		var path := "%s%s_%s.webp" % [entry.get("dir", PLATES), plate.id, layer]
		if not ResourceLoader.exists(path):
			plate.free()
			return null
		plate._paths.append(path)
	# Decode on a worker while the starfield plays; the first draw collects them.
	for path in plate._paths: ResourceLoader.load_threaded_request(path)
	var shade := ShaderMaterial.new()
	shade.shader = preload("res://shaders/boot_plate.gdshader")
	shade.set_shader_parameter("lift", float(entry.get("lift", 1.0)))
	shade.set_shader_parameter("vignette", float(entry.get("vignette", 0.28)))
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
	return depth / maxf(0.05, depth - travel)


## Where the focus point is on screen (where the next plate opens). It does
## not move: the camera flies straight at it.
func focus_on_screen() -> Vector2:
	return size * 0.5 + (focus - Vector2(0.5, 0.5)) * _base()


## Whether every layer has finished loading (they decode on worker threads).
func ready_to_draw() -> bool:
	for path in _paths:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
	return true


func _loaded() -> bool:
	if _textures.size() < _paths.size():
		for path in _paths: _textures.append(ResourceLoader.load_threaded_get(path) as Texture2D)
	return _textures.size() == LAYERS.size() and not _textures.has(null)


## The mid layer's size at travel 0: covers the screen with a little overscan.
func _base() -> Vector2:
	var image := Vector2(16.0, 9.0)
	if _loaded(): image = Vector2(_textures[2].get_size())
	return image * maxf(size.x / image.x, size.y / image.y) * 1.02


func _layer_rect(index: int) -> Rect2:
	var base := _base()
	var grown := layer_scale(index)
	var drawn := base * grown
	var lean := (focus - Vector2(0.5, 0.5)) * base * (grown - 1.0)
	return Rect2(size * 0.5 - drawn * 0.5 - lean, drawn)


func _draw() -> void:
	if not _loaded(): return
	for index in _textures.size():
		var tint := Color.WHITE
		if index == 3:
			# The near layer passes the camera: gone before it blurs.
			tint.a = 1.0 - smoothstep(2.4, 3.6, layer_scale(index))
			if tint.a <= 0.0: continue
		draw_texture_rect(_textures[index], _layer_rect(index), false, tint)
