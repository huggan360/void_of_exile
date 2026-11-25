class_name DungeonPortalStyles
extends Node3D
## Voxel gates face +Z, centred on the travel target, with no collision.
## DungeonPortal owns travel and lifetime. This node only draws and animates.
## Pieces: {at, size, color, glow, move, a (phase), r (radius), h (height), s (speed)}
## Legacy hole dressing remains available to callers using its shape names.
const UPRIGHT := {
	sunken_court = "sun_gate",
	cinder_depths = "lava_gate",
	cinder_depths_encore = "root_gate",
	azure_grotto = "coral_gate",
	drowned_spire = "bell_gate",
	theory_of_everything = "cube_gate",
	sporewomb = "mushroom_gate",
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
		"mushroom_gate": _upright_sporewomb()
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
	for k in _solid_index.size(): _solid.multimesh.set_instance_color(k, _pieces[_solid_index[k]].color)
	for k in _lit_index.size(): _lit.multimesh.set_instance_color(k, _pieces[_lit_index[k]].color)
	_light = OmniLight3D.new()
	_light.light_color = style.get("glow", Color.WHITE)
	_light.omni_range = 5.0 if _upright else r * 4.0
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
	for k in _solid_index.size():
		var piece := _pieces[_solid_index[k]]
		_solid.multimesh.set_instance_transform(k, _transform(piece, opening, growth))
		_solid.multimesh.set_instance_color(k, piece.color.darkened(1.0 - brightness))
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


func _transform(p: Dictionary, opening: float, growth: float) -> Transform3D:
	var at: Vector3 = p.at
	var size: Vector3 = p.size
	var basis := Basis.IDENTITY
	var phase: float = p.get("a", 0.0)
	var speed: float = p.get("s", 1.0)
	match str(p.get("move", "")):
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

func _gate_membrane(colors: Array, profile := "round") -> void:
	# Nine thin voxel ribbons, tiled into six rippling bands. Both faces are lit.
	for x in 9:
		var xx := (x - 4) * 0.245
		var bottom := 0.06
		var top := 2.0 + sqrt(maxf(0.0, 1.0 - pow(xx / 1.34, 2.0)))
		if profile == "point": top = 3.0 - absf(xx) * 0.746
		if profile == "square": top = 2.63
		if profile == "circle":
			var arc := sqrt(maxf(0.0, 1.0 - pow(xx / 1.2, 2.0)))
			bottom = 1.65 - 1.4 * arc
			top = 1.65 + 1.4 * arc
		if profile == "rift": top = 2.95 - absf(xx) * 0.08
		for y in 6:
			var h := (top - bottom) / 6.0
			var at := Vector3(xx, bottom + (y + 0.5) * h, 0)
			var color: Color = colors[0].lerp(colors[1], 0.5 + 0.38 * sin(x * 0.72 - y * 0.63))
			_add(at, Vector3(0.25, h + 0.012, 0.045), color.darkened(0.22), true,
				{move = "pulse", membrane = true, tint = colors[1].darkened(0.16), s = 1.6, a = x * 0.52 - y * 0.65})
		var line_y := lerpf(bottom, top, 0.28 + 0.055 * (x % 5))
		_add(Vector3(xx, line_y, 0.07), Vector3(0.20, 0.055, 0.025), colors[x % colors.size()], true,
			{move = "bob", h = 0.13, s = 1.6, a = x * 0.5})
	for k in 12:
		_add(Vector3((k % 7 - 3) * 0.28, 0, 0.13 + (k % 3) * 0.12), Vector3(0.045, 0.09, 0.045), colors[k % colors.size()], true,
			{move = "rise", h = 3.25, s = 0.14 + (k % 3) * 0.025, a = k / 12.0})
	# A little threshold pad, never a dark disc. Front/back breaks show the way in.
	for k in 16:
		var a := TAU * k / 16.0
		_add(Vector3(cos(a) * 1.15, 0.035, sin(a) * 0.72), Vector3(0.16, 0.035, 0.12), colors[k % colors.size()], true,
			{move = "pulse", s = 1.8, a = k * 0.3})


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


func _upright_sunken_court() -> void:
	var sand := Color("d6b77a")
	var gold := Color("ffcf58")
	_gate_arch(sand)
	_gate_membrane([Color("e2b45a"), Color("f07f9e")])
	for side in [-1.0, 1.0]:
		for y in 5:
			var at := Vector3(side * 1.34, 0.52 + y * 0.34, 0.27)
			_add(at, Vector3(0.08, 0.20, 0.035), gold, true, {move = "pulse", s = 1.5, a = y})
			_add(at + Vector3(side * 0.06, 0.04, 0), Vector3(0.18, 0.045, 0.035), gold, true)
		_add(Vector3(side * 1.5, 2.65, 0), Vector3(0.24, 0.16, 0.65), sand)
	# A sandstone sun-disc and a ring of square gold rays at the crown.
	_add(Vector3(0, 3.08, 0.31), Vector3(0.42, 0.42, 0.14), gold, true, {move = "pulse", s = 1.8})
	for k in 12:
		var a := TAU * k / 12.0
		_add(Vector3(cos(a) * 0.37, 3.08 + sin(a) * 0.37, 0.29), Vector3(0.11, 0.14, 0.13), gold)


func _upright_cinder_depths() -> void:
	var rock := Color("201a26")
	_gate_arch(rock)
	_gate_membrane([Color("ff6a1f"), Color("ffd24a")])
	for side in [-1.0, 1.0]:
		for y in 7:
			_add(Vector3(side * (1.34 + 0.04 * (y % 2)), 0.35 + y * 0.38, 0.27), Vector3(0.07, 0.28, 0.035), Color("ff5a12"), true,
				{move = "pulse", s = 3.1, a = y * 0.6})
		for k in 3:
			_add(Vector3(side * (0.65 + k * 0.3), 2.64 - k * 0.16, 0.22), Vector3(0.08, 0.3 + k * 0.11, 0.08), Color("ff9a28"), true,
				{move = "bob", h = 0.09, s = 2.3, a = k})
		_add(Vector3(side * 1.65, 0.09, 0.15), Vector3(0.55, 0.10, 0.64), Color("ff5a12"), true, {move = "pulse", s = 2.4})
	for k in 7:
		_add(Vector3((k - 3) * 0.27, 3.1 + 0.1 * (k % 2), 0), Vector3(0.2, 0.32, 0.28), rock)


func _upright_cinder_depths_encore() -> void:
	var bark := Color("49281c")
	_gate_membrane([Color("ff3b0f"), Color("ffe066")], "point")
	for side in [-1.0, 1.0]:
		for y in 11:
			var t := y / 10.0
			var at := Vector3(side * (1.38 - 0.65 * pow(t, 3.0)), 0.17 + t * 2.95, 0)
			_add(at, Vector3(0.38 - t * 0.12, 0.35, 0.46), bark.lightened(0.06 * (y % 3)))
			_add(at + Vector3(0, 0, 0.24), Vector3(0.06, 0.23, 0.04), Color("ff7a1a"), true, {move = "pulse", s = 3.7, a = y})
		for k in 5:
			_add(Vector3(side * (1.45 + k * 0.12), 0.12 - k * 0.01, k * 0.16), Vector3(0.26, 0.19, 0.29), bark)
			_add(Vector3(side * (1.3 + k * 0.11), 2.0 + k * 0.27, -0.04), Vector3(0.16, 0.36, 0.20), bark)
			_add(Vector3(side * (1.3 + k * 0.11), 2.22 + k * 0.24, -0.03), Vector3(0.11, 0.30, 0.11), Color("ff681c"), true,
				{move = "pulse", s = 4.6, a = k})
	for k in 7:
		_add(Vector3((k - 3) * 0.25, 3.07 + 0.16 * sin(k * 0.5), 0), Vector3(0.3, 0.24, 0.4), bark)


func _upright_azure_grotto() -> void:
	_gate_membrane([Color("3ad1ff"), Color("9be8ff")], "circle")
	for k in 30:
		var a := TAU * k / 30.0
		var at := Vector3(cos(a) * 1.38, 1.65 + sin(a) * 1.46, 0)
		_add(at, Vector3(0.30, 0.30, 0.46), Color("34647c").lightened(0.08 * (k % 3)))
		if k % 3 == 0:
			_add(at + Vector3(0, 0.10, 0.27), Vector3(0.14, 0.44, 0.14), Color("9be8ff"), true, {move = "pulse", s = 2.0, a = k})
	for side in [-1.0, 1.0]:
		for k in 5:
			var at := Vector3(side * (1.35 + k * 0.11), 0.2 + k * 0.11, 0.15)
			_add(at, Vector3(0.14, 0.4 + k * 0.08, 0.18), Color("f07f9e"))
			_add(at + Vector3(side * 0.12, 0.14, 0), Vector3(0.30, 0.12, 0.16), Color("f7aaa9"))


func _upright_drowned_spire() -> void:
	var stone := Color("344967")
	_gate_membrane([Color("2b6cff"), Color("d6e6ff")], "square")
	for side in [-1.0, 1.0]:
		for y in 9:
			_add(Vector3(side * 1.36, 0.15 + y * 0.3, 0), Vector3(0.48, 0.3, 0.63), stone.lightened(0.055 * (y % 2)))
		for k in 3:
			_add(Vector3(side * (1.58 + k * 0.10), 0.16 + k * 0.17, 0.08), Vector3(0.20, 0.36, 0.60), Color("24605f"))
	_add(Vector3(0, 2.82, 0), Vector3(3.18, 0.26, 0.7), stone)
	_add(Vector3(0, 3.42, 0), Vector3(3.18, 0.18, 0.74), stone)
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 0.52, 3.12, 0), Vector3(0.13, 0.5, 0.30), stone)
	# Bronze bell hangs in the open belfry above the door.
	_add(Vector3(0, 3.16, 0.08), Vector3(0.42, 0.32, 0.34), Color("998453"))
	_add(Vector3(0, 3.0, 0.08), Vector3(0.62, 0.09, 0.46), Color("c3ab6c"))
	_add(Vector3(0, 2.97, 0.08), Vector3.ONE * 0.09, Color("d6e6ff"), true, {move = "bob", h = 0.04, s = 1.2})
	for k in 8:
		_add(Vector3((k % 2 * 2 - 1) * 1.65, 0, 0.22), Vector3.ONE * 0.10, Color("9be8ff"), true,
			{move = "rise", h = 3.5, s = 0.12, a = k / 8.0})


