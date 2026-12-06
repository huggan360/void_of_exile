class_name MagicShield
extends Node3D
## The warp-shield bubble around the character. Purely visual; Player
## decides when it's up and what it blocks. All magic in the game uses this
## warped-space look.
##
## When a warp wave (an enemy ripple) washes over it, brace() makes the bubble
## lean into it: it dents where the wave hits, streams back into a teardrop
## and sheds streaks of light past its sides, like walking into a gale.
##
## Over the bubble lies the shield's skin in the spell's style
## (SpellFX.shield_style): a clear energy bubble of flowing veins, a hex
## lattice or a ball of red-hot plasma. Raising it climbs a curtain of light up
## from the ground, every hit flares where it lands and ripples across, and the
## bubble springs up and wobbles.
##
## Three rings of runes (rune_ring.gdshader) turn round it like a gyroscope.
## Raising the shield snaps them in from wide and fast; letting go flings them
## outward as they fade.

const RADIUS := 1.35
const FADE_SPEED := 7.0
const BRACE_RISE := 14.0  # how fast it gives way to a wave
const BRACE_FALL := 4.0   # and springs back after
const BRACE_HOLD := 0.08  # a push lasts this long (waves push from physics ticks)

var active := false
var _intensity := 0.0
var _pulse := 0.0
var _material := ShaderMaterial.new()
var _mesh := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _time := 0.0
var _brace := 0.0
var _brace_target := 0.0
var _brace_hold := 0.0
var _brace_dir := Vector3.FORWARD  # world direction the wave travels
var _wind := _make_wind()
var _spell: Item
var _aura := Node3D.new()
var _rings: Array[Node3D] = []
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
const RUNE_RING := preload("res://shaders/rune_ring.gdshader")
var _style := "energy"
var _runes: Array[Dictionary] = []  # {pivot, spin node, material, tilt axis, spin, drift}
var _open := 0.0       # 0 rings away, 1 rings in place
var _scale := 0.6      # the bubble's springy size
var _scale_speed := 0.0


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 48
	sphere.rings = 24
	_material.shader = preload("res://shaders/warp_shield.gdshader")
	_material.set_shader_parameter("lens_only", 1.0)  # one shield: the skin is the look, this only bends the light
	_mesh.mesh = sphere
	_mesh.material_override = _material
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.position.y = 0.95
	add_child(_mesh)
	var skin := SphereMesh.new()
	skin.radius = RADIUS * 1.005
	skin.height = RADIUS * 2.01
	skin.radial_segments = 64
	skin.rings = 32
	_hex_material.shader = SKINS.get(_style, SKINS.energy)
	_hex.mesh = skin
	_hex.material_override = _hex_material
	_hex.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hex.position.y = _mesh.position.y
	add_child(_hex)
	_build_runes()
	_light.light_color = Color(0.6, 0.75, 1.0)
	_light.omni_range = 4.0
	_light.position.y = 1.0
	_light.light_volumetric_fog_energy = 0.5
	add_child(_light)
	add_child(_wind)
	_aura.position.y = _mesh.position.y
	add_child(_aura)
	_apply()


## Takes on the look of a spell: its tint, arc colors and how hard it warps.
func set_spell(spell: Item) -> void:
	if spell == null:
		return
	if spell != _spell:
		_spell = spell
		_material.set_shader_parameter("darkness", SpellFX.style(spell).darkness)
		_style = SpellFX.shield_style(spell)
		_hex_material.shader = SKINS.get(_style, SKINS.energy)
	_material.set_shader_parameter("tint", spell.shield_tint)
	_material.set_shader_parameter("arc_color", spell.shield_arcs)
	(_wind.process_material as ParticleProcessMaterial).color = spell.shield_arcs
	_material.set_shader_parameter("rainbow", spell.shield_rainbow)
	_material.set_shader_parameter("warp", spell.warp)
	_hex_material.set_shader_parameter("cell_color", spell.shield_tint)
	_hex_material.set_shader_parameter("edge_color", spell.shield_arcs.lerp(Color.WHITE, 0.25))
	# Finer, livelier veins for the stronger spells.
	_hex_material.set_shader_parameter("vein_scale", 2.2 + (1.0 if spell.is_special() else spell.tier * 0.15))
	_hex_material.set_shader_parameter("flicker", 1.6 if spell.is_special() else 0.6 + spell.tier * 0.12)
	_hex_material.set_shader_parameter("hex_scale", 3.0 + (1.2 if spell.is_special() else spell.tier * 0.18))
	for r: Dictionary in _runes:
		var m: ShaderMaterial = r.material
		m.set_shader_parameter("ring_color", spell.shield_tint.lerp(spell.shield_arcs, 0.4))
		m.set_shader_parameter("glyph_color", spell.shield_arcs.lerp(Color.WHITE, 0.35))
		m.set_shader_parameter("style", SpellFX.style_index(_style))
		m.set_shader_parameter("flow", 1.6 if spell.is_special() else 1.0)
	_light.light_color = spell.shield_tint.lerp(spell.shield_arcs, 0.5)


