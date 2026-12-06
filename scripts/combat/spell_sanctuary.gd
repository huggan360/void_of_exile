class_name SpellSanctuary
extends Node3D
## The Sanctuary (Legendary spell, Sanctuary of the Last Chapel): a dome of
## golden runes raised round the caster for DURATION seconds (rune_dome
## shader), with a rune circle turning on the ground, motes of light rising
## inside, rays and a warm light. Allies inside are warded (GameServer.domes:
## defence while they stand in it). Visual here; the ward is the server's.

const RADIUS := 4.5
const DURATION := 8.0

var _material: ShaderMaterial
var _age := 0.0


static func raise(parent: Node3D, at: Vector3) -> void:
	if Net.is_server() or not is_instance_valid(parent) or not parent.is_inside_tree(): return
	var dome := SpellSanctuary.new()
	parent.add_child(dome)
	dome.global_position = at


func _ready() -> void:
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
	_material.set_shader_parameter("reveal", ease(minf(rise, fall), 0.4) * 1.05)
	if _age >= DURATION: queue_free()
