class_name InkLoadingScreen
extends Control
## Authored game landscape, retained weapon loops and a measured bottom-edge loader.
const WEAPONS := ["bow", "wand", "trident"]
const FPS := 5.0
var _where := Label.new()
var _art := TextureRect.new()
var _bar := ProgressBar.new()
var _percent := Label.new()
var _progress := 0.0
var _shown := 0.0
var _elapsed := 0.0
var _frame := -1
var _variant := 0
var _frames: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UIStyle.theme()
	var background := TextureRect.new()
	background.texture = preload("res://assets/ui/tactical/mother_tree_loading.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var shade := ColorRect.new()
	shade.color = Color("0b1112", .35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var info := VBoxContainer.new()
	info.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	info.offset_left = 64
	info.offset_top = -170
	info.offset_right = 900
	info.offset_bottom = -68
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)
	info.add_child(UIStyle.label("TRAVELLING TO",16,UIStyle.ACCENT))
	UIStyle.text(_where,48,UIStyle.TEXT)
	_where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_where.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(_where)
	_art.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_art.offset_left = -290
	_art.offset_top = -220
	_art.offset_right = -48
	_art.offset_bottom = -70
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://shaders/loading_stipple.gdshader")
	_art.material = ink
	add_child(_art)
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -4
	_bar.offset_bottom = 0
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("background",UIStyle.flat(Color("17201b"),Color.TRANSPARENT,0,0))
	_bar.add_theme_stylebox_override("fill",UIStyle.flat(UIStyle.ACCENT,Color.TRANSPARENT,0,0))
	add_child(_bar)
	_percent.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_percent.position = Vector2(64,-44)
	_percent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIStyle.text(_percent,16,UIStyle.TEXT_DIM)
	add_child(_percent)
	_build_frames()
	_select_variant(_rng.randi_range(0,2))
	visibility_changed.connect(_visibility_changed)
	set_process(is_visible_in_tree())

func _build_frames() -> void:
	for weapon: String in WEAPONS:
		var texture: Texture2D = load("res://assets/ui/black/loading/"+weapon+".png")
		var cell := texture.get_size()/Vector2(3,2)
		var frames: Array[AtlasTexture] = []
		for i in 6:
			var origin := Vector2(i%3,i/3)*cell
			var region := Rect2(origin,cell)
			# Tight vertical crops keep the slender weapons readable at menu scale.
			if weapon!="bow":
				region.position.y += cell.y*0.25
				region.size.y *= 0.5
			var frame := AtlasTexture.new()
			frame.atlas = texture
			frame.region = region
			frame.filter_clip = true
			frames.append(frame)
		_frames.append(frames)

func _select_variant(index: int) -> void:
	_variant = index
	_frame = -1
	_elapsed = 0.0
	_show_frame(0)

func _show_frame(index: int) -> void:
	if _frames.is_empty() or index==_frame: return
	_frame = index
	_art.texture = _frames[_variant][index]

func set_destination(place_name: String) -> void:
	set_destination_name(place_name)
	_progress = 0.0
	_shown = 0.0
	_bar.value = 0.0
	_select_variant(_rng.randi_range(0,2))

func set_destination_name(place_name: String) -> void:
	_where.text = place_name

func set_progress(value: float) -> void:
	_progress = maxf(_progress,clampf(value,0.0,1.0))

func _visibility_changed() -> void:
	set_process(is_visible_in_tree())

func _process(delta: float) -> void:
	_elapsed += delta
	_show_frame(int(floor(_elapsed*FPS))%6)
	_shown = move_toward(_shown,1.0,delta*2.0) if _progress==1.0 else lerpf(_shown,_progress,1.0-exp(-delta*7.0))
	_bar.value = _shown
	_percent.text = "LOADING  /  %02d%%" % int(_shown*100.0)