func _upright_theory_of_everything() -> void:
	_gate_membrane([Color("67f0ff"), Color("ef70ff")], "circle")
	for k in 24:
		var a := TAU * k / 24.0
		var at := Vector3(cos(a) * 1.40, 1.65 + sin(a) * 1.44, 0)
		var color := Color("67f0ff") if k % 2 else Color("ef70ff")
		_add(at, Vector3.ONE * 0.27, Color("42516f"), false, {move = "spin", s = 0.28, a = a})
		_add(at + Vector3(0, 0, 0.18), Vector3.ONE * 0.12, color, true, {move = "spin", s = -0.5, a = a})
	for k in 4:
		_add(Vector3(0, 0.30 + k * 0.78, 0), Vector3.ONE * 0.11, Color("ef70ff") if k % 2 else Color("67f0ff"), true,
			{move = "orbit", r = 1.78, s = 0.33 if k % 2 else -0.27, a = k * PI * 0.5})


func _upright_sporewomb() -> void:
	_gate_membrane([Color("ffb347"), Color("6fe8d6")], "square")
	for side in [-1.0, 1.0]:
		for y in 8:
			_add(Vector3(side * (1.35 + 0.035 * sin(y)), 0.18 + y * 0.32, 0), Vector3(0.45 - y * 0.014, 0.34, 0.54), Color("d8cdb0").darkened(0.025 * (y % 3)))
		for k in 3:
			var at := Vector3(side * (1.5 + k * 0.14), 0.22 + k * 0.25, 0.22)
			_add(at, Vector3(0.45, 0.12, 0.40), Color("c47a2c"))
			_add(at - Vector3(0, 0.07, 0), Vector3(0.38, 0.025, 0.34), Color("6fe8d6"), true)
	# Broad, terraced mushroom cap with teal gills and pale speckles.
	for k in 4:
		_add(Vector3(0, 2.67 + k * 0.18, 0), Vector3(3.6 - k * 0.55, 0.20, 0.9 - k * 0.13), Color("c47a2c").lightened(k * 0.055))
	for x in 11:
		_add(Vector3((x - 5) * 0.29, 2.57, 0.08), Vector3(0.055, 0.055, 0.74), Color("6fe8d6"), true, {move = "pulse", s = 1.1, a = x * 0.3})
	for k in 7:
		_add(Vector3((k - 3) * 0.42, 2.88 + 0.16 * (k % 2), 0.44 - (k % 2) * 0.08), Vector3(0.16, 0.10, 0.07), Color("f4d895"))


