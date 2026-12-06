class_name DungeonPortalStyles
extends Node3D
## Voxel gates face +Z, centred on the travel target, with no collision.
## DungeonPortal owns travel and lifetime. This node only draws and animates.
## Pieces: {at, size, color, glow, move, a (phase), r (radius), h (height), s (speed)}
## Legacy hole dressing remains available to callers using its shape names.
enum { ARCH, POINTED, RECT, OVAL, DIAMOND, KEYHOLE, RIFT }
## The endgame gates are built this much larger than the rest.
const LARGE := ["oak_gate", "horn_gate", "crown_gate"]
const LARGE_SCALE := 1.3
const UPRIGHT := {
	sunken_court = "sun_gate",
	cinder_depths = "lava_gate",
	cinder_depths_encore = "root_gate",
	azure_grotto = "coral_gate",
	drowned_spire = "bell_gate",
	theory_of_everything = "cube_gate",
	saltbone_wreck = "rib_gate",
	jade_ziggurat = "jade_gate",
	afterlife = "veil_gate",
	rimewake_barrow = "ice_gate",
	glass_labyrinth = "glass_gate",
	unlit_cathedral = "rose_gate",
	starless_sepulchre = "monolith_gate",
	reliquary = "oak_gate",
	hollow_heart = "horn_gate",
	moonhollow = "moon_gate",
	thornhall = "wicker_gate",
	sundered_throne = "slate_gate",
	lion_temple = "lion_gate",
	lost_vaults = "void_gate",
	hollow_castle = "crown_gate",
}

var style: Dictionary
var _pieces: Array[Dictionary] = []
var _solid: MultiMeshInstance3D
var _lit: MultiMeshInstance3D
var _light: OmniLight3D
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _upright := false
var _solid_index: Array[int] = []
var _lit_index: Array[int] = []
var _open := {}
var _swirl_mat: ShaderMaterial


func _init(p_style: Dictionary) -> void:
	style = p_style
	_rng.seed = int(style.get("seed", 1)) + 501


func _ready() -> void:
	var r := float(style.radius)
	_upright = str(style.get("shape", "")) in UPRIGHT.values()
	match str(style.get("shape", "")):
		"sun_gate": _upright_sunken_court()
		"lava_gate": _upright_cinder_depths()
		"root_gate": _upright_cinder_depths_encore()
		"coral_gate": _upright_azure_grotto()
		"bell_gate": _upright_drowned_spire()
		"cube_gate": _upright_theory_of_everything()
		"rib_gate": _upright_saltbone_wreck()
		"jade_gate": _upright_jade_ziggurat()
		"veil_gate": _upright_afterlife()
		"ice_gate": _upright_rimewake_barrow()
		"glass_gate": _upright_glass_labyrinth()
		"rose_gate": _upright_unlit_cathedral()
		"monolith_gate": _upright_starless_sepulchre()
		"oak_gate": _upright_reliquary()
		"horn_gate": _upright_hollow_heart()
		"moon_gate": _upright_moonhollow()
		"wicker_gate": _upright_thornhall()
		"slate_gate": _upright_sundered_throne()
		"lion_gate": _upright_lion_temple()
		"void_gate": _upright_lost_vaults()
		"crown_gate": _upright_hollow_castle()
		"fairy_ring": _fairy_ring(r)
		"whirlpool": _whirlpool(r)
		"serpent_arch": _serpent_arch(r)
		"soul_lanterns": _soul_lanterns(r)
		"barrow_stones": _barrow_stones(r)
		"prism_shards": _prism_shards(r)
		"cathedral_window": _cathedral_window(r)
		"kintsugi_rift": _kintsugi_rift(r)
		"cellar_door": _cellar_door(r)
		"heart_gate": _heart_gate(r)
	_solid = _batch(false)
	_lit = _batch(true)
	for i in _pieces.size():
		if _pieces[i].glow: _lit_index.append(i)
		else: _solid_index.append(i)
	_solid.multimesh.instance_count = _solid_index.size()
	_lit.multimesh.instance_count = _lit_index.size()
	for k in _solid_index.size(): _solid.multimesh.set_instance_color(k, _linear(_pieces[_solid_index[k]].color))
	for k in _lit_index.size(): _lit.multimesh.set_instance_color(k, _pieces[_lit_index[k]].color)
	_light = OmniLight3D.new()
	_light.light_color = style.get("glow", Color.WHITE)
	_light.omni_range = (4.0 if _upright else r * 4.0)
	if str(style.get("shape", "")) in LARGE:
		scale = Vector3.ONE * LARGE_SCALE
		_light.omni_range = 6.0
	_light.position.y = 1.2
	_light.shadow_enabled = false
	add_child(_light)
	update(0.0, 0.0, 0.0)


func _batch(glow: bool) -> MultiMeshInstance3D:
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.use_colors = true
	batch.multimesh.mesh = BoxMesh.new()
	if glow:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.emission_enabled = true
		m.emission = Color.WHITE
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission_energy_multiplier = 0.35
		m.vertex_color_is_srgb = _upright
		batch.material_override = m
	else:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/dungeon_voxel.gdshader")
		batch.material_override = m
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
	return batch


## Called by the portal: opening and growth run 0..1; fade dims exits and expiry.
func update(delta: float, opening: float, growth: float, fade := 1.0) -> void:
	_t += delta
	_light.light_energy = 1.6 * growth * fade * (0.85 + 0.15 * sin(_t * 2.3))
	var brightness := fade * opening if _upright else 1.0
	if _swirl_mat:
		_swirl_mat.set_shader_parameter("opening", opening)
		_swirl_mat.set_shader_parameter("fade", fade)
	for k in _solid_index.size():
		var piece := _pieces[_solid_index[k]]
		_solid.multimesh.set_instance_transform(k, _transform(piece, opening, growth))
		_solid.multimesh.set_instance_color(k, _linear(piece.color.darkened(1.0 - brightness)))
	for k in _lit_index.size():
		var piece := _pieces[_lit_index[k]]
		_lit.multimesh.set_instance_transform(k, _transform(piece, opening, growth))
		var pulse := 1.0
		if piece.get("move", "") == "pulse":
			pulse = 0.78 + 0.22 * (0.5 + 0.5 * sin(_t * float(piece.get("s", 1.0)) + float(piece.get("a", 0.0))))
		var color: Color = piece.color
		if piece.get("membrane", false):
			color = color.lerp(piece.tint, 0.3 + 0.25 * sin(_t * 1.6 + float(piece.a)))
		_lit.multimesh.set_instance_color(k, color.darkened(1.0 - brightness * pulse))


## Gate colours are written as sRGB hex; the voxel shader reads instance colours as linear.
func _linear(c: Color) -> Color:
	return c.srgb_to_linear() if _upright else c


func _transform(p: Dictionary, opening: float, growth: float) -> Transform3D:
	var at: Vector3 = p.at
	var size: Vector3 = p.size
	var basis := Basis.IDENTITY
	var phase: float = p.get("a", 0.0)
	var speed: float = p.get("s", 1.0)
	if p.has("rot"): basis = p.rot
	match str(p.get("move", "")):
		"turn":
			var q := Basis(Vector3.UP, _t * speed + phase)
			at = p.pivot + q * Vector3(p.local)
			basis = q * basis
		"swing":
			var q := Basis(Vector3.FORWARD, sin(_t * speed + phase) * float(p.get("h", 0.15)))
			at = p.pivot + q * Vector3(p.local)
			basis = q
		"orbit":
			var a := phase + _t * speed
			var r: float = p.get("r", 1.0) * lerpf(0.6, 1.0, opening)
			at = Vector3(cos(a) * r, at.y + sin(_t * 1.3 + phase) * 0.12, sin(a) * r)
			basis = Basis(Vector3.UP, -a) * basis
		"bob":
			at.y += sin(_t * speed + phase) * float(p.get("h", 0.15))
			if not _upright: basis = Basis(Vector3.UP, _t * 0.4 + phase)
		"spin":
			if _upright: basis = Basis(Vector3.FORWARD, _t * speed + phase) * basis
			else: basis = Basis(Vector3.UP, _t * speed + phase) * Basis(Vector3.RIGHT, 0.4)
			at.y += sin(_t * 0.9 + phase) * 0.1
		"rise":
			var k := fposmod(_t * speed + phase, 1.0)
			at = Vector3(at.x * (1.0 - k * 0.3), lerpf(0.1, float(p.get("h", 3.0)), k), at.z * (1.0 - k * 0.3))
			size *= sin(k * PI)
			if _upright:
				at.x = p.at.x + sin(_t * 1.7 + phase * TAU) * 0.07
				at.z = p.at.z
		"pulse":
			var breath := 0.85 + 0.25 * (0.5 + 0.5 * sin(_t * speed + phase))
			# Membrane tiles keep their coverage while their depth and colour ripple.
			if p.get("membrane", false):
				at.z += sin(_t * speed + phase) * 0.055
				size.z *= breath
			else: size *= breath
	if _upright:
		# Full-width frame rises out of the floor and sinks back into it.
		at.y *= growth
	return Transform3D(basis * Basis.from_scale(size * maxf(0.001, growth)), at if _upright else at * Vector3(1, growth, 1))


func _add(at: Vector3, size: Vector3, color: Color, glow := false, extra := {}) -> void:
	var p := {at = at, size = size, color = color, glow = glow}
	p.merge(extra, true)
	_pieces.append(p)


