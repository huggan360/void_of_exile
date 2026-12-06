class_name MagicShield
extends Node3D
## The shield round the character: one surface in the spell's style
## (SpellFX.shield_style), a magic soap bubble (energy), a ball of plasma or
## glass hex armour, each its own shader on a shared body (shield_body.gdshaderinc)
## that wobbles, dents where shots land and ripples. It pops up on a spring and
## dissolves in and out; every hit throws sparks off the surface and flashes.

const RADIUS := 1.8  # big enough that the held weapon stays inside
const FADE_SPEED := 7.0
const BRACE_RISE := 14.0  # how fast it gives way to a wave
const BRACE_FALL := 4.0   # and springs back after
const BRACE_HOLD := 0.08  # a push lasts this long (waves push from physics ticks)

var active := false
var _intensity := 0.0
var _pulse := 0.0
var _light := OmniLight3D.new()
var _time := 0.0
var _brace := 0.0
var _brace_target := 0.0
var _brace_hold := 0.0
var _brace_dir := Vector3.FORWARD  # world direction the wave travels
var _spell: Item
var _was_active := false
var _hex := MeshInstance3D.new()
var _hex_material := ShaderMaterial.new()
var _reveal := 0.0
var _hits: Array[Vector4] = []  # local direction, age 0..1
const HIT_LIFE := 0.7
const SKINS := {
	"energy": preload("res://shaders/energy_shield.gdshader"),
	"hex": preload("res://shaders/hex_shield.gdshader"),
	"plasma": preload("res://shaders/plasma_shield.gdshader"),
	"storm": preload("res://shaders/storm_shield.gdshader"),
	"crystal": preload("res://shaders/crystal_shield.gdshader"),
	"holy": preload("res://shaders/holy_shield.gdshader"),
	"void": preload("res://shaders/void_shield.gdshader"),
	"tide": preload("res://shaders/tide_shield.gdshader"),
	"nature": preload("res://shaders/nature_shield.gdshader"),
	"venom": preload("res://shaders/venom_shield.gdshader"),
	"inferno": preload("res://shaders/inferno_shield.gdshader"),
	"spectral": preload("res://shaders/spectral_shield.gdshader"),
	"metal": preload("res://shaders/metal_shield.gdshader"),
}
var _style := "energy"
## A Battle FX shield (BinbunFX) when the spell has one: it replaces the skin.
var _battle: Node3D
var _battle_on := false
var _punch := 0.0
var _scale := 0.6      # the bubble's springy size
var _scale_speed := 0.0


func _ready() -> void:
	var skin := SphereMesh.new()
	skin.radius = RADIUS * 1.005
	skin.height = RADIUS * 2.01
	skin.radial_segments = 64
	skin.rings = 32
	# Over a Battle FX shield the skin is only the hit layer (never a second shield).
	_hex_material.shader = preload("res://shaders/shield_hitlayer.gdshader") if is_instance_valid(_battle) else SKINS.get(_style, SKINS.energy)
	_hex.mesh = skin
	_hex.material_override = _hex_material
	_hex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hex.position.y = 1.05
	add_child(_hex)
	# Shield skins stand on their own; no orbiting geometry obscures them.
	_light.light_color = Color(0.6, 0.75, 1.0)
	_light.omni_range = 4.0
	_light.position.y = 1.0
	_light.light_volumetric_fog_energy = 0.5
	add_child(_light)
	_apply()