func _upright_saltbone_wreck() -> void:
	var bone := Color("b4b29a")
	var wood := Color("5a4330")
	_gate_membrane([Color("3fd8c8"), Color("f0b060")], "point")
	# Three ribs in depth, joined by a keel across their crown.
	for rib in 3:
		var zz := (rib - 1) * 0.36
		for side in [-1.0, 1.0]:
			for k in 8:
				var t := k / 7.0
				_add(Vector3(side * (1.34 - pow(t, 2.7) * 1.22), 0.18 + t * 2.84, zz), Vector3(0.18, 0.40, 0.18), bone.darkened(0.1 * rib))
	_add(Vector3(0, 3.03, 0), Vector3(0.24, 0.22, 1.28), wood)
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.4, 0.16, 0), Vector3(0.52, 0.25, 1.15), wood)
		for y in [0.5, 1.3]:
			_add(Vector3(side * 1.38, y, 0.12), Vector3(0.31, 0.065, 1.0), Color("65746a"))
	_gate_lantern(Vector3(-1.56, 2.43, 0.42), Color("ffb860"), Color("3a3e3c"))
	for k in 5:
		_add(Vector3(1.43 + 0.06 * (k % 2), 0.36 + k * 0.32, 0.34), Vector3(0.14, 0.37, 0.08), Color("3f6a4a"))