func _rim(r: float) -> Vector3:
	var a := _rng.randf() * TAU
	return Vector3(cos(a) * r, 0, sin(a) * r / 1.08)


# --- The dungeon doors ---------------------------------------------------------------

func _fairy_ring(r: float) -> void:
	for k in 11:
		var a := TAU * k / 11.0 + _rng.randf_range(-0.1, 0.1)
		var base := Vector3(cos(a), 0, sin(a)) * (r + 0.45 + _rng.randf() * 0.3)
		var h := _rng.randf_range(0.35, 0.8)
		_add(base + Vector3.UP * h * 0.5, Vector3(0.12, h, 0.12), Color("d8cdb0"))
		var cap := _rng.randf_range(0.32, 0.5)
		_add(base + Vector3.UP * (h + 0.05), Vector3(cap, 0.14, cap), Color("c47a2c"))
		_add(base + Vector3.UP * (h - 0.04), Vector3(cap * 0.85, 0.03, cap * 0.85), Color("6fe8d6"), true, {move = "pulse", s = 1.5, a = k})
	for k in 24:
		_add(_rim(r * 0.7), Vector3.ONE * 0.06, Color("ffc04a"), true, {move = "rise", h = 2.6, s = 0.25, a = k / 24.0})


func _whirlpool(r: float) -> void:
	for k in 9:
		var color: Color = [Color("5a4330"), Color("6a4a30"), Color("4c3828")][k % 3]
		_add(Vector3(0, 0.12, 0), Vector3(0.5, 0.1, 0.18) if k % 3 else Vector3(0.3, 0.32, 0.3), color, false,
			{move = "orbit", r = r * _rng.randf_range(0.45, 0.9), s = 0.6 + k * 0.05, a = TAU * k / 9.0})
	for k in 16:
		_add(Vector3(0, 0.06, 0), Vector3(0.14, 0.04, 0.14), Color("a8f0e8"), true, {move = "orbit", r = r * _rng.randf_range(0.3, 0.95),
			s = 1.2 + _rng.randf(), a = _rng.randf() * TAU})
	# A broken mast leaning out of the water, and a lantern on a post.
	for y in 10:
		_add(Vector3(r + 0.3 - y * 0.06, 0.15 + y * 0.2, 0.4), Vector3(0.18, 0.2, 0.18), Color("4a3424"))
	_add(Vector3(-r - 0.5, 0.9, 0), Vector3(0.1, 1.8, 0.1), Color("4a3424"))
	_add(Vector3(-r - 0.3, 1.75, 0), Vector3(0.22, 0.3, 0.22), Color("ffb860"), true, {move = "pulse", s = 6.0})


func _serpent_arch(r: float) -> void:
	var jade := Color("4a9a74")
	for side in [-1.0, 1.0]:
		for y in 8:
			_add(Vector3(side * (r + 0.4), y * 0.3 + 0.15, 0), Vector3(0.45, 0.3, 0.45), jade.darkened(0.1 * (y % 2)))
	for i in 17:
		var a := i / 16.0 * PI
		_add(Vector3(cos(a) * (r + 0.4), 2.4 + sin(a) * 1.0, 0), Vector3(0.36, 0.36, 0.4), jade.lightened(0.08 * (i % 2)))
		if i % 4 == 2:
			_add(Vector3(cos(a) * (r + 0.4), 2.62 + sin(a) * 1.0, 0), Vector3(0.12, 0.2, 0.12), Color("ffd060"), true, {move = "pulse", s = 2.0, a = i})
	_add(Vector3(0, 3.55, -0.25), Vector3(0.5, 0.4, 0.55), jade)  # the serpent's head at the crown
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 0.15, 3.65, -0.5), Vector3.ONE * 0.09, Color("ffd060"), true)
	for k in 5:
		_add(Vector3(_rng.randf_range(-r, r), 1.0 + k * 0.3, _rng.randf_range(-0.5, 0.5)), Vector3(0.25, 0.25, 0.04), Color("ffd060"), true,
			{move = "bob", h = 0.25, s = 1.2, a = k})


func _soul_lanterns(r: float) -> void:
	var colors := [Color("5ff0ff"), Color("e070ff"), Color("ffd27a")]
	for k in 7:
		var height := 1.4 + (k % 3) * 0.45
		_add(Vector3(0, height, 0), Vector3(0.22, 0.28, 0.22), colors[k % 3], true,
			{move = "orbit", r = r + 0.2 + (k % 2) * 0.5, s = 0.35 if k % 2 else -0.28, a = TAU * k / 7.0})
		_add(Vector3(0, height + 0.2, 0), Vector3(0.28, 0.05, 0.28), Color("2c2a44"), false,
			{move = "orbit", r = r + 0.2 + (k % 2) * 0.5, s = 0.35 if k % 2 else -0.28, a = TAU * k / 7.0})
	for k in 30:
		_add(_rim(r * 0.6), Vector3(0.07, 0.12, 0.07), colors[k % 3], true, {move = "rise", h = 3.4, s = 0.2, a = k / 30.0})
	# Glowing fronds round the rim.
	for k in 14:
		var a := TAU * k / 14.0
		var base := Vector3(cos(a), 0, sin(a) / 1.08) * (r + 0.3)
		for i in 4:
			_add(base + Vector3(cos(a), 0, sin(a)) * i * 0.12 + Vector3.UP * (0.1 + i * 0.12), Vector3(0.08, 0.08, 0.08),
				Color("1f3a44"), false)
		_add(base + Vector3(cos(a), 0, sin(a)) * 0.55 + Vector3.UP * 0.55, Vector3.ONE * 0.09, colors[k % 3], true, {move = "pulse", s = 1.0, a = k})


func _barrow_stones(r: float) -> void:
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		var base := Vector3(cos(a), 0, sin(a)) * (r + 0.7)
		var h := _rng.randi_range(6, 9)
		for y in h:
			_add(base + Vector3.UP * (y * 0.22 + 0.11), Vector3(0.45, 0.22, 0.3), Color("4a5262").lightened(0.05 * (y % 2)))
		_add(base + Vector3.UP * (h * 0.22 + 0.04), Vector3(0.48, 0.06, 0.33), Color("e8f0f8"))
		for y in [2, 4]:
			_add(base - Vector3(cos(a), 0, sin(a)) * 0.16 + Vector3.UP * (y * 0.22 + 0.11), Vector3(0.12, 0.14, 0.04), Color("6ad0ff"), true,
				{move = "pulse", s = 1.4, a = k + y})
	for k in 20:
		_add(_rim(r * 0.8), Vector3.ONE * 0.05, Color("e8f8ff"), true, {move = "rise", h = 2.0, s = 0.18, a = k / 20.0})


func _prism_shards(r: float) -> void:
	var rainbow := [Color("ff8af0"), Color("7af0ff"), Color("fff07a"), Color("8aff9a"), Color("ffb07a"), Color("8a9aff")]
	for k in 9:
		var color: Color = rainbow[k % rainbow.size()]
		_add(Vector3(0, 1.0 + (k % 3) * 0.6, 0), Vector3(0.18, 0.55, 0.08), color, true,
			{move = "orbit", r = r + 0.3, s = 0.4 if k % 2 else -0.3, a = TAU * k / 9.0})
	for y in 14:
		_add(Vector3(0, 0.3 + y * 0.3, 0), Vector3(0.12, 0.3, 0.12), Color("fff6d8"), true, {move = "pulse", s = 3.0, a = y * 0.4})
	for k in 6:
		_add(Vector3(0, 2.2, 0), Vector3(0.3, 0.3, 0.3), rainbow[k], true, {move = "spin", s = 0.8, a = k})


func _cathedral_window(r: float) -> void:
	var stone := Color("2e2c36")
	var glass := [Color("e04a8a"), Color("8a4ae0"), Color("4a6ae0"), Color("f0c04a")]
	var back := -r - 0.4
	for side in [-1.0, 1.0]:
		for y in 12:
			_add(Vector3(side * 1.5, y * 0.3 + 0.15, back), Vector3(0.4, 0.3, 0.4), stone)
	for i in 13:
		var a := i / 12.0 * PI
		_add(Vector3(cos(a) * 1.5, 3.6 + sin(a) * 1.3, back), Vector3(0.36, 0.36, 0.4), stone)
	# The rose window: rings of colored panes round a gold heart.
	for ring in 3:
		var count := 6 + ring * 6
		for k in count:
			var a := TAU * k / count
			var rr := 0.25 + ring * 0.3
			_add(Vector3(cos(a) * rr, 3.4 + sin(a) * rr, back + 0.05), Vector3(0.22, 0.22, 0.05), glass[(k + ring) % 4], true,
				{move = "pulse", s = 0.7, a = k * 0.5 + ring})
	_add(Vector3(0, 3.4, back + 0.06), Vector3(0.2, 0.2, 0.05), Color("fff0b0"), true)
	for k in 14:
		var a := TAU * k / 14.0
		var base := Vector3(cos(a), 0, sin(a) / 1.08) * (r + 0.35)
		var h := _rng.randi_range(2, 6)
		_add(base + Vector3.UP * h * 0.04, Vector3(0.08, h * 0.08, 0.08), Color("ece6d8"))
		_add(base + Vector3.UP * (h * 0.08 + 0.06), Vector3(0.05, 0.1, 0.05), Color("ffcf8a"), true, {move = "pulse", s = 9.0, a = k})


