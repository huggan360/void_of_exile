class_name SpellSanctuary
extends Node3D
## The Sanctuary (Legendary spell, Sanctuary of the Last Chapel): a dome of
## golden runes raised round the caster for DURATION seconds (rune_dome
## shader), with a rune circle turning on the ground, motes of light rising
## inside, rays and a warm light. Allies inside are warded (GameServer.domes:
## defence while they stand in it). Visual here; the ward is the server's.

const RADIUS := 4.5
const DURATION := 5.6
const COST := 300
static var active: Array[SpellSanctuary] = []

var _material: ShaderMaterial
var _age := 0.0


static func raise(parent: Node3D, at: Vector3) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var dome := SpellSanctuary.new()
	parent.add_child(dome)
	dome.global_position = at


func _ready() -> void:
	active.append(self)
	if Net.is_server(): return
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS
	sphere.is_hemisphere = true
	sphere.radial_segments = 64
	sphere.rings = 24
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/rune_dome.gdshader")
	var dome := MeshInstance3D.new()
	dome.mesh = sphere
	dome.material_override = _material
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	var circle_mat := ShaderMaterial.new()
	circle_mat.shader = preload("res://shaders/hazard_sigil.gdshader")
	circle_mat.set_shader_parameter("tint", Color(1.0, 0.8, 0.35))
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * RADIUS * 2.1
	var circle := MeshInstance3D.new()
	circle.mesh = plane
	circle.material_override = circle_mat
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	circle.position.y = 0.05
	add_child(circle)
	var motes := GearFX._motes(Color(1.0, 0.85, 0.45), 60, 2.5, Vector3(0, 0.6, 0), RADIUS * 0.8, 0.09)
	motes.position.y = 0.3
	add_child(motes)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.82, 0.5)
	light.light_energy = 2.0
	light.omni_range = RADIUS * 2.0
	light.position.y = 2.0
	add_child(light)


func _process(delta: float) -> void:
	_age += delta
	var rise := clampf(_age / 0.6, 0.0, 1.0)
	var fall := clampf((DURATION - _age) / 0.6, 0.0, 1.0)
	if _material: _material.set_shader_parameter("reveal", ease(minf(rise, fall), 0.4) * 1.05)
	if _age >= DURATION: queue_free()


func _exit_tree() -> void:
	active.erase(self)


## Swept entry into the upper half sphere. Shots created inside are never
## intercepted, even after leaving it. A projectile that crosses the entire
## dome in one frame still meets its entry surface.
static func entry_fraction(from: Vector3, to: Vector3, origin: Vector3, center: Vector3, radius := RADIUS) -> float:
	if origin.distance_squared_to(center) < radius * radius: return -1.0
	var delta := to - from
	var offset := from - center
	var a := delta.length_squared()
	if a < 0.000001: return -1.0
	var b := 2.0 * offset.dot(delta)
	var c := offset.length_squared() - radius * radius
	var discriminant := b * b - 4.0 * a * c
	if discriminant < 0.0: return -1.0
	var t := (-b - sqrt(discriminant)) / (2.0 * a)
	if t < 0.0 or t > 1.0 or from.lerp(to, t).y < center.y: return -1.0
	return t


static func intercept(context: Node3D, from: Vector3, to: Vector3, origin: Vector3) -> Dictionary:
	var hit := {}
	var best := INF
	for dome in active:
		if not is_instance_valid(dome) or not dome.is_inside_tree() or dome._age >= DURATION: continue
		if dome.get_world_3d() != context.get_world_3d(): continue
		var t := entry_fraction(from, to, origin, dome.global_position)
		if t >= 0.0 and t < best:
			best = t
			hit = {position = from.lerp(to, t)}
	return hit
