class_name RaidWard
extends Node3D
## A raid ward (RaidSites `ward`): what keeps watch in each place. Built from voxel
## blocks; its live part glows, flickers and lights the floor until someone puts it out.
##   manor        Sentry Candle   an iron candelabra, three flames
##   maze         Watcher Idol    a carved owl post with two staring eyes
##   fortress     Beacon Fire     a stone brazier with a tall fire
##   catacombs    Bone Chime      a bone frame of hanging, swaying chimes
##   observatory  Star Seal       a pedestal with a slowly turning star above it
const V := 0.1  # one voxel block

var style := "manor"
var color := Color.WHITE
var target: InteractionTarget
var burning := true
var _live: Array[Node3D] = []  # flames, eyes, chimes, the star
var _sway: Array[Node3D] = []
var _light := OmniLight3D.new()
var _t := randf() * 10.0
static var _mats := {}


func _ready() -> void:
	match style:
		"maze": _idol()
		"fortress": _brazier()
		"catacombs": _chimes()
		"observatory": _seal()
		_: _candles()
	_light.light_color = color
	_light.light_energy = 1.6
	_light.omni_range = 7.0
	_light.shadow_enabled = false
	_light.position.y = 1.6
	add_child(_light)


func put_out(animated: bool) -> void:
	if not burning: return
	burning = false
	if target: target.enabled = false
	for part in _live:
		if not is_instance_valid(part): continue
		if animated:
			var tween := create_tween()
			tween.tween_property(part, "scale", Vector3.ONE * 0.01, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tween.tween_callback(part.hide)
		else:
			part.hide()
	if animated:
		var tween := create_tween()
		tween.tween_property(_light, "light_energy", 0.0, 0.6)
		_puff()
	else:
		_light.light_energy = 0.0


func _process(delta: float) -> void:
	_t += delta
	if not burning: return
	_light.light_energy = 1.6 * (0.85 + 0.15 * sin(_t * 7.3) * sin(_t * 3.1))
	for i in _live.size():
		var part := _live[i]
		if style == "observatory":
			part.rotation.y = _t * 0.6
			part.position.y = 2.1 + sin(_t * 1.4) * 0.08
		elif style in ["manor", "fortress"]:
			part.scale = Vector3(1.0, 0.88 + 0.16 * absf(sin(_t * 9.0 + i * 1.7)), 1.0)
	for i in _sway.size():
		_sway[i].rotation.z = sin(_t * 1.6 + i * 0.9) * 0.18


# --- Shapes --------------------------------------------------------------------

static func _mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var key := "%s:%.2f" % [c.to_html(), glow]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m


func _box(parent: Node3D, at: Vector3, size: Vector3, c: Color, glow := 0.0) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _mat(c, glow)
	mesh.position = at
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if glow > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mesh)
	return mesh


func _flame(at: Vector3, size: float) -> Node3D:
	var flame := Node3D.new()
	flame.position = at
	add_child(flame)
	_box(flame, Vector3(0, size * 0.5, 0), Vector3(size * 0.7, size, size * 0.7), Color("ffb347"), 3.0)
	_box(flame, Vector3(0, size * 0.35, 0), Vector3(size * 0.4, size * 0.55, size * 0.4), Color("fff0b0"), 4.0)
	_live.append(flame)
	return flame


func _candles() -> void:
	var iron := Color("2a2626")
	_box(self, Vector3(0, 0.05, 0), Vector3(0.6, 0.1, 0.6), iron)
	_box(self, Vector3(0, 0.75, 0), Vector3(0.1, 1.4, 0.1), iron)
	_box(self, Vector3(0, 1.45, 0), Vector3(0.9, 0.08, 0.08), iron)
	for x in [-0.4, 0.0, 0.4]:
		var h := 1.7 if x == 0.0 else 1.55
		_box(self, Vector3(x, h - 0.1, 0), Vector3(0.12, 0.2 + (0.15 if x == 0.0 else 0.0), 0.12), Color("efe6d0"))
		_flame(Vector3(x, h + (0.08 if x == 0.0 else 0.0), 0), 0.16)