func _kintsugi_rift(r: float) -> void:
	var gold := Color("ffc24a")
	for k in 9:
		var a := TAU * k / 9.0 + _rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var at := dir * r
		for i in _rng.randi_range(6, 12):
			at += dir.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * 0.2
			_add(at + Vector3.UP * 0.03, Vector3(0.1, 0.03, 0.1), gold, true, {move = "pulse", s = 1.0, a = k + i * 0.3})
	for k in 8:
		_add(Vector3(0, 0.8 + (k % 3) * 0.5, 0), Vector3(0.3, 0.42, 0.1), Color("18161e"), false,
			{move = "orbit", r = r + 0.6, s = 0.18 if k % 2 else -0.14, a = TAU * k / 8.0})
		_add(Vector3(0, 0.8 + (k % 3) * 0.5 + 0.22, 0), Vector3(0.32, 0.04, 0.12), gold, true,
			{move = "orbit", r = r + 0.6, s = 0.18 if k % 2 else -0.14, a = TAU * k / 8.0})
	# A broken halo turning above.
	for k in 14:
		if k in [3, 4, 10]: continue
		_add(Vector3(0, 3.2, 0), Vector3(0.22, 0.16, 0.22), gold, true, {move = "orbit", r = 1.3, s = 0.25, a = TAU * k / 14.0})
	for k in 26:
		_add(_rim(r * 0.9), Vector3.ONE * 0.05, Color("ffffff"), true, {move = "rise", h = 4.0, s = 0.12, a = k / 26.0})


func _cellar_door(r: float) -> void:
	# Morgrave's cellar: an iron-bound oak frame, with the leaves ajar.
	var oak := Color("493024")
	var iron := Color("555665")
	var stone := Color("777281")
	var wine := Color("240c18")
	var back := -r - 0.25
	for side in [-1.0, 1.0]:
		_add(Vector3(side * r * 0.84, r * 0.08, back), Vector3(0.36, 0.16, 0.42) * r, stone)
		for y in 7:
			_add(Vector3(side * r * 0.84, r * (0.25 + y * 0.21), back), Vector3(0.22, 0.22, 0.26) * r, oak.lightened(0.035 * (y % 2)))
			if y in [1, 5]:
				_add(Vector3(side * r * 0.84, r * (0.25 + y * 0.21), back + r * 0.145), Vector3(0.25, 0.11, 0.04) * r, iron)
				for dx in [-0.075, 0.075]:
					_add(Vector3((side * 0.84 + dx) * r, r * (0.25 + y * 0.21), back + r * 0.175), Vector3.ONE * r * 0.035, iron.lightened(0.3))
		# Stepped depth makes the two three-plank doors read as open leaves.
		for k in 3:
			_add(Vector3(side * r * (0.57 + k * 0.07), r * 0.85, back + r * (0.18 + k * 0.13)), Vector3(0.09, 1.4, 0.17) * r, oak.darkened(0.1 * (k % 2)))
		for y in [0.48, 1.25]:
			_add(Vector3(side * r * 0.65, r * y, back + r * 0.34), Vector3(0.25, 0.065, 0.39) * r, iron)
		_add(Vector3(side * r * 0.56, r * 0.88, back + r * 0.28), Vector3(0.045, 0.12, 0.04) * r, iron.lightened(0.25))
	for y in 3:
		_add(Vector3(0, r * (1.62 + y * 0.085), back), Vector3(1.94, 0.09, 0.3) * r, oak.lightened(0.05 * y))
	for side in [-1.0, 1.0]:
		_add(Vector3(side * r * 0.84, r * 1.71, back + r * 0.17), Vector3(0.12, 0.29, 0.045) * r, iron)
	# Raised outer treads descend to the dark inner shelf, above the hole shader.
	for k in 5:
		var at := Vector3(0, r * (0.28 - k * 0.05), r * (0.75 - k * 0.28))
		_add(at, Vector3(0.96 - k * 0.08, 0.07, 0.29) * r, stone.darkened(k * 0.11))
		_add(at + Vector3(0, 0.038, 0.12) * r, Vector3(0.96 - k * 0.08, 0.025, 0.035) * r, stone.lightened(0.12).darkened(k * 0.11))
	# A hanging cage lantern: the frame stays still while its candle breathes.
	var lamp := Vector3(-r * 0.48, r * 1.25, back + r * 0.48)
	_add(Vector3(lamp.x, r * 1.64, back + r * 0.24), Vector3(0.055, 0.06, 0.55) * r, iron)
	for k in 4:
		_add(lamp + Vector3(0, 0.3 - k * 0.055, 0) * r, Vector3(0.035, 0.065, 0.035) * r, iron)
	for y in [-0.16, 0.14]:
		_add(lamp + Vector3.UP * r * y, Vector3(0.27, 0.045, 0.24) * r, iron)
	for x in [-0.105, 0.105]:
		for z in [-0.09, 0.09]:
			_add(lamp + Vector3(x, -0.01, z) * r, Vector3(0.025, 0.28, 0.025) * r, iron)
	_add(lamp + Vector3(0, -0.1, 0) * r, Vector3(0.075, 0.08, 0.075) * r, Color("dfc693"))
	_add(lamp + Vector3(0, 0.005, 0) * r, Vector3(0.075, 0.15, 0.075) * r, Color("ffb64d"), true, {move = "pulse", s = 6.5})
	_add(lamp + Vector3(0.015, 0.075, 0) * r, Vector3(0.035, 0.09, 0.035) * r, Color("fff0b9"), true, {move = "pulse", s = 9.0, a = 1.1})
	# Squat casks with bowed staves, square hoops, lids and taps.
	for side in [-1.0, 1.0]:
		var cask := Vector3(side * r * 1.27, 0, -r * 0.2)
		for y in 5:
			var width := 0.43 + sin(y / 4.0 * PI) * 0.12
			_add(cask + Vector3.UP * r * (0.08 + y * 0.12), Vector3(width, 0.13, width) * r, oak.lightened(0.06 * (y % 2)))
		for x in [-0.16, 0.0, 0.16]:
			_add(cask + Vector3(x, 0.32, 0.275) * r, Vector3(0.027, 0.42, 0.025) * r, oak.lightened(0.22))
		for y in [0.16, 0.48]:
			_add(cask + Vector3.UP * r * y, Vector3(0.55, 0.055, 0.55) * r, iron)
		_add(cask + Vector3(0, 0.62, 0) * r, Vector3(0.41, 0.035, 0.41) * r, oak.lightened(0.12))
		_add(cask + Vector3(0, 0.22, 0.31) * r, Vector3(0.075, 0.07, 0.12) * r, iron)
	# An iron crown suspended from a short oak mount over the lintel.
	_add(Vector3(0, r * 1.99, back), Vector3(0.09, 0.43, 0.16) * r, oak)
	for k in 2:
		_add(Vector3(0, r * (2.14 - k * 0.065), back + r * 0.15), Vector3(0.035, 0.075, 0.035) * r, iron)
	_add(Vector3(0, r * 1.91, back + r * 0.22), Vector3(0.62, 0.09, 0.065) * r, iron.lightened(0.22))
	for side in [-1.0, 1.0]:
		_add(Vector3(side * r * 0.29, r * 1.91, back + r * 0.14), Vector3(0.06, 0.09, 0.17) * r, iron)
	for k in 5:
		var h := 0.13 + 0.04 * (k % 2) + (0.07 if k == 2 else 0.0)
		_add(Vector3(r * (k - 2) * 0.13, r * (1.94 + h * 0.5), back + r * 0.22), Vector3(0.065, h, 0.065) * r, iron.lightened(0.22))
	# Almost black wine crosses the lip in narrow, faintly glowing red seams.
	for k in 6:
		var a := 0.2 + k * TAU / 6.0
		for j in 4:
			var dist := r * (0.8 + j * 0.14)
			var at := Vector3(cos(a) * dist, r * (0.19 - j * 0.025), sin(a) * dist / 1.08)
			_add(at, Vector3(0.17, 0.025, 0.17) * r, wine, false, {move = "pulse", s = 0.8, a = k + j * 0.35})
			_add(at + Vector3.UP * r * 0.016, Vector3(0.08, 0.012, 0.08) * r, Color("661727"), true, {move = "pulse", s = 0.8, a = k + j * 0.35})
	for k in 18:
		_add(_rim(r * 0.8), Vector3(0.025, 0.055, 0.025) * r, Color("ba304c"), true, {move = "rise", h = r * 1.35, s = 0.09, a = k / 18.0})