func _upright_jade_ziggurat() -> void:
	var jade := Color("4a9a74")
	_gate_arch(jade)
	_gate_membrane([Color("3fbf7f"), Color("ffd060")])
	for side in [-1.0, 1.0]:
		for y in 7:
			_add(Vector3(side * 1.34, 0.38 + y * 0.29, 0.28), Vector3(0.28, 0.10, 0.06), Color("ffd060"), true, {move = "pulse", s = 1.3, a = y * 0.6})
		for k in 4:
			_add(Vector3(side * (0.32 + k * 0.21), 3.14 - k * 0.08, -0.04), Vector3(0.14, 0.43 - k * 0.04, 0.12), Color("d8b04a"))
	# A broad serpent mask, projecting toward the arriving player.
	_add(Vector3(0, 3.12, 0.28), Vector3(0.64, 0.39, 0.60), jade)
	_add(Vector3(0, 2.98, 0.55), Vector3(0.46, 0.14, 0.34), jade.darkened(0.18))
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 0.23, 3.17, 0.61), Vector3(0.10, 0.09, 0.055), Color("ffd060"), true)
		_add(Vector3(side * 0.15, 2.89, 0.60), Vector3(0.065, 0.20, 0.065), Color("fff0b0"))


func _upright_afterlife() -> void:
	var stone := Color("69667f")
	_gate_arch(stone, true)
	_gate_membrane([Color("5ff0ff"), Color("e070ff"), Color("ffd27a")], "point")
	for side in [-1.0, 1.0]:
		for k in 5:
			var at := Vector3(side * (1.30 - k * 0.21), 2.18 + k * 0.18, 0.30)
			var h := 0.30 + 0.17 * (k % 3)
			_add(at - Vector3(0, h * 0.5, 0), Vector3(0.09, h, 0.025), Color("b89cda"), true,
				{move = "bob", h = 0.08, s = 0.85, a = k * 0.5})
	_gate_lantern(Vector3(-1.56, 2.35, 0.35), Color("5ff0ff"), Color("302d48"))
	_gate_lantern(Vector3(1.56, 2.35, 0.35), Color("e070ff"), Color("302d48"))
	_gate_lantern(Vector3(0, 3.10, 0.32), Color("ffd27a"), Color("302d48"))
	for k in 6:
		_add(Vector3((k - 2.5) * 0.3, 0.18, 0.4), Vector3(0.14, 0.05, 0.20), Color("9676b3"), true, {move = "pulse", s = 0.8, a = k})


func _upright_rimewake_barrow() -> void:
	var rock := Color("4a5262")
	_gate_membrane([Color("6ad0ff"), Color("a0ffd8"), Color("b08aff")], "square")
	for side in [-1.0, 1.0]:
		for y in 9:
			_add(Vector3(side * (1.36 + 0.025 * (y % 3)), 0.15 + y * 0.30, 0), Vector3(0.52 - y * 0.015, 0.31, 0.60), rock.lightened(0.06 * (y % 2)))
			_add(Vector3(side * 1.42, 0.18 + y * 0.30, 0.32), Vector3(0.12, 0.30, 0.06), Color("78b8da"))
		_add(Vector3(side * 1.39, 2.89, 0), Vector3(0.52, 0.13, 0.64), Color("e8f0f8"))
	_add(Vector3(0, 2.84, 0), Vector3(3.26, 0.36, 0.72), rock.lightened(0.12))
	_add(Vector3(0, 3.06, 0), Vector3(3.30, 0.10, 0.74), Color("e8f0f8"))
	for k in 7:
		var at := Vector3((k - 3) * 0.39, 2.84, 0.38)
		_add(at, Vector3(0.045, 0.23, 0.035), Color("6ad0ff"), true, {move = "pulse", s = 1.4, a = k})
		_add(at + Vector3(0.05, 0.04, 0), Vector3(0.14, 0.045, 0.035), Color("a0ffd8"), true)
		_add(Vector3((k - 3) * 0.43, 2.56 - 0.05 * (k % 3), 0.25), Vector3(0.10, 0.24 + 0.1 * (k % 3), 0.10), Color("c8e4ff"), true)
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.65, 0.34, 0.12), Vector3(0.22, 0.66, 0.27), Color("6ad0ff"), true)