func _idol() -> void:
	var wood := Color("5a4128")
	var dark := Color("3a2a1a")
	_box(self, Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 0.5), wood)
	_box(self, Vector3(0, 1.45, 0), Vector3(0.8, 0.6, 0.6), wood)
	_box(self, Vector3(-0.28, 1.85, 0), Vector3(0.14, 0.22, 0.14), dark)
	_box(self, Vector3(0.28, 1.85, 0), Vector3(0.14, 0.22, 0.14), dark)
	_box(self, Vector3(0, 1.3, -0.32), Vector3(0.12, 0.14, 0.1), Color("c89a3a"))
	for x in [-0.18, 0.18]:
		_box(self, Vector3(x, 1.52, -0.31), Vector3(0.2, 0.2, 0.04), Color("1a140c"))
		var eye := _box(self, Vector3(x, 1.52, -0.34), Vector3(0.12, 0.12, 0.04), color, 4.0)
		_live.append(eye)
	_box(self, Vector3(0, 0.08, 0), Vector3(0.9, 0.16, 0.9), Color("4a4a3a"))


func _brazier() -> void:
	var stone := Color("5a6470")
	_box(self, Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.9), stone)
	_box(self, Vector3(0, 0.75, 0), Vector3(0.5, 0.3, 0.5), stone.darkened(0.2))
	_box(self, Vector3(0, 1.0, 0), Vector3(1.2, 0.2, 1.2), stone)
	_box(self, Vector3(0, 1.12, 0), Vector3(0.9, 0.06, 0.9), Color("201810"))
	_flame(Vector3(0, 1.12, 0), 0.55)
	_flame(Vector3(0.22, 1.12, 0.12), 0.32)
	_flame(Vector3(-0.2, 1.12, -0.14), 0.36)


func _chimes() -> void:
	var bone := Color("d8d0b8")
	_box(self, Vector3(-0.6, 1.1, 0), Vector3(0.12, 2.2, 0.12), bone)
	_box(self, Vector3(0.6, 1.1, 0), Vector3(0.12, 2.2, 0.12), bone)
	_box(self, Vector3(0, 2.2, 0), Vector3(1.4, 0.12, 0.14), bone)
	_box(self, Vector3(0, 2.32, 0), Vector3(0.26, 0.22, 0.24), bone.darkened(0.15))
	for i in 5:
		var hang := Node3D.new()
		hang.position = Vector3(-0.44 + i * 0.22, 2.14, 0)
		add_child(hang)
		var length := 0.5 + 0.18 * float(i % 3)
		_box(hang, Vector3(0, -length * 0.5, 0), Vector3(0.02, length, 0.02), Color("6a6050"))
		var chime := _box(hang, Vector3(0, -length - 0.12, 0), Vector3(0.08, 0.24, 0.08), color, 1.6)
		_box(hang, Vector3(0, -length - 0.12, 0), Vector3(0.1, 0.18, 0.06), bone)
		_live.append(chime)
		_sway.append(hang)


func _seal() -> void:
	var marble := Color("d8d4e4")
	_box(self, Vector3(0, 0.45, 0), Vector3(0.6, 0.9, 0.6), marble)
	_box(self, Vector3(0, 0.95, 0), Vector3(0.85, 0.1, 0.85), marble.darkened(0.15))
	_box(self, Vector3(0, 0.05, 0), Vector3(0.9, 0.1, 0.9), marble.darkened(0.2))
	var star := Node3D.new()
	star.position = Vector3(0, 2.1, 0)
	add_child(star)
	_box(star, Vector3.ZERO, Vector3(0.18, 0.18, 0.18), Color.WHITE, 4.0)
	for k in 4:
		var a := TAU * k / 4.0
		var arm := _box(star, Vector3(cos(a), 0, sin(a)) * 0.28, Vector3(0.3, 0.06, 0.06), color, 3.0)
		arm.rotation.y = -a
	var ring := _box(star, Vector3(0, 0, 0), Vector3(0.9, 0.03, 0.03), color, 2.0)
	ring.rotation.z = 0.5
	_live.append(star)


## A puff of grey smoke voxels when it goes out.
func _puff() -> void:
	for i in 10:
		var bit := _box(self, Vector3(randf_range(-0.2, 0.2), 1.4 + randf() * 0.4, randf_range(-0.2, 0.2)),
			Vector3.ONE * randf_range(0.06, 0.12), Color(0.55, 0.55, 0.58, 1.0))
		var tween := create_tween().set_parallel()
		tween.tween_property(bit, "position", bit.position + Vector3(randf_range(-0.5, 0.5), randf_range(0.6, 1.4), randf_range(-0.5, 0.5)), 1.4)
		tween.tween_property(bit, "scale", Vector3.ONE * 0.01, 1.4)
		tween.chain().tween_callback(bit.queue_free)
