class_name VoxelFire
extends Node3D
## A fire burning in the world: campfires, burning trees and characters,
## wrecked ship parts. Its look is FireFX (flame sheets, fire puffs, embers,
## smoke, heat haze, coals and a flickering light), drawn only while on screen.
## Ground fires ignite actors passing through. (The name is older than the look.)

const DRAW_DISTANCE := 70.0

## 1 = campfire-sized; larger values make bigger, brighter fires.
var size := 1.0
## Burning characters carry visual flames, never another contact hazard.
var contact_burn := true
## FireFX palette: fire, ghost, frost, void, holy, venom, blood.
var palette := "fire"
## How far away it still draws (wrecked ships are seen from far off).
var draw_distance := DRAW_DISTANCE
var fx: FireFX

var _light: OmniLight3D
var _time := randf() * 10.0


func _init(p_size := 1.0) -> void:
	size = p_size


## Kept for callers that warm fires while a world loads; the fire shaders need nothing up front.
static func warm(_size: float) -> void:
	pass

func _ready() -> void:
	if contact_burn: _register_contact.call_deferred()
	if Net.is_server():
		set_process(false)
		return
	var character := has_meta("burning_character")
	var on_ground := position.y <= 0.3 and not character
	fx = FireFX.flame(size, {palette = palette, smoke = not character, haze = not character and size >= 0.9,
		coals = on_ground, height = 0.9 if character else 1.0})
	add_child(fx)
	_light = fx.light
	if _light:
		_light.distance_fade_begin = draw_distance - 20.0
		_light.distance_fade_length = 15.0
	var bounds := AABB(Vector3(-1.5, -0.5, -1.5) * size, Vector3(3, 4.5, 3) * size)
	for node in fx.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).visibility_range_end = draw_distance
	# Rendering distance alone does not stop GPU particle simulation. Run the
	# fire only while it is on screen (slightly before it comes into view).
	var notifier := VisibleOnScreenNotifier3D.new()
	notifier.aabb = bounds.grow(4)
	notifier.screen_entered.connect(func() -> void: _awake(true))
	notifier.screen_exited.connect(func() -> void: _awake(false))
	add_child(notifier)
	_awake(false)
	set_process(false)


func _awake(on: bool) -> void:
	if not is_instance_valid(fx): return
	fx.visible = on
	fx.set_process(on)
	for p in fx.find_children("*", "GPUParticles3D", true, false):
		if not (p as GPUParticles3D).one_shot: (p as GPUParticles3D).emitting = on

func _register_contact() -> void:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is GameWorld:
			(ancestor as GameWorld).register_contact_fire(self)
			return
		ancestor = ancestor.get_parent()