## A flash when the shield soaks up a hit.
func flash() -> void:
	_pulse = 1.0


## Every projectile dents the bubble in its incoming direction, like a warp wave.
func impact(direction: Vector3) -> void:
	flash()
	if direction.length() > 0.01:
		var local := (_hex.global_basis.inverse() * -direction.normalized()) if is_inside_tree() else -direction.normalized()
		_hits.push_front(Vector4(local.x, local.y, local.z, 0.001))
		if _hits.size() > 8: _hits.resize(8)
		_scale_speed -= 1.4  # the bubble gives a little, then springs back
		for r: Dictionary in _runes: r.kick = 0.35
	if is_inside_tree() and direction.length() > 0.01:
		var d := direction.normalized()
		SpellFX.hit(self, _mesh.global_position - d * RADIUS, -d, _spell)
	brace(direction, 1.0)
	_brace_hold = 0.18


## A warp wave travelling along `direction` is pushing on the shield this
## frame, with `strength` 0..1. Call every frame while it's in contact.
func brace(direction: Vector3, strength: float) -> void:
	direction.y = 0.0
	if direction.length() < 0.01 or not active:
		return
	if _brace < 0.05:
		_brace_dir = direction.normalized()
		_pulse = 1.0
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
			SpellFX.flash(self, _mesh.global_position, SpellFX.style(_spell).accent, 1.4 if heavy else 1.0)
	# The bubble's size on a spring.
	var target := 1.0 if active else 0.6
	_scale_speed += (target - _scale) * 140.0 * delta
	_scale_speed *= exp(-11.0 * delta)
	_scale += _scale_speed * delta
	_open = move_toward(_open, 1.0 if active else 0.0, delta * (2.6 if active else 2.2))
	_turn_runes(delta)
	# The skin climbs up from the ground over a third of a second, and falls away the same way.
	_reveal = move_toward(_reveal, 1.0 if active else 0.0, delta * (3.0 if active else 4.0))
	for i in range(_hits.size() - 1, -1, -1):
		var h := _hits[i]
		h.w += delta / HIT_LIFE
		if h.w >= 1.0: _hits.remove_at(i)
		else: _hits[i] = h
	_apply()


func _apply() -> void:
	_mesh.visible = false  # each shield is its own complete shader now (the skin); no second bubble
	_hex.visible = _reveal > 0.005 or _intensity > 0.01
	_hex_material.set_shader_parameter("reveal", _reveal)
	_hex_material.set_shader_parameter("pulse", _pulse)
	var packed: Array[Vector4] = []
	for h in _hits: packed.append(h)
	packed.resize(8)
	_hex_material.set_shader_parameter("hits", packed)
	_light.visible = _mesh.visible
	_material.set_shader_parameter("intensity", _intensity)
	_material.set_shader_parameter("pulse", _pulse)
	# Light crackles like the arcs on the surface.
	var crackle := 0.6 + 0.4 * sin(_time * 31.0) * sin(_time * 17.0)
	_light.light_energy = (0.8 + _pulse * 2.0) * crackle * _intensity
	_mesh.scale = Vector3.ONE * maxf(0.3, _scale + _pulse * 0.04)
	_hex.scale = _mesh.scale
	var local_dir := (_mesh.global_basis.inverse() * _brace_dir).normalized() if is_inside_tree() else _brace_dir
	_material.set_shader_parameter("brace", _brace * _intensity)
	_material.set_shader_parameter("brace_dir", local_dir)
	_wind.emitting = _brace > 0.12 and _intensity > 0.5
	var pm := _wind.process_material as ParticleProcessMaterial
	pm.direction = _brace_dir
	pm.emission_ring_axis = _brace_dir
	_wind.position = Vector3.UP * 0.95 - _brace_dir * 0.5