func _upright_glass_labyrinth() -> void:
	var rainbow := [Color("ff8af0"), Color("7af0ff"), Color("fff07a"), Color("8aff9a"), Color("ffb07a"), Color("8a9aff")]
	_gate_membrane([Color("fff0c0"), Color("ff8af0"), Color("7af0ff")], "point")
	for side in [-1.0, 1.0]:
		for y in 7:
			var at := Vector3(side * 1.35, 0.32 + y * 0.34, 0)
			_add(at, Vector3(0.29, 0.29, 0.31), Color("e6dab0"), false, {move = "bob", h = 0.035, s = 1.2, a = y * 0.35})
			_add(at + Vector3(0, 0, 0.19), Vector3(0.08, 0.23, 0.05), rainbow[y % 6], true, {move = "pulse", s = 1.8, a = y})
		for k in 6:
			var at := Vector3(side * (1.23 - k * 0.23), 2.48 + k * 0.14, 0)
			_add(at, Vector3(0.27, 0.30, 0.24), rainbow[k], true, {move = "spin", s = 0.16, a = k * 0.3})
	for k in 4:
		_add(Vector3((k - 1.5) * 0.2, 3.30, 0), Vector3(0.13, 0.36, 0.13), rainbow[k], true,
			{move = "bob", h = 0.06, s = 0.9, a = k})


func _upright_unlit_cathedral() -> void:
	var stone := Color("2e2c36")
	var glass := [Color("e04a8a"), Color("8a4ae0"), Color("4a6ae0"), Color("f0c04a")]
	_gate_arch(stone, true)
	_gate_membrane([Color("8a4ae0"), Color("e04a8a")], "point")
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.62, 1.28, -0.02), Vector3(0.19, 2.56, 0.58), stone)
		for k in 3:
			_add(Vector3(side * 1.62, 2.61 + k * 0.20, -0.02), Vector3(0.30 - k * 0.08, 0.23, 0.34 - k * 0.08), stone.lightened(0.1))
		for k in 4:
			var at := Vector3(side * (1.36 + (k % 2) * 0.32), 0.18 + (k % 3) * 0.12, 0.45 + k * 0.15)
			_add(at, Vector3(0.07, 0.32, 0.07), Color("ece6d8"))
			_add(at + Vector3.UP * 0.22, Vector3(0.05, 0.11, 0.05), Color("ffcf8a"), true, {move = "pulse", s = 8.0, a = k})
	# Small rose window sits above head height, set into the pointed doorway.
	_add(Vector3(0, 2.88, 0.31), Vector3(0.92, 0.92, 0.12), stone.darkened(0.25))
	for k in 12:
		var a := TAU * k / 12.0
		_add(Vector3(cos(a) * 0.34, 2.88 + sin(a) * 0.34, 0.39), Vector3(0.15, 0.15, 0.035), glass[k % 4], true,
			{move = "pulse", s = 0.9, a = k * 0.5})
	_add(Vector3(0, 2.88, 0.39), Vector3(0.13, 0.13, 0.04), Color("fff0b0"), true)


func _upright_starless_sepulchre() -> void:
	var black := Color("141218")
	var gold := Color("ffc24a")
	_gate_membrane([gold, Color("fff0b0")], "rift")
	# A split black monolith: its broad broken gold seam is the traversable opening.
	for side in [-1.0, 1.0]:
		for y in 10:
			var inner := 1.14 + (0.05 if y % 3 == 0 else 0.0)
			_add(Vector3(side * (inner + 0.26), 0.16 + y * 0.30, 0), Vector3(0.52, 0.31, 0.64), black.lightened(0.025 * (y % 3)))
			_add(Vector3(side * inner, 0.16 + y * 0.30, 0.34), Vector3(0.055, 0.31, 0.035), gold, true, {move = "pulse", s = 0.9, a = y * 0.2})
			if y % 3 == 0:
				_add(Vector3(side * (inner + 0.27), 0.12 + y * 0.30, 0.34), Vector3(0.50, 0.035, 0.035), gold, true)
	for k in 9:
		_add(Vector3((k - 4) * 0.34, 3.10 + 0.04 * (k % 2), 0), Vector3(0.35, 0.34, 0.64), black)
		_add(Vector3((k - 4) * 0.34, 3.00 + 0.04 * (k % 2), 0.34), Vector3(0.35, 0.04, 0.035), gold, true)
	for k in 7:
		_add(Vector3((k - 3) * 0.23, 3.43, 0), Vector3(0.13, 0.08, 0.13), gold, true, {move = "bob", h = 0.06, s = 0.7, a = k})


