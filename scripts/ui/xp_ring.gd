class_name XpRing
extends Control
## Illustrated root-and-crystal level medallion with live XP, in the existing footprint.
const DIAMETER := ItemSlot.SLOT_SIZE * 2.0 + ItemSlot.SLOT_GAP
var level := 1
var progress := 0.0
var _shown := 0.0
var _initialized := false
var _pulse := 0.0
var _level_label := Label.new()
var _base := UIStyle.flat(UIStyle.SURFACE,Color.TRANSPARENT,75,0)
const ROOTS := preload("res://assets/ui/tactical/silver_roots_xp_lime.png")

func _init() -> void:
	custom_minimum_size = Vector2.ONE * DIAMETER

func _ready() -> void:
	UIStyle.add_glass(self,_base)
	var caption := UIStyle.label("LEVEL", 14, UIStyle.TEXT_DIM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_top = 36
	caption.offset_bottom = -90
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UIStyle.text(_level_label, 42, UIStyle.TEXT)
	_level_label.add_theme_font_override("font", UIStyle.heading_font())
	add_child(_level_label)
	_level_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level_label.offset_top = 8
	_level_label.offset_left = 12

func set_values(p_level: int, p_progress: float) -> void:
	var target := 1.0 if p_level >= PlayerStats.MAX_LEVEL else clampf(p_progress, 0.0, 1.0)
	if _initialized and p_level == level and is_equal_approx(target, progress): return
	if not _initialized or p_level < level:
		_shown = target
	elif p_level > level:
		_pulse = 1.0
		_shown = 0.0
	_initialized = true
	level = p_level
	progress = target
	_level_label.text = str(level)
	tooltip_text = "Level %d - MAX" % level if level >= PlayerStats.MAX_LEVEL else "Level %d - %d%% to next" % [level, int(progress * 100)]


func _process(delta: float) -> void:
	_shown = move_toward(_shown, progress, delta * 1.5)
	_pulse = maxf(0.0, _pulse - delta * 1.5)
	queue_redraw()

func _draw() -> void:
	var center := size*.5
	var radius := minf(size.x,size.y)*.5-6
	draw_style_box(_base,Rect2(Vector2.ZERO,size))
	# Preserve the original artwork's aspect ratio when extracting the root crest.
	var source := Rect2(0,0,ROOTS.get_height(),ROOTS.get_height())
	draw_texture_rect_region(ROOTS,Rect2(Vector2(-4,-7),size+Vector2(8,8)),source,Color(1,1,1,.85))
	var start := PI*.22
	var length := PI*1.25
	draw_arc(center,radius,start,start+length,100,Color(UIStyle.TEXT_DIM,.16),2,true)
	if _shown>.001: draw_arc(center,radius,start,start+length*_shown,100,UIStyle.ACCENT.lightened(_pulse*.3),2,true)