func _heart_gate(r: float) -> void:
	# Veyl's threshold: a pointed navy arch, the offered hand, and horn fires.
	var navy := Color("202a46")
	var gold := Color("d9a94d")
	var back := -r - 0.25
	for side in [-1.0, 1.0]:
		_add(Vector3(side * r * 0.8, r * 0.08, back), Vector3(0.45, 0.16, 0.48) * r, navy.lightened(0.06))
		for y in 7:
			var at := Vector3(side * r * 0.8, r * (0.24 + y * 0.17), back)
			_add(at, Vector3(0.25 + 0.025 * (y % 2), 0.18, 0.3) * r, navy.lightened(0.025 * (y % 3)))
			_add(at + Vector3(-side * 0.09, 0, 0.16) * r, Vector3(0.045, 0.18, 0.035) * r, gold)
		for y in 3:
			_add(Vector3(side * r * 1.02, r * (0.18 + y * 0.32), back), Vector3(0.22, 0.34, 0.38) * r, navy)
		for k in 3:
			_add(Vector3(side * r * 1.02, r * (1.03 + k * 0.13), back), Vector3(0.2 - k * 0.055, 0.17, 0.23 - k * 0.05) * r, navy.lightened(0.035))
		# Two stepped ogives meet at a single keystone, with gold on the intrados.
		for k in 7:
			var t := k / 6.0
			var at := Vector3(side * r * 0.8 * (1.0 - t), r * (1.33 + 0.72 * t + 0.1 * sin(t * PI)), back)
			_add(at, Vector3(0.25, 0.24, 0.3) * r, navy.lightened(0.03 * (k % 2)))
			_add(at + Vector3(-side * 0.085, -0.065, 0.16) * r, Vector3(0.09, 0.18, 0.035) * r, gold)
			if k in [1, 3, 5]:
				_add(at + Vector3(side * 0.14, 0.11, 0) * r, Vector3(0.095, 0.24, 0.24) * r, navy)
		# The horns bow out, then curl inward toward their crimson flame tips.
		for k in 9:
			var t := k / 8.0
			var width := lerpf(0.16, 0.065, t)
			_add(Vector3(side * r * (0.43 + 0.17 * sin(t * PI) - 0.04 * t), r * (1.86 + 0.42 * t), back), Vector3(width, 0.11, width) * r, gold.lightened(t * 0.16))
		for k in 3:
			_add(Vector3(side * r * (0.39 - k * 0.035), r * (2.3 + k * 0.075), back), Vector3(0.12 - k * 0.035, 0.15 - k * 0.02, 0.11 - k * 0.025) * r,
				Color("e3294c"), true, {move = "pulse", s = 3.7, a = side + k * 0.65})
		_add(Vector3(side * r * 0.39, r * 2.31, back + r * 0.06), Vector3(0.045, 0.095, 0.025) * r, Color("ff9b83"), true, {move = "pulse", s = 5.0, a = side})
	# The open palm is solid gold on a dark seal, above the blue-white light.
	var seal := Vector3(0, r * 1.94, back + r * 0.2)
	_add(seal, Vector3(0.46, 0.57, 0.12) * r, navy.darkened(0.3))
	_add(seal + Vector3(0, -0.19, 0.085) * r, Vector3(0.1, 0.13, 0.035) * r, gold)
	_add(seal + Vector3(0, -0.075, 0.085) * r, Vector3(0.25, 0.17, 0.035) * r, gold.lightened(0.2))
	for k in 4:
		var h := 0.16 + (0.075 if k in [1, 2] else 0.0)
		_add(seal + Vector3(-0.105 + k * 0.07, 0.01 + h * 0.5, 0.085) * r, Vector3(0.03, h, 0.035) * r, gold.lightened(0.2))
	for k in 2:
		_add(seal + Vector3(-0.13 - k * 0.035, -0.07 + k * 0.055, 0.085) * r, Vector3(0.07, 0.065, 0.035) * r, gold.lightened(0.2))
	# A continuous blue sheet anchors the breathing white columns to the hole.
	for k in 9:
		var x := (k - 4) * 0.13
		var h := 1.68 - absf(x) * 0.95
		var at := Vector3(x * r, r * (0.045 + h * 0.5), back + r * 0.02)
		_add(at, Vector3(0.135, h, 0.035) * r, Color("78bade"), true)
		_add(at + Vector3(0, -0.025, 0.025) * r, Vector3(0.095, h * 0.94, 0.025) * r, Color("e9faff"), true, {move = "pulse", s = 1.3, a = k * 0.14})
	_add(Vector3(0, r * 0.09, back + r * 0.04), Vector3(1.22, 0.1, 0.15) * r, Color("e9faff"), true, {move = "pulse", s = 1.3})
	for k in 3:
		_add(Vector3(0, r * (0.075 - k * 0.015), back + r * (0.17 + k * 0.15)), Vector3(1.15 - k * 0.15, 0.035, 0.17) * r,
			Color("bceaff"), true, {move = "pulse", s = 1.3, a = k * 0.25})
	for k in 24:
		_add(_rim(r * 0.7), Vector3(0.035, 0.13, 0.035) * r, Color("d4f4ff"), true, {move = "rise", h = r * 1.8, s = 0.16, a = k / 24.0})
	for k in 12:
		_add(Vector3(0, r * (0.3 + (k % 3) * 0.2), 0), Vector3(0.11, 0.21, 0.09) * r, navy.lightened(0.05 * (k % 3)), false,
			{move = "orbit", r = r * (1.08 + (k % 2) * 0.15), s = 0.1 if k % 2 else -0.08, a = TAU * k / 12.0})


# --- Upright gates: fixed metre dimensions, independent of the old hole radius. ---

func _gate_arch(color: Color, pointed := false) -> void:
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.34, 0.12, 0), Vector3(0.62, 0.24, 0.68), color.lightened(0.08))
		for y in 7:
			_add(Vector3(side * 1.34, 0.39 + y * 0.26, 0), Vector3(0.44, 0.27, 0.5), color.lightened(0.045 * (y % 2)))
		for k in 7:
			var t := k / 6.0
			var xx := 1.34 * (1.0 - t) if pointed else cos(t * PI * 0.5) * 1.34
			var yy := 2.1 + 1.0 * t if pointed else 2.1 + sin(t * PI * 0.5) * 1.0
			_add(Vector3(side * xx, yy, 0), Vector3(0.36, 0.30, 0.5), color.lightened(0.05 * (k % 2)))


func _gate_lantern(at: Vector3, color: Color, metal: Color) -> void:
	_add(at + Vector3(0, 0.27, 0), Vector3(0.035, 0.3, 0.035), metal)
	for y in [-0.18, 0.18]:
		_add(at + Vector3.UP * y, Vector3(0.30, 0.055, 0.26), metal)
	for side in [-1.0, 1.0]:
		_add(at + Vector3(side * 0.12, 0, 0.10), Vector3(0.025, 0.33, 0.025), metal)
	_add(at, Vector3(0.18, 0.26, 0.16), color, true, {move = "pulse", s = 4.3, a = at.x})


func _upright_reliquary() -> void:
	var oak := Color("493024")
	var iron := Color("555665")
	_opening(RECT, Vector2(2.36, 2.66), [Color("2a0610"), Color("a8203c"), Color("ffb64d"), Color("ffe0a0")], {px = 0.07, arms = 3.0})
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.36, 1.36, 0), Vector3(0.36, 2.72, 0.48), oak)
		_add(Vector3(side * 1.36, 0.13, 0), Vector3(0.60, 0.26, 0.68), Color("777281"))
		# Open oak leaves fold outward in depth, leaving the entire opening clear.
		for k in 4:
			_add(Vector3(side * (1.56 + k * 0.075), 1.34, 0.20 + k * 0.17), Vector3(0.11, 2.40, 0.19), oak.lightened(0.045 * (k % 2)))
		for y in [0.64, 1.98]:
			_add(Vector3(side * 1.36, y, 0.27), Vector3(0.40, 0.14, 0.065), iron)
			_add(Vector3(side * 1.68, y, 0.46), Vector3(0.38, 0.10, 0.64), iron)
			for dx in [-0.12, 0.12]:
				_add(Vector3(side * 1.36 + dx, y, 0.32), Vector3.ONE * 0.045, iron.lightened(0.4))
		_add(Vector3(side * 1.53, 1.36, 0.39), Vector3(0.06, 0.20, 0.06), iron.lightened(0.25))
	for k in 3:
		_add(Vector3(0, 2.72 + k * 0.11, 0), Vector3(3.14 - k * 0.10, 0.12, 0.50), oak.lightened(k * 0.06))
	_add(Vector3(0, 3.08, 0.08), Vector3(0.66, 0.09, 0.16), iron)
	for k in 5:
		_add(Vector3((k - 2) * 0.13, 3.20, 0.08), Vector3(0.07, 0.22 + 0.06 * (k % 2), 0.10), iron.lightened(0.2))
	_gate_lantern(Vector3(-1.28, 2.24, 0.58), Color("ffb64d"), iron)
	# Wine trickles down the jamb and across a few low threshold seams.
	for side in [-1.0, 1.0]:
		for k in 6:
			_add(Vector3(side * (1.25 - k * 0.12), 0.035, 0.20 + k * 0.14), Vector3(0.19, 0.025, 0.18), Color("661727"), true,
				{move = "pulse", s = 0.8, a = k * 0.35})
		for k in 4:
			_add(Vector3(side * 1.26, 0.15 + k * 0.24, 0.26), Vector3(0.07, 0.26, 0.03), Color("661727"), true, {move = "pulse", s = 0.8, a = k})