func _upright_reliquary() -> void:
	var oak := Color("493024")
	var iron := Color("555665")
	_gate_membrane([Color("ba304c"), Color("ffb64d")], "square")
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
	_gate_arch(navy, true)
	_gate_membrane([Color("78bade"), Color("e9faff")], "point")
	for side in [-1.0, 1.0]:
		for y in 7:
			_add(Vector3(side * 1.19, 0.38 + y * 0.26, 0.28), Vector3(0.045, 0.26, 0.04), gold)
		for k in 6:
			var t := k / 5.0
			var at := Vector3(side * (1.32 - t * 1.27), 2.17 + t * 0.94, 0.28)
			_add(at, Vector3(0.15, 0.12, 0.04), gold)
			if k % 2 == 0:
				_add(at + Vector3(side * 0.25, 0.15, -0.25), Vector3(0.12, 0.34, 0.27), navy.lightened(0.05))
		for k in 4:
			_add(Vector3(side * 1.67, 0.35 + k * 0.40, 0), Vector3(0.24, 0.43, 0.54), navy)
		for k in 7:
			var t := k / 6.0
			var width := lerpf(0.18, 0.065, t)
			_add(Vector3(side * (0.67 + 0.18 * sin(t * PI) - 0.04 * t), 2.76 + t * 0.52, 0), Vector3(width, 0.14, width), gold.lightened(t * 0.16))
		for k in 3:
			_add(Vector3(side * (0.63 - k * 0.035), 3.27 + k * 0.09, 0), Vector3(0.12 - k * 0.03, 0.18 - k * 0.02, 0.11 - k * 0.025), Color("e3294c"), true,
				{move = "pulse", s = 3.7, a = side + k * 0.65})
		_add(Vector3(side * 0.63, 3.28, 0.06), Vector3(0.045, 0.12, 0.025), Color("ff9b83"), true, {move = "pulse", s = 5.0, a = side})
	# The offered palm, picked out in gold below the horn tips.
	var seal := Vector3(0, 2.98, 0.31)
	_add(seal, Vector3(0.44, 0.52, 0.12), navy.darkened(0.3))
	_add(seal + Vector3(0, -0.13, 0.085), Vector3(0.12, 0.13, 0.035), gold)
	_add(seal + Vector3(0, -0.03, 0.085), Vector3(0.24, 0.16, 0.035), gold.lightened(0.2))
	for k in 4:
		var h := 0.14 + (0.06 if k in [1, 2] else 0.0)
		_add(seal + Vector3(-0.10 + k * 0.066, 0.04 + h * 0.5, 0.085), Vector3(0.032, h, 0.035), gold.lightened(0.2))
	_add(seal + Vector3(-0.15, -0.005, 0.085), Vector3(0.10, 0.065, 0.035), gold.lightened(0.2))


func _upright_moonhollow() -> void:
	var wood := Color("493b45")
	var silver := Color("b7bdcf")
	_gate_membrane([Color("788bc8"), Color("b5e5ff")], "square")
	for side in [-1.0, 1.0]:
		for y in 11:
			_add(Vector3(side * 1.36, 0.125 + y * 0.25, 0), Vector3(0.3, 0.25, 0.4), wood.lightened(0.04 * (y % 3)))
		_add(Vector3(side * 1.36, 0.15, 0), Vector3(0.6, 0.3, 0.65), silver.darkened(0.2))
		# A little picket wing makes the silhouette a village entrance.
		for k in 3:
			_add(Vector3(side * (1.65 + k * 0.25), 0.65, 0), Vector3(0.16, 1.3 - k * 0.16, 0.16), wood)
		_add(Vector3(side * 1.95, 0.75, 0.02), Vector3(0.9, 0.12, 0.16), wood)
	for y in 3:
		_add(Vector3(0, 2.75 + y * 0.125, 0), Vector3(3.6 - y * 0.25, 0.125, 0.6), wood.lightened(y * 0.05))
	for k in 5:
		var at := Vector3((k - 2) * 0.65, 2.7 + absf(k - 2) * 0.04, 0.4)
		_add(at, Vector3(0.66, 0.035, 0.035), wood)
		_gate_lantern(at - Vector3.UP * 0.32, Color("b5e5ff") if k % 2 else Color("ffcb83"), wood)
	# A stepped moon disc rests above the lintel.
	for y in range(-4, 5):
		for x in range(-4, 5):
			if Vector2(x, y).length() > 4.0: continue
			var color := silver if (x * 3 + y) % 7 == 0 else Color("e5edff")
			_add(Vector3(x * 0.125, 3.72 + y * 0.125, 0), Vector3(0.125, 0.125, 0.12), color, true, {move = "pulse", s = 0.6, a = 0.0})