## Takes on the look of a spell: its tint, arc colors and how hard it warps.
func set_spell(spell: Item) -> void:
	if spell == null:
		_spell = null
		active = false
		_was_active = false
		_reveal = 0.0
		_intensity = 0.0
		_hits.clear()
		if is_instance_valid(_battle):
			_battle.hide()
			_battle.queue_free()
		_battle = null
		_battle_on = false
		_hex.hide()
		_light.hide()
		return
	var changed := _spell == null or spell.id != _spell.id
	_spell = spell
	if changed:
		_style = SpellFX.shield_style(spell)
		_hex_material.shader = SKINS.get(_style, SKINS.energy)
		_make_battle(spell)
	var icon := SpellFX.icon_colors(spell)
	_hex_material.set_shader_parameter("cell_color", (icon[1] as Color))
	_hex_material.set_shader_parameter("edge_color", (icon[0] as Color).lerp(Color.WHITE, 0.25))
	_hex_material.set_shader_parameter("variant", SpellFX.shield_variant(spell))
	# Finer, livelier veins for the stronger spells.
	_hex_material.set_shader_parameter("vein_scale", 2.2 + (1.0 if spell.is_special() else spell.tier * 0.15))
	_hex_material.set_shader_parameter("flicker", 1.6 if spell.is_special() else 0.6 + spell.tier * 0.12)
	if _style == "hex": _hex_material.set_shader_parameter("plates", preload("res://shaders/ward_plates.png"))
	_light.light_color = spell.shield_tint.lerp(spell.shield_arcs, 0.5)


## A flash when the shield soaks up a hit.
func flash() -> void:
	_pulse = 0.18


## Every projectile dents the bubble in its incoming direction, like a warp wave.
func impact(direction: Vector3, contact := Vector3.INF) -> void:
	flash()
	if is_inside_tree() and direction.length() > 0.01 and not Net.is_server():
		var point := contact if contact.is_finite() else _hex.global_position - direction.normalized() * RADIUS * _hex.scale.x
		_spark_burst(point, (point - _hex.global_position).normalized())
		if is_instance_valid(_battle):
			BinbunFX.hit(get_parent(), point, _spell.shield_arcs if _spell else Color(0.7, 0.9, 1.0), -1, 0.6)
			_punch = 1.0
	if direction.length() > 0.01:
		var local := -direction.normalized()
		if is_inside_tree():
			local = _hex.to_local(contact).normalized() if contact.is_finite() else (_hex.global_basis.inverse() * local).normalized()
		_hits.push_front(Vector4(local.x, local.y, local.z, 0.001))
		if _hits.size() > 8: _hits.resize(8)


## A warp wave travelling along `direction` is pushing on the shield this
## frame, with `strength` 0..1. Call every frame while it's in contact.
func brace(direction: Vector3, strength: float) -> void:
	direction.y = 0.0
	if direction.length() < 0.01 or not active:
		return
	if _brace < 0.05:
		_brace_dir = direction.normalized()
		_pulse = 0.18
	_brace_dir = _brace_dir.slerp(direction.normalized(), 0.5)
	_brace_target = maxf(_brace_target, clampf(strength, 0.0, 1.0))
	_brace_hold = BRACE_HOLD


func _process(delta: float) -> void:
	if _spell == null: active = false
	_time += delta
	_intensity = move_toward(_intensity, 1.0 if active else 0.0, delta * FADE_SPEED)
	_pulse = maxf(0.0, _pulse - delta * 3.0)
	_punch = maxf(0.0, _punch - delta * 6.0)
	_brace_hold -= delta
	if not active or _brace_hold <= 0.0:
		_brace_target = 0.0  # waves have to keep pushing to keep it bent
	var rate := BRACE_RISE if _brace_target > _brace else BRACE_FALL
	_brace = move_toward(_brace, _brace_target, delta * rate)
	if active != _was_active:
		_was_active = active
		var heavy := _spell != null and _spell.is_special()
		if active: _scale_speed += 3.0  # pops up past its size, then settles
		if not active and _spell != null and is_inside_tree():
			SpellFX.flash(self, _hex.global_position, SpellFX.style(_spell).accent, 1.4 if heavy else 1.0)
	# The bubble's size on a spring.
	var target := 1.0 if active else 0.6
	_scale_speed += (target - _scale) * 140.0 * delta
	_scale_speed *= exp(-11.0 * delta)
	_scale += _scale_speed * delta
	# The skin climbs up from the ground over a third of a second, and falls away the same way.
	_reveal = move_toward(_reveal, 1.0 if active else 0.0, delta * (3.0 if active else 4.0))
	for i in range(_hits.size() - 1, -1, -1):
		var h := _hits[i]
		h.w += delta / HIT_LIFE
		if h.w >= 1.0: _hits.remove_at(i)
		else: _hits[i] = h
	_apply()