func _upright_hollow_heart() -> void:
	var navy := Color("202a46")
	var gold := Color("d9a94d")
	_opening(POINTED, Vector2(2.1, 2.7), [Color("0a1430"), Color("5a9ad0"), Color("e9faff"), Color("ffd060")],
		{shoulder = 0.62, curve = 1.3, px = 0.07, arms = 4.0, twist = 2.6})
	var c := 0.14
	_frame(0.36, 0.5, [navy, navy.lightened(0.06), navy.darkened(0.1)], {mode = "courses", cell = c,
		paint = func(x: float, y: float, col: Color) -> Color:
			return gold if _inside(x + c, y) or _inside(x - c, y) or _inside(x, y + c) or _inside(x, y - c) else col})
	for side: float in [-1.0, 1.0]:
		# Buttresses against the frame, stepping in as they rise.
		for k in 4:
			_add(Vector3(side * (1.5 - k * 0.04), 0.3 + k * 0.5, 0), Vector3(0.34 - k * 0.04, 0.5, 0.62 - k * 0.06), navy.lightened(0.03 * (k % 2)))
		_add(Vector3(side * 1.38, 2.11, 0), Vector3(0.24, 0.1, 0.42), gold)
		# A horn grows out of each shoulder of the arch and burns at the tip.
		for k in 10:
			var t := k / 9.0
			var w := lerpf(0.22, 0.08, t)
			_add(Vector3(side * (0.42 + 0.5 * sin(t * PI * 0.65)), 2.82 + t * 0.95, 0), Vector3(w, 0.16, w), gold.lightened(t * 0.15))
		for k in 3:
			_add(Vector3(side * (0.42 + 0.5 * sin(PI * 0.65)) , 3.86 + k * 0.1, 0), Vector3(0.12 - k * 0.03, 0.14, 0.12 - k * 0.03), Color("e3294c"), true,
				{move = "pulse", s = 3.7, a = side + k * 0.65})
	# The offered palm, picked out in gold at the peak.
	var seal := Vector3(0, 3.02, 0.2)
	_add(seal, Vector3(0.44, 0.5, 0.16), navy.darkened(0.3))
	_add(seal + Vector3(0, -0.1, 0.09), Vector3(0.24, 0.18, 0.035), gold.lightened(0.2))
	for k in 4:
		var h := 0.14 + (0.06 if k in [1, 2] else 0.0)
		_add(seal + Vector3(-0.1 + k * 0.066, 0.02 + h * 0.5, 0.09), Vector3(0.032, h, 0.035), gold.lightened(0.2))
	_add(seal + Vector3(-0.15, -0.06, 0.09), Vector3(0.1, 0.065, 0.035), gold.lightened(0.2))


## The Hollow Castle's gate (the endgame's door): a pointed arch of blackened
## castle stone banded in iron, ember light in its joints, an iron crown of
## spikes burning at the tips over the keystone, chains hanging from the
## shoulders and a fire bowl at each foot. The swirl is ember gold round a
## violet heart (Morgrave's two colours).
func _upright_hollow_castle() -> void:
	var stone := Color("2a2a33")
	var iron := Color("4a4c58")
	var ember := Color("ff8a3a")
	_opening(POINTED, Vector2(2.3, 2.9), [Color("12081e"), Color("8a3ad0"), Color("ffb04a"), Color("fff0c0")],
		{shoulder = 0.58, curve = 1.6, px = 0.07, arms = 5.0, twist = 3.2})
	var c := 0.14
	_frame(0.42, 0.56, [stone, stone.lightened(0.07), stone.darkened(0.12)], {mode = "courses", cell = c,
		paint = func(x: float, y: float, col: Color) -> Color:
			return iron.lightened(0.15) if _inside(x + c, y) or _inside(x - c, y) or _inside(x, y + c) or _inside(x, y - c) else col,
		lit = func(x: float, y: float) -> bool: return _hash(int(x / c) + 31, int(y / c)) < 0.07, lit_color = ember})
	for side: float in [-1.0, 1.0]:
		# Stepped buttresses with iron bands.
		for k in 5:
			_add(Vector3(side * (1.62 - k * 0.05), 0.28 + k * 0.52, 0), Vector3(0.38 - k * 0.04, 0.52, 0.7 - k * 0.07), stone.lightened(0.03 * (k % 2)))
			if k % 2 == 0: _add(Vector3(side * (1.62 - k * 0.05), 0.28 + k * 0.52, 0.02), Vector3(0.42 - k * 0.04, 0.08, 0.74 - k * 0.07), iron)
		# Fire bowls at the feet.
		_add(Vector3(side * 2.15, 0.35, 0.5), Vector3(0.18, 0.7, 0.18), iron)
		_add(Vector3(side * 2.15, 0.76, 0.5), Vector3(0.5, 0.14, 0.5), iron.lightened(0.1))
		for k in 4:
			_add(Vector3(side * 2.15 + (k % 2 - 0.5) * 0.14, 0.9 + k * 0.1, 0.5 + (k / 2 - 0.5) * 0.14), Vector3(0.16, 0.16, 0.16),
				[Color("ffd070"), ember, Color("ff5a20"), ember][k], true, {move = "pulse", s = 5.0, a = side + k})
		# Chains from the shoulders.
		for k in 7:
			_add(Vector3(side * (1.25 - k * 0.03), 2.55 - k * 0.17, 0.34), Vector3(0.07, 0.12, 0.07) if k % 2 else Vector3(0.12, 0.07, 0.07), iron.lightened(0.2))
	# The iron crown over the keystone, its spikes burning.
	_add(Vector3(0, 3.2, 0.05), Vector3(1.5, 0.2, 0.5), iron)
	_add(Vector3(0, 3.36, 0.05), Vector3(1.3, 0.12, 0.44), iron.lightened(0.1))
	for k in 5:
		var x := (k - 2) * 0.3
		var tall := 0.55 if k == 2 else 0.4 if k % 2 == 0 else 0.3
		for j in 4:
			var t := j / 3.0
			_add(Vector3(x, 3.46 + t * tall, 0.05), Vector3.ONE * lerpf(0.14, 0.06, t), iron.lightened(0.1 + t * 0.15))
		_add(Vector3(x, 3.52 + tall, 0.05), Vector3.ONE * 0.1, ember, true, {move = "pulse", s = 4.0, a = k * 0.8})
	_add(Vector3(0, 3.0, 0.3), Vector3(0.36, 0.36, 0.08), Color("b070ff"), true, {move = "pulse", s = 1.6})
	_motes([ember, Color("b070ff"), Color("ffd070")], 16, 3.4, 2.2)


# --- Medium gates: a pixel swirl cut to one opening shape, with the frame grown round it. ---
# A little taller than a player (1.8 m). The two endgame gates are built large.

## The opening the swirl fills; _frame() grows voxels round the same shape.
func _opening(profile: int, size: Vector2, colors: Array, opts := {}) -> void:
	_open = {profile = profile, w = size.x * 0.5, h = size.y, shoulder = float(opts.get("shoulder", 0.7)),
		curve = float(opts.get("curve", 2.0)), lean = float(opts.get("lean", 0.0)),
		seed = float(opts.get("seed", 0.0)), base = float(opts.get("base", 0.0))}
	var pad := absf(_open.lean) * size.y
	var quad := QuadMesh.new()
	quad.size = Vector2(size.x + pad * 2.0 + 0.1, size.y)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = Vector3(0, _open.base + size.y * 0.5, 0)
	_swirl_mat = ShaderMaterial.new()
	_swirl_mat.shader = preload("res://shaders/dungeon_gate_swirl.gdshader")
	var p := _swirl_mat
	p.set_shader_parameter("quad", quad.size)
	p.set_shader_parameter("size", size)
	p.set_shader_parameter("profile", profile)
	p.set_shader_parameter("shoulder", _open.shoulder)
	p.set_shader_parameter("curve", _open.curve)
	p.set_shader_parameter("lean", _open.lean)
	p.set_shader_parameter("jag_seed", _open.seed)
	p.set_shader_parameter("dark", colors[0])
	p.set_shader_parameter("mid", colors[1])
	p.set_shader_parameter("bright", colors[2])
	p.set_shader_parameter("rim", colors[3] if colors.size() > 3 else Color(colors[2]).lightened(0.5))
	for key in ["px", "core", "arms", "twist", "speed"]:
		if opts.has(key): p.set_shader_parameter(key, opts[key])
	mesh.material_override = p
	add_child(mesh)


## Swirl colours from two theme colours: a dark, the two, and a pale rim.
func _swirl(a: Color, b: Color, dark := 0.72) -> Array:
	return [a.darkened(dark), a, b, b.lightened(0.55)]


## Half the opening's width at height y on one side (-1 left, 1 right); -1 outside.
func _half(y: float, side: float) -> float:
	var w: float = _open.w
	var h: float = _open.h
	if y < 0.0 or y > h: return -1.0
	var sh: float = _open.shoulder * h
	var t := clampf((y - sh) / maxf(h - sh, 0.001), 0.0, 1.0)
	match int(_open.profile):
		ARCH: return w if y <= sh else w * sqrt(maxf(0.0, 1.0 - t * t))
		POINTED: return w if y <= sh else w * (1.0 - pow(t, float(_open.curve)))
		RECT: return w
		OVAL:
			var o := (y - h * 0.5) / (h * 0.5)
			return w * sqrt(maxf(0.0, 1.0 - o * o))
		DIAMOND: return w * (1.0 - absf(y - h * 0.5) / (h * 0.5))
		KEYHOLE:
			var cy := h - w
			var top := sqrt(maxf(0.0, w * w - (y - cy) * (y - cy))) if y >= cy - w else -1.0
			var stem := w * (0.45 + 0.25 * (1.0 - y / cy)) if y <= cy else -1.0
			return maxf(top, stem)
	var jag := 0.8 + 0.2 * fposmod((floorf(y / 0.12) + float(_open.seed) + side * 7.0) * 0.618034, 1.0)
	return w * (0.25 + 0.75 * pow(maxf(sin(PI * y / h), 0.0), 0.6)) * jag