func _upright_thornhall() -> void:
	var wood := Color("36252b")
	var straw := Color("bd8745")
	var hedge := Color("354139")
	_gate_membrane([Color("8d263c"), Color("d68a43")], "square")
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.34, 1.35, 0), Vector3(0.38, 2.7, 0.55), wood)
		# Door leaves fold outward, showing red panels and brass hinges.
		for k in 3:
			_add(Vector3(side * (1.6 + k * 0.1), 1.3, 0.2 + k * 0.18), Vector3(0.15, 2.45, 0.2), wood.lightened(k * 0.03))
		for y in [0.6, 2.05]:
			_add(Vector3(side * 1.7, y, 0.5), Vector3(0.5, 0.12, 0.65), straw)
		for y in 9:
			var at := Vector3(side * (1.8 + 0.08 * sin(y * 1.5)), 0.18 + y * 0.3, -0.12)
			_add(at, Vector3(0.55, 0.32, 0.6), hedge.lightened(0.035 * (y % 3)))
			_add(at + Vector3(side * 0.3, 0.13, 0.3), Vector3(0.3, 0.08, 0.09), wood)
			_add(at + Vector3(side * 0.4, 0.22, 0.3), Vector3(0.08, 0.22, 0.09), straw.darkened(0.35))
		_gate_lantern(Vector3(side * 1.35, 2.15, 0.6), Color("ffcb83"), straw)
	_add(Vector3(0, 2.78, 0), Vector3(3.4, 0.3, 0.7), wood)
	_add(Vector3(0, 2.95, 0), Vector3(3.7, 0.12, 0.75), straw.darkened(0.2))
	# Woven harvest crest, a straw mask with crossed wicker ribs.
	for y in 5:
		var w := 0.65 - absf(y - 2) * 0.12
		_add(Vector3(0, 3.08 + y * 0.125, 0.12), Vector3(w, 0.08, 0.25), straw)
		for side in [-1.0, 1.0]:
			_add(Vector3(side * (0.3 - y * 0.06), 3.08 + y * 0.125, 0.15), Vector3(0.07, 0.14, 0.3), straw.lightened(0.14))
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 0.12, 3.4, 0.31), Vector3.ONE * 0.06, Color("ffcb83"), true, {move = "pulse", s = 0.8, a = side})
		for k in 3:
			_add(Vector3(side * (0.35 + k * 0.16), 3.3 + k * 0.12, 0.1), Vector3(0.23, 0.075, 0.12), straw)


func _upright_sundered_throne() -> void:
	var slate := Color("414356")
	var violet := Color("a586ed")
	var ice := Color("92dfff")
	_gate_membrane([violet, ice], "point")
	for side in [-1.0, 1.0]:
		_add(Vector3(side * 1.4, 0.125, 0), Vector3(0.85, 0.25, 0.85), slate)
		for y in 8:
			_add(Vector3(side * 1.36, 0.35 + y * 0.25, 0), Vector3(0.5, 0.25, 0.6), slate.lightened(0.06 * (y % 3)))
		for k in 6:
			var at := Vector3(side * (1.3 - k * 0.23), 2.35 + k * 0.14, 0)
			# Missing voussoirs leave a crystal-stitched break in the arch.
			if k != 3: _add(at, Vector3(0.32, 0.28, 0.6), slate.lightened(0.08 * (k % 2)))
			_add(at + Vector3(0, 0, 0.32), Vector3(0.12, 0.25 + (k % 3) * 0.16, 0.12), ice if k % 2 else violet, true,
				{move = "pulse", s = 1.1, a = k * 0.4})
		for k in 4:
			var h := 0.5 + k * 0.18
			_add(Vector3(side * (1.55 + k * 0.18), h * 0.5, 0.25), Vector3(0.2, h, 0.2), violet if k % 2 else ice, true,
				{move = "pulse", s = 0.9, a = k})
		for k in 3:
			_add(Vector3(side * (1.7 + k * 0.25), 0.125, -0.3), Vector3(0.4, 0.25, 0.35), slate)
	for k in 3:
		_add(Vector3((k - 1) * 0.22, 3.25 + (k % 2) * 0.2, 0), Vector3(0.18, 0.35, 0.18), ice if k % 2 else violet, true,
			{move = "bob", h = 0.05, s = 0.7, a = k})