## The spell's Battle FX shield, recoloured towards the spell (G-tier seals
## take their own colours outright), sized to our bubble.
func _make_battle(spell: Item) -> void:
	if is_instance_valid(_battle):
		_battle.hide()
		_battle.queue_free()
	_battle = null
	_battle_on = false
	var path := SpellFX.battle_shield(spell)
	if path == "": return
	_battle = BinbunFX.make(path)
	if _battle == null: return
	_hex_material.shader = preload("res://shaders/shield_hitlayer.gdshader")
	# Its look comes from the spell's own 8x8 icon.
	var icon := SpellFX.icon_colors(spell)
	var plain := spell.tier <= 5 and not spell.is_special()
	var a: Color = (icon[0] as Color) if plain else (_battle.get("primary_color") as Color).lerp(icon[0], 0.55)
	var b: Color = (icon[1] as Color) if plain else (_battle.get("secondary_color") as Color).lerp(icon[1], 0.55)
	BinbunFX.tint(_battle, a, b, (icon[2] as Color))
	if plain: _battle.set("emission", float(_battle.get("emission")) * 0.7)
	_battle.scale = Vector3.ONE * RADIUS / 2.0
	_battle.position.y = 1.05
	_battle.visible = active
	add_child(_battle)
	_battle_on = active
	_battle.set("emitting", active)


func _apply() -> void:
	# Over a Battle FX shield the skin only shows its hits (shield_hitlayer).
	_hex.visible = (_reveal > 0.005 or _intensity > 0.01) and (not is_instance_valid(_battle) or not _hits.is_empty())
	if is_instance_valid(_battle):
		# Pack meshes can retain pixels after their dissolve animation finishes.
		# Gate the whole effect, including on the first frame after equipping.
		_battle.visible = active or _reveal > 0.005 or _intensity > 0.01
		if active != _battle_on:
			_battle_on = active
			_battle.set("emitting", active)
		# A hit knocks the shield: it squashes in along the shot and springs back.
		var squash := _punch * sin(_punch * 14.0) * 0.12
		_battle.scale = Vector3.ONE * RADIUS / 2.0 * _scale * (1.0 - squash)
	_hex_material.set_shader_parameter("reveal", _reveal)
	_hex_material.set_shader_parameter("pulse", _pulse)
	var packed: Array[Vector4] = []
	for h in _hits: packed.append(h)
	packed.resize(8)
	_hex_material.set_shader_parameter("hits", packed)
	_light.visible = _hex.visible
	# Light crackles like the arcs on the surface.
	var crackle := 0.95 + 0.05 * sin(_time * 2.0)
	_light.light_energy = (0.8 + _pulse * 2.0) * crackle * _intensity
	_hex.scale = Vector3.ONE * maxf(0.3, _scale + _pulse * 0.04)
	_hex_material.set_shader_parameter("pressure", _brace)
	_hex_material.set_shader_parameter("pressure_axis", (_hex.global_basis.inverse() * _brace_dir).normalized())


## Sparks spraying off the surface where a shot struck, and a quick flash.
func _spark_burst(point: Vector3, outward: Vector3) -> void:
	var color: Color = _spell.shield_arcs if _spell else Color(0.75, 0.9, 1.0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/hazard_spark.gdshader")
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("hot", 3.5)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.11
	quad.material = m
	var pm := ParticleProcessMaterial.new()
	pm.direction = outward
	pm.spread = 55.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -6.0, 0)
	pm.damping_min = 2.0
	pm.damping_max = 5.0
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = quad
	p.amount = 22
	p.lifetime = 0.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(p)
	p.global_position = point
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 3.5
	light.light_energy = 2.5
	p.add_child(light)
	var tween := p.create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.25)
	p.get_tree().create_timer(0.8).timeout.connect(p.queue_free)