func _inside(x: float, y: float) -> bool:
	var xx := x - float(_open.lean) * y
	return xx >= -_half(y, -1.0) and xx <= _half(y, 1.0)


func _hash(a: int, b: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233 + float(style.get("seed", 1)) * 0.013) * 43758.5453, 1.0)


## Voxels within `thick` of the opening, outside it. opts: cell, z, mode
## ("noise", "courses" bricks, "grain" vertical), skip(x, y) -> bool,
## paint(x, y, color) -> Color, lit(x, y) -> bool with lit_color.
func _frame(thick: float, depth: float, palette: Array, opts := {}) -> void:
	var c := float(opts.get("cell", 0.12))
	var z := float(opts.get("z", 0.0))
	var mode := str(opts.get("mode", "noise"))
	var skip: Callable = opts.get("skip", Callable())
	var paint: Callable = opts.get("paint", Callable())
	var lit: Callable = opts.get("lit", Callable())
	var w: float = _open.w
	var h: float = _open.h
	var nx := int(ceil((w + thick + absf(_open.lean) * h) / c)) + 1
	var ny := int(ceil((h + thick) / c)) + 1
	var reach := int(ceil(thick / c))
	for iy in ny:
		var y := (iy + 0.5) * c
		for ix in range(-nx, nx + 1):
			var x := ix * c
			if _inside(x, y): continue
			var near := false
			for dy in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					if (dx * dx + dy * dy) * c * c > thick * thick + 0.0001: continue
					if _inside(x + dx * c, y + dy * c):
						near = true
						break
				if near: break
			if not near: continue
			if skip.is_valid() and skip.call(x, y): continue
			var n := _hash(ix, iy)
			var pick := n
			match mode:
				"courses":
					var row := iy / 2
					pick = _hash((ix + (row % 2) * 2 + 64) / 3, row)
				"grain": pick = _hash(ix, iy / 5)
			var color: Color = palette[int(pick * palette.size()) % palette.size()]
			color = color.darkened(n * 0.1)
			if paint.is_valid(): color = paint.call(x, y, color)
			var glow := lit.is_valid() and bool(lit.call(x, y))
			if glow: color = opts.get("lit_color", color)
			_add(Vector3(x, _open.base + y, z), Vector3(c, c, depth * (1.0 + (n - 0.5) * 0.2)), color, glow,
				{move = "pulse", s = 2.4, a = n * TAU} if glow else {})


func _ring(center: Vector3, r: float, count: int, size: Vector3, color: Color, glow := false, extra := {}) -> void:
	for k in count:
		var a := TAU * k / count
		var e := extra.duplicate()
		e["a"] = float(e.get("a", 0.0)) + k * 0.4
		_add(center + Vector3(cos(a) * r, sin(a) * r, 0), size, color, glow, e)


func _motes(colors: Array, count: int, h: float, spread: float) -> void:
	for k in count:
		_add(Vector3((k % 5 - 2) * spread * 0.25, 0, 0.12 + (k % 3) * 0.1), Vector3.ONE * 0.06, colors[k % colors.size()], true,
			{move = "rise", h = h, s = 0.16 + (k % 4) * 0.03, a = k / float(count)})


## The Sunken Court: a sandstone arch under a turning sun disc.
func _upright_sunken_court() -> void:
	var sand := Color("d6b77a")
	var gold := Color("ffcf58")
	_opening(ARCH, Vector2(1.24, 2.0), _swirl(Color("e2b45a"), Color("f07f9e")))
	_frame(0.25, 0.34, [sand, sand.darkened(0.08), sand.lightened(0.06)], {mode = "courses"})
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 0.82, 0.06, 0), Vector3(0.44, 0.12, 0.48), sand.darkened(0.15))
	_add(Vector3(0, 2.18, 0.17), Vector3(0.2, 0.26, 0.06), gold, true, {move = "pulse", s = 1.6})
	_add(Vector3(0, 2.36, 0), Vector3(0.16, 0.3, 0.16), sand.darkened(0.1))
	_add(Vector3(0, 2.62, 0.06), Vector3(0.3, 0.3, 0.1), gold, true, {move = "pulse", s = 0.9})
	for k in 8:
		var a := TAU * k / 8.0
		_add(Vector3(cos(a) * 0.22, 2.62 + sin(a) * 0.22, 0.02), Vector3(0.1, 0.1, 0.08), gold.darkened(0.1), true, {move = "pulse", s = 2.0, a = k * 0.8})


## Cinder Depths: a crooked rift torn between two leaning basalt slabs.
func _upright_cinder_depths() -> void:
	var rock := Color("2a2230")
	_opening(RIFT, Vector2(1.3, 2.1), _swirl(Color("ff6a1f"), Color("ffd24a"), 0.8), {lean = 0.08, seed = 3.0, arms = 2.0, twist = 3.0})
	_frame(0.3, 0.36, [rock, rock.lightened(0.06), Color("1a1520")], {
		skip = func(x: float, y: float) -> bool: return y > 2.0 - x * 0.35,
		lit = func(x: float, y: float) -> bool: return fposmod(x * 7.0 + y * 3.1, 1.3) < 0.12,
		lit_color = Color("ff6a1f")})
	_add(Vector3(-0.78, 0.22, 0.05), Vector3(0.36, 0.44, 0.44), rock.darkened(0.2))
	_add(Vector3(0.72, 0.12, -0.05), Vector3(0.3, 0.24, 0.4), rock)
	_motes([Color("ff9a28"), Color("ffd24a"), Color("ff5a12")], 10, 2.8, 1.2)


## Cinder Depths Encore: charred roots knotted into an oval, embers in the bark.
func _upright_cinder_depths_encore() -> void:
	var bark := Color("2a1a14")
	_opening(OVAL, Vector2(1.3, 2.1), _swirl(Color("ff3b0f"), Color("ffe066"), 0.8), {arms = 4.0})
	_frame(0.2, 0.3, [bark, bark.lightened(0.08), Color("3a241a")], {mode = "grain",
		lit = func(x: float, y: float) -> bool: return _hash(int(x * 50.0), int(y * 50.0)) < 0.08,
		lit_color = Color("ff5a12")})
	# Two roots climb the frame from the ground and curl over it, not mirrored.
	for k in 14:
		var t := k / 13.0
		var a := lerpf(-PI * 0.5, PI * 0.5 - 0.35, t)
		_add(Vector3(-cos(a) * 0.86 - 0.02, 1.05 + sin(a) * 1.2, 0.12), Vector3(0.14, 0.18, 0.14), bark.lightened(0.04 * (k % 2)))
	for k in 9:
		var t := k / 8.0
		var a := lerpf(-PI * 0.5, PI * 0.1, t)
		_add(Vector3(cos(a) * 0.84, 1.05 + sin(a) * 1.18, -0.1), Vector3(0.12, 0.16, 0.12), bark.lightened(0.05))
	for side: float in [-1.0, 1.0]:
		for k in 3:
			_add(Vector3(side * (0.8 + k * 0.14), 0.05, (k - 1) * 0.16), Vector3(0.22, 0.1, 0.12), bark.darkened(0.1))
	_motes([Color("ff7a1a"), Color("ffe066")], 8, 2.6, 1.0)


## The Azure Grotto: a round coral porthole, coral growing up one side.
func _upright_azure_grotto() -> void:
	var coral := Color("e0708a")
	var reef := Color("3f6f8a")
	_opening(OVAL, Vector2(1.6, 1.7), _swirl(Color("3ad1ff"), Color("9be8ff"), 0.75), {base = 0.25, arms = 3.0})
	_frame(0.22, 0.3, [reef, reef.lightened(0.1), Color("2e5a74")])
	_add(Vector3(0, 0.12, 0), Vector3(0.8, 0.24, 0.5), reef.darkened(0.2))
	# A branching coral on the right, shells on the left.
	for k in 7:
		_add(Vector3(0.92 + 0.05 * sin(k), 0.1 + k * 0.2, 0.1), Vector3(0.12, 0.21, 0.12), coral.lightened(k * 0.03))
	for k in 3:
		_add(Vector3(1.02 + k * 0.03, 0.6 + k * 0.35, 0.1), Vector3(0.16, 0.08, 0.1), coral)
		_add(Vector3(1.08 + k * 0.03, 0.7 + k * 0.35, 0.1), Vector3(0.08, 0.16, 0.1), coral.lightened(0.1))
	_add(Vector3(-0.7, 0.3, 0.2), Vector3(0.16, 0.1, 0.08), Color("f0d8c0"))
	_add(Vector3(-0.55, 0.06, 0.3), Vector3(0.12, 0.12, 0.08), Color("ffb0c0"))
	_motes([Color("bff4ff"), Color("ffffff")], 8, 2.6, 1.0)