func _gate_lion(at: Vector3) -> void:
	var gold := Color("e5bd5c")
	_add(at + Vector3.UP * 0.125, Vector3(0.85, 0.25, 1.15), Color("c3a16c"))
	_add(at + Vector3(0, 0.6, 0), Vector3(0.5, 0.75, 0.7), gold)
	for side in [-1.0, 1.0]:
		_add(at + Vector3(side * 0.26, 0.38, 0.38), Vector3(0.22, 0.25, 0.6), gold)
		_add(at + Vector3(side * 0.23, 0.7, 0.25), Vector3(0.18, 0.65, 0.22), gold)
	for y in 3:
		_add(at + Vector3(0, 0.95 + y * 0.2, 0.16), Vector3(0.68 if y == 1 else 0.5, 0.2, 0.45), gold.darkened(0.18))
	_add(at + Vector3(0, 1.22, 0.4), Vector3(0.38, 0.35, 0.3), gold.lightened(0.15))
	_add(at + Vector3(0, 1.08, 0.57), Vector3(0.3, 0.12, 0.22), gold)
	for side in [-1.0, 1.0]:
		_add(at + Vector3(side * 0.11, 1.29, 0.57), Vector3.ONE * 0.055, Color("39bcb9"), true)


func _upright_lion_temple() -> void:
	var sand := Color("c3a16c")
	var gold := Color("e5bd5c")
	_gate_arch(sand)
	_gate_membrane([Color("238f9c"), Color("69dfcb")])
	for side in [-1.0, 1.0]:
		_gate_lion(Vector3(side * 1.95, 0, 0.3))
		for y in [0.35, 1.9]:
			_add(Vector3(side * 1.34, y, 0.28), Vector3(0.5, 0.1, 0.08), gold)
		for k in 5:
			var at := Vector3(side * 1.34, 0.6 + k * 0.25, 0.28)
			_add(at, Vector3(0.25, 0.045, 0.06), Color("304d88"))
			_add(at + Vector3(side * 0.07, 0.06, 0), Vector3(0.045, 0.12, 0.06), gold)
	# The sun seal over the turquoise opening.
	_add(Vector3(0, 3.15, 0.3), Vector3(0.7, 0.7, 0.15), gold)
	for k in 8:
		var a := TAU * k / 8.0
		_add(Vector3(cos(a) * 0.48, 3.15 + sin(a) * 0.48, 0.3), Vector3(0.17, 0.17, 0.14), gold)
	_add(Vector3(0, 3.15, 0.4), Vector3(0.25, 0.25, 0.06), Color("69dfcb"), true, {move = "pulse", s = 0.8, a = 0.0})


func _upright_lost_vaults() -> void:
	var marble := Color("e0dce5")
	var gold := Color("c7a85e")
	var violet := Color("ab6bea")
	_gate_membrane([Color("37204f"), violet], "square")
	for side in [-1.0, 1.0]:
		for y in 11:
			var at := Vector3(side * 1.36, 0.125 + y * 0.25, 0)
			_add(at, Vector3(0.55, 0.25, 0.65), marble.darkened(0.035 * (y % 3)))
			_add(at + Vector3(side * 0.21, 0, 0.34), Vector3(0.045, 0.25, 0.04), gold)
		for y in [0.2, 2.6]:
			_add(Vector3(side * 1.36, y, 0), Vector3(0.8, 0.15, 0.8), gold)
		_add(Vector3(side * 1.36, 2.85, 0), Vector3(0.85, 0.25, 0.85), marble)
	# The broken lintel visibly splits over the void, with two displaced halves.
	for side in [-1.0, 1.0]:
		for k in 4:
			var at := Vector3(side * (0.28 + k * 0.38), 3.0 + (0.1 if side > 0 else 0), 0)
			_add(at, Vector3(0.38, 0.4, 0.75), marble)
			_add(at + Vector3(0, 0.12, 0.39), Vector3(0.38, 0.055, 0.04), gold)
	# A black-violet fracture reaches from the split crown down through the sill.
	for k in 14:
		var at := Vector3(0.12 * sin(k * 1.7), 0.12 + k * 0.25, 0.15)
		_add(at, Vector3(0.25, 0.27, 0.08), Color("20152e"))
		_add(at + Vector3(0, 0, 0.06), Vector3(0.07, 0.26, 0.04), violet, true, {move = "pulse", s = 0.8, a = k * 0.18})
		if k % 4 == 0:
			_add(at + Vector3(0.18, 0.03, 0.06), Vector3(0.36, 0.045, 0.04), violet, true, {move = "pulse", s = 0.8, a = k * 0.18})
	for k in 7:
		_add(Vector3(0.1 * (k % 2), 0.045, 0.3 + k * 0.22), Vector3(0.08, 0.03, 0.25), violet, true,
			{move = "pulse", s = 0.8, a = k * 0.2})