## Streaks of light whipping past the sides of the bubble while it braces.
func _make_wind() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_radius = RADIUS * 1.02
	pm.emission_ring_inner_radius = RADIUS * 0.8
	pm.emission_ring_height = 0.05
	pm.spread = 10.0
	pm.initial_velocity_min = 6.0
	pm.initial_velocity_max = 10.0
	pm.gravity = Vector3.ZERO
	pm.damping_min = 4.0
	pm.damping_max = 8.0
	pm.particle_flag_align_y = true
	pm.color = Color(0.85, 0.92, 1.0)
	pm.hue_variation_min = -0.2
	pm.hue_variation_max = 0.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	var shrink_tex := CurveTexture.new()
	shrink_tex.curve = shrink
	pm.scale_curve = shrink_tex
	var streak := BoxMesh.new()
	streak.size = Vector3(0.035, 0.45, 0.035)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/fire_voxel.gdshader")
	streak.material = mat
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = streak
	p.amount = 70
	p.lifetime = 0.3
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Three rings of runes round the bubble at different tilts.
func _build_runes() -> void:
	var tilts := [Vector3(1, 0, 0.3), Vector3(-0.4, 0, 1), Vector3(0.7, 0, -0.7)]
	var sizes := [1.18, 1.3, 1.43]
	for k in 3:
		var band := CylinderMesh.new()
		band.top_radius = RADIUS * sizes[k]
		band.bottom_radius = RADIUS * sizes[k]
		band.height = 0.13 - k * 0.02
		band.cap_top = false
		band.cap_bottom = false
		band.radial_segments = 96
		band.rings = 1
		var m := ShaderMaterial.new()
		m.shader = RUNE_RING
		m.set_shader_parameter("seed", float(k) * 3.7)
		m.set_shader_parameter("glyphs", 22.0 + k * 6.0)
		var pivot := Node3D.new()
		pivot.position.y = 0.95
		add_child(pivot)
		var spin := MeshInstance3D.new()
		spin.mesh = band
		spin.material_override = m
		spin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(spin)
		_runes.append({pivot = pivot, spin = spin, material = m, axis = (tilts[k] as Vector3).normalized(),
			tilt = 0.55 + k * 0.25, speed = [1.6, -1.2, 0.9][k], drift = [0.35, -0.5, 0.25][k], kick = 0.0, angle = randf() * TAU})
	if _spell != null:  # set before the rings existed: colour them now
		var spell := _spell
		_spell = null
		set_spell(spell)


## Rings fly in wide and fast when the shield rises, settle into a slow
## gyroscope, wobble when it is hit, and fly outward as they fade on release.
func _turn_runes(delta: float) -> void:
	var settle := ease(_open, 0.35)
	for r: Dictionary in _runes:
		r.kick = move_toward(float(r.kick), 0.0, delta * 1.5)
		var hurry := 1.0 + (1.0 - settle) * 6.0
		r.angle = float(r.angle) + float(r.speed) * hurry * delta
		r.axis = (r.axis as Vector3).rotated(Vector3.UP, float(r.drift) * delta)
		var wobble := sin(_time * 30.0) * float(r.kick)
		var pivot: Node3D = r.pivot
		pivot.basis = Basis(r.axis, float(r.tilt) + wobble)
		(r.spin as Node3D).basis = Basis(Vector3.UP, float(r.angle))
		var spread := 1.0 + (1.0 - settle) * (0.9 if active else 0.7)
		pivot.scale = Vector3.ONE * spread
		pivot.visible = _open > 0.01
		(r.material as ShaderMaterial).set_shader_parameter("intensity", settle * (1.0 + _pulse * 0.8))