## The Drowned Spire: a gothic arch of sea-worn stone, a bell hanging in it.
func _upright_drowned_spire() -> void:
	var stone := Color("3a4a62")
	var brass := Color("c8a04a")
	_opening(POINTED, Vector2(1.2, 2.05), _swirl(Color("2b6cff"), Color("d6e6ff")), {shoulder = 0.6, curve = 1.6})
	_frame(0.24, 0.32, [stone, stone.lightened(0.07), Color("324058")], {mode = "courses",
		paint = func(x: float, y: float, c: Color) -> Color: return Color("5a8a7a") if y < 0.5 and _hash(int(x * 40.0), int(y * 40.0)) < 0.35 else c})
	var hook := Vector3(0, 1.98, 0.22)
	_add(hook + Vector3(0, -0.08, 0), Vector3(0.04, 0.16, 0.04), brass.darkened(0.3), false, {move = "swing", pivot = hook, local = Vector3(0, -0.08, 0), s = 1.3, h = 0.2})
	_add(hook + Vector3(0, -0.28, 0), Vector3(0.22, 0.24, 0.22), brass, false, {move = "swing", pivot = hook, local = Vector3(0, -0.28, 0), s = 1.3, h = 0.2})
	_add(hook + Vector3(0, -0.42, 0), Vector3(0.3, 0.06, 0.3), brass.lightened(0.1), false, {move = "swing", pivot = hook, local = Vector3(0, -0.42, 0), s = 1.3, h = 0.2})
	for k in 4:
		_add(Vector3(-0.72, 1.6 - k * 0.2, 0.2), Vector3(0.06, 0.2, 0.04), Color("3a7a5a"), false, {move = "bob", h = 0.03, s = 1.2, a = k})


## The Theory of Everything: a turning wireframe cube round a diamond of light.
func _upright_theory_of_everything() -> void:
	_opening(DIAMOND, Vector2(1.5, 2.1), _swirl(Color("67f0ff"), Color("ef70ff"), 0.8), {base = 0.2, arms = 4.0, twist = 1.5})
	var tilt := Basis(Vector3.RIGHT, -atan(1.0 / sqrt(2.0))) * Basis(Vector3(0, 0, 1), PI * 0.25)
	var pivot := Vector3(0, 0.26 + 0.64 * sqrt(3.0), 0)
	var corners: Array[Vector3] = []
	for k in 8:
		corners.append(Vector3(-1 if k & 1 else 1, -1 if k & 2 else 1, -1 if k & 4 else 1) * 0.64)
	for a in 8:
		for b in range(a + 1, 8):
			if (corners[a] - corners[b]).length() > 1.3: continue
			for s in 9:
				var local := tilt * corners[a].lerp(corners[b], s / 8.0)
				var color := Color("8af4ff").lerp(Color("ff8af8"), s / 8.0)
				_add(pivot + local, Vector3.ONE * 0.13, color, true, {move = "turn", pivot = pivot, local = local, rot = tilt, s = 0.35})
	_add(Vector3(0, 0.1, 0), Vector3(0.5, 0.2, 0.5), Color("2a2a3a"))
	_add(Vector3(0, 0.22, 0), Vector3(0.22, 0.06, 0.22), Color("67f0ff"), true, {move = "pulse", s = 2.0})


## Saltbone Wreck: whale ribs, one broken short, lashed with rope.
func _upright_saltbone_wreck() -> void:
	var bone := Color("e8dcc0")
	var rope := Color("8a6a3a")
	_opening(POINTED, Vector2(1.2, 2.05), _swirl(Color("3fd8c8"), Color("f0b060"), 0.75), {shoulder = 0.35, curve = 1.3, lean = -0.04})
	_frame(0.16, 0.22, [bone, bone.darkened(0.06), bone.lightened(0.04)], {mode = "grain",
		skip = func(x: float, y: float) -> bool: return x > 0.0 and y > 1.7,
		paint = func(x: float, y: float, c: Color) -> Color: return rope if absf(y - 1.0) < 0.07 or absf(y - 0.4) < 0.07 else c})
	for k in 3:
		_add(Vector3(0.6 + k * 0.16, 0.05, 0.3 - k * 0.12), Vector3(0.14, 0.1, 0.24), bone.darkened(0.1 + k * 0.03))
	_add(Vector3(-0.2, 0.08, 0.15), Vector3(1.0, 0.12, 0.14), bone.darkened(0.15))
	_add(Vector3(0.85, 0.3, 0.1), Vector3(0.24, 0.24, 0.24), Color("6a4a2a"))
	_add(Vector3(0.85, 0.3, 0.23), Vector3(0.26, 0.04, 0.02), Color("3a2a1a"))


## The Jade Ziggurat: a stepped jade doorway with a gold mask on top.
func _upright_jade_ziggurat() -> void:
	var jade := Color("2f8a5f")
	var gold := Color("ffd060")
	_opening(RECT, Vector2(1.1, 1.85), _swirl(Color("3fbf7f"), Color("ffd060"), 0.78), {arms = 2.0})
	_frame(0.24, 0.36, [jade, jade.lightened(0.08), jade.darkened(0.1)], {mode = "courses",
		paint = func(x: float, y: float, c: Color) -> Color: return gold if absf(y - 1.92) < 0.07 else c})
	for k in 3:
		var w := 1.7 - k * 0.45
		_add(Vector3(0, 2.15 + k * 0.14, 0), Vector3(w, 0.14, 0.36 - k * 0.05), jade.lightened(k * 0.05))
	_add(Vector3(0, 2.62, 0.04), Vector3(0.3, 0.28, 0.14), gold)
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 0.07, 2.65, 0.12), Vector3(0.06, 0.05, 0.02), Color("3fbf7f"), true, {move = "pulse", s = 2.0})
		_add(Vector3(side * 0.82, 0.06, 0), Vector3(0.36, 0.12, 0.5), jade.darkened(0.2))


## Afterlife: a ring of pale stones floating apart, wisps rising through it.
func _upright_afterlife() -> void:
	var pale := Color("c8d0e0")
	_opening(OVAL, Vector2(1.5, 1.8), _swirl(Color("5ff0ff"), Color("e070ff"), 0.8), {base = 0.3, arms = 5.0, twist = 1.2})
	_frame(0.2, 0.26, [pale, pale.darkened(0.08), pale.lightened(0.05)], {
		lit = func(x: float, y: float) -> bool: return fposmod(atan2(y - 0.9, x) * 8.0 / TAU, 1.0) < 0.1,
		lit_color = Color("e070ff")})
	_add(Vector3(0, 0.08, 0), Vector3(1.0, 0.16, 0.5), pale.darkened(0.3))
	_add(Vector3(0, 0.22, 0), Vector3(0.6, 0.14, 0.4), pale.darkened(0.2))
	_motes([Color("5ff0ff"), Color("e070ff"), Color("ffffff")], 10, 2.8, 1.0)


## Rimewake Barrow: a dolmen under ice, frost crystals heaped on one side.
func _upright_rimewake_barrow() -> void:
	var stone := Color("454c5c")
	var ice := Color("bfefff")
	_opening(RECT, Vector2(1.2, 1.9), _swirl(Color("6ad0ff"), Color("a0ffd8"), 0.78), {arms = 2.0, speed = 0.25})
	_frame(0.26, 0.4, [stone, stone.darkened(0.08), stone.lightened(0.06)], {
		skip = func(x: float, y: float) -> bool: return y > 1.9 and x < -0.8,
		paint = func(x: float, y: float, c: Color) -> Color: return ice.darkened(0.1) if y > 1.95 and _hash(int(x * 30.0), 3) < 0.4 else c})
	for k in 5:
		_add(Vector3(-0.4 + k * 0.2, 1.84 - (k % 2) * 0.06, 0.16), Vector3(0.06, 0.16 + (k % 3) * 0.06, 0.06), ice, true, {move = "pulse", s = 1.2, a = k})
	for k in 5:
		var h := 0.25 + (k % 3) * 0.18
		_add(Vector3(0.82 + (k % 3) * 0.1, h * 0.5, (k - 2) * 0.12), Vector3(0.12, h, 0.12), ice.lerp(Color("6ad0ff"), k * 0.15), true, {move = "pulse", s = 1.0, a = k})


## The Glass Labyrinth: a diamond of glass panes, prisms turning round it.
func _upright_glass_labyrinth() -> void:
	var glass := Color("cfe8f0")
	_opening(DIAMOND, Vector2(1.4, 2.1), _swirl(Color("fff0c0"), Color("ff8af0"), 0.6), {base = 0.12, arms = 4.0})
	_frame(0.18, 0.18, [glass, Color("e0f4ff"), Color("ffd8f4")], {
		lit = func(x: float, y: float) -> bool: return _hash(int(x * 20.0), int(y * 20.0)) < 0.3,
		lit_color = Color("fff0c0")})
	_add(Vector3(0, 0.06, 0), Vector3(0.6, 0.12, 0.4), Color("8a9aa8"))


## The Unlit Cathedral: a gothic arch with a rose window over it.
func _upright_unlit_cathedral() -> void:
	var stone := Color("3a3448")
	_opening(POINTED, Vector2(1.1, 1.95), _swirl(Color("8a4ae0"), Color("e04a8a"), 0.8), {shoulder = 0.55, curve = 1.4})
	_frame(0.22, 0.32, [stone, stone.lightened(0.07), stone.darkened(0.08)], {mode = "courses"})
	var rose := Vector3(0, 2.5, 0.0)
	for k in 7:
		var w := 1.5 - k * 0.2
		_add(Vector3(0, 2.0 + k * 0.12, 0), Vector3(w, 0.12, 0.3), stone.lightened(0.04 * (k % 2)))
	_add(rose, Vector3(0.62, 0.62, 0.24), stone.darkened(0.1))
	_ring(rose + Vector3(0, 0, 0.12), 0.2, 8, Vector3(0.1, 0.1, 0.04), Color("e04a8a"), true, {move = "pulse", s = 1.5})
	_add(rose + Vector3(0, 0, 0.13), Vector3(0.1, 0.1, 0.04), Color("ffd060"), true, {move = "pulse", s = 2.0})
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 0.84, 1.0, 0), Vector3(0.14, 2.0, 0.24), stone.darkened(0.15))
		_add(Vector3(side * 0.84, 2.12, 0), Vector3(0.08, 0.24, 0.08), stone.darkened(0.2))


