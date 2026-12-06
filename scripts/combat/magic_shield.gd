class_name MagicShield
extends Node3D
## A single animated shield surface, with local impact waves and directional deformation.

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
}
var _style := "energy"
var _scale := 0.6      # the bubble's springy size
var _scale_speed := 0.0


func _ready() -> void:
	var skin := SphereMesh.new()
	skin.radius = RADIUS * 1.005
	skin.height = RADIUS * 2.01
	skin.radial_segments = 64
	skin.rings = 32
	_hex_material.shader = SKINS.get(_style, SKINS.energy)
	_hex.mesh = skin
	_hex.material_override = _hex_material
	_hex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hex.position.y = 0.95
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
		return
	if spell != _spell:
		_spell = spell
		_style = SpellFX.shield_style(spell)
		_hex_material.shader = SKINS.get(_style, SKINS.energy)
	_hex_material.set_shader_parameter("cell_color", spell.shield_tint)
	_hex_material.set_shader_parameter("edge_color", spell.shield_arcs.lerp(Color.WHITE, 0.25))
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
	_time += delta
	_intensity = move_toward(_intensity, 1.0 if active else 0.0, delta * FADE_SPEED)
	_pulse = maxf(0.0, _pulse - delta * 3.0)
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


func _apply() -> void:
	if not active and _reveal <= 0.005 and not _hex.visible:
		return
	_hex.visible = _reveal > 0.005 or _intensity > 0.01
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