## The Starless Sepulchre: a keyhole between two black monoliths, stars in the stone.
func _upright_starless_sepulchre() -> void:
	var black := Color("16141c")
	_opening(KEYHOLE, Vector2(1.1, 2.05), _swirl(Color("ffc24a"), Color("ffffff"), 0.85), {arms = 3.0, twist = 3.0})
	_frame(0.3, 0.4, [black, Color("201c28"), Color("1a1822")], {
		lit = func(x: float, y: float) -> bool: return _hash(int(x * 30.0) + 5, int(y * 30.0)) < 0.05,
		lit_color = Color("fff0c0")})
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 1.0, 1.25, -0.05), Vector3(0.26, 2.5, 0.3), black.lightened(0.04))
		_add(Vector3(side * 1.0, 2.56, -0.05), Vector3(0.14, 0.12, 0.16), black.lightened(0.04))
		_add(Vector3(side * 1.0, 1.9, 0.11), Vector3(0.06, 0.06, 0.02), Color("ffc24a"), true, {move = "pulse", s = 1.0, a = side})


## Nocturne: a red torii round a red moon, paper lanterns hung from the beam.
func _upright_moonhollow() -> void:
	var red := Color("c22a2a")
	var black := Color("1e1a1e")
	_opening(OVAL, Vector2(1.5, 1.6), [Color("3a0612"), Color("b81a2a"), Color("ff6a5a"), Color("ffd8c8")],
		{base = 0.3, arms = 3.0, twist = 2.6, speed = 0.3})
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 0.92, 1.2, 0), Vector3(0.2, 2.4, 0.2), red)
		_add(Vector3(side * 0.92, 0.1, 0), Vector3(0.28, 0.2, 0.28), black)
		_add(Vector3(side * 1.32, 2.62, 0), Vector3(0.24, 0.12, 0.26), black)
		_add(Vector3(side * 1.48, 2.7, 0), Vector3(0.12, 0.1, 0.24), black)
		# Lanterns sway under the lower beam.
		var hook := Vector3(side * 0.6, 2.08, 0.16)
		_add(hook + Vector3(0, -0.07, 0), Vector3(0.02, 0.14, 0.02), black)
		_add(hook + Vector3(0, -0.26, 0), Vector3(0.18, 0.24, 0.18), Color("ff6a3a"), true,
			{move = "swing", pivot = hook, local = Vector3(0, -0.26, 0), s = 1.4, h = 0.12, a = side})
	_add(Vector3(0, 2.12, 0), Vector3(2.2, 0.14, 0.18), red)
	_add(Vector3(0, 2.5, 0), Vector3(2.5, 0.16, 0.24), red)
	_add(Vector3(0, 2.62, 0), Vector3(2.7, 0.1, 0.3), black)
	_add(Vector3(0, 2.3, 0.04), Vector3(0.22, 0.24, 0.12), black)
	_add(Vector3(0, 2.3, 0.11), Vector3(0.1, 0.1, 0.02), Color("fff0d0"), true, {move = "pulse", s = 1.0})
	_motes([Color("ff6a5a"), Color("ffd8c8")], 6, 2.6, 1.2)


## The Pyre: a crooked gate of bound sticks, candles burning at its foot.
func _upright_thornhall() -> void:
	var wood := Color("6a3e1e")
	var straw := Color("d8a040")
	_opening(POINTED, Vector2(1.15, 2.0), _swirl(Color("ff7a2a"), Color("c03030"), 0.8),
		{shoulder = 0.45, curve = 1.0, lean = 0.06, arms = 2.0})
	_frame(0.2, 0.26, [wood, wood.lightened(0.08), straw.darkened(0.3)], {mode = "grain",
		paint = func(x: float, y: float, c: Color) -> Color: return straw if fposmod(y, 0.6) < 0.1 else c})
	# Stick ends cross above the peak.
	for k in 4:
		_add(Vector3(0.05 + (k - 1.5) * 0.12, 2.25 + k * 0.05, 0.05), Vector3(0.07, 0.4, 0.07), wood.lightened(0.1))
	for k in 5:
		var x := -0.85 + k * 0.38 + (0.1 if k > 2 else 0.0)
		if absf(x) < 0.5: continue
		_add(Vector3(x, 0.1 + (k % 2) * 0.04, 0.3), Vector3(0.07, 0.2 + (k % 2) * 0.08, 0.07), Color("e8dcc0"))
		_add(Vector3(x, 0.26 + (k % 2) * 0.08, 0.3), Vector3(0.05, 0.08, 0.05), Color("ffb040"), true, {move = "pulse", s = 6.0, a = k})
	_motes([Color("ff7a2a"), Color("ffb040")], 8, 2.8, 1.0)


## The Fracture: a slate arch broken on one side, its stones fallen at its foot.
func _upright_sundered_throne() -> void:
	var slate := Color("5a5868")
	var violet := Color("c070ff")
	_opening(ARCH, Vector2(1.24, 2.0), _swirl(Color("c070ff"), Color("8ad8ff"), 0.78), {arms = 3.0})
	_frame(0.24, 0.32, [slate, slate.lightened(0.07), slate.darkened(0.1)], {mode = "courses",
		skip = func(x: float, y: float) -> bool: return x > 0.25 and y > 1.25,
		lit = func(x: float, y: float) -> bool: return x > 0.5 and y > 1.0 and y < 1.25,
		lit_color = violet})
	for k in 6:
		var at := Vector3(0.75 + (k % 3) * 0.24, 0.09 + (k / 3) * 0.17, 0.25 - (k % 2) * 0.3)
		_add(at, Vector3(0.24, 0.18, 0.26), slate.lightened(0.03 * (k % 3)))
	for k in 3:
		_add(Vector3(-0.82 + k * 0.08, 0.15 + k * 0.12, 0.12), Vector3(0.08, 0.3 + k * 0.1, 0.08), violet, true, {move = "pulse", s = 1.4, a = k})


## Drowned Sun: a sandstone doorway, a lion over the lintel and the sun above.
func _upright_lion_temple() -> void:
	var sand := Color("c8a872")
	var gold := Color("ffd060")
	_opening(RECT, Vector2(1.1, 1.9), _swirl(Color("3ad8c8"), Color("ffd060"), 0.75), {arms = 3.0})
	_frame(0.24, 0.36, [sand, sand.darkened(0.07), sand.lightened(0.05)], {mode = "courses"})
	_add(Vector3(0, 2.1, 0.05), Vector3(1.9, 0.16, 0.44), sand.darkened(0.1))
	var head := Vector3(0, 2.34, 0.06)
	_add(head, Vector3(0.38, 0.32, 0.24), gold.darkened(0.25))
	_add(head + Vector3(0, -0.04, 0.12), Vector3(0.2, 0.18, 0.08), gold)
	for side: float in [-1.0, 1.0]:
		_add(head + Vector3(side * 0.06, 0.03, 0.17), Vector3(0.04, 0.04, 0.02), Color("3ad8c8"), true, {move = "pulse", s = 1.5})
		_add(Vector3(side * 0.8, 0.06, 0), Vector3(0.36, 0.12, 0.5), sand.darkened(0.2))
	_add(Vector3(0, 2.46, -0.12), Vector3(0.62, 0.62, 0.08), gold.darkened(0.15), true, {move = "pulse", s = 0.9})
	_ring(Vector3(0, 2.46, -0.13), 0.38, 10, Vector3(0.09, 0.09, 0.06), gold, true, {move = "pulse", s = 1.8})


## The Undercroft: a white marble arch split by a crack of void.
func _upright_lost_vaults() -> void:
	var marble := Color("e8e4ee")
	var vein := Color("8a4aff")
	_opening(ARCH, Vector2(1.2, 1.95), [Color("0c0614"), Color("4a1a8a"), Color("8a4aff"), Color("ffffff")], {arms = 3.0, twist = 2.8})
	_frame(0.24, 0.34, [marble, marble.darkened(0.05), Color("d8d4e4")], {mode = "courses",
		lit = func(x: float, y: float) -> bool: return absf(x - 0.08 * sin(y * 9.0)) < 0.07 and y > 1.9,
		lit_color = vein})
	for side: float in [-1.0, 1.0]:
		_add(Vector3(side * 0.88, 1.0, 0.04), Vector3(0.14, 2.0, 0.3), marble.darkened(0.03))
		_add(Vector3(side * 0.88, 2.04, 0.04), Vector3(0.24, 0.1, 0.36), marble.darkened(0.08))
		_add(Vector3(side * 0.88, 0.06, 0.04), Vector3(0.26, 0.12, 0.38), marble.darkened(0.08))
	for k in 6:
		_add(Vector3(0.05 * sin(k * 2.0), 0.03, 0.3 + k * 0.2), Vector3(0.07, 0.03, 0.16), vein, true, {move = "pulse", s = 0.8, a = k * 0.4})
