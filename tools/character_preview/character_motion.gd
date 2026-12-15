extends Node3D
## One preview character: built from characters_next/<id>/rig.json and its
## .vox parts, holding its class's real starting weapon, and animated by hand
## (no clips): idle (a long, varied idle), walk, run and attack.
const UNIT := 1.8 / 16.0
const IDS := ["archer", "wizard", "priest", "alchemist", "merrow"]
const CapeCloth = preload("res://tools/character_preview/cape_cloth.gd")

var class_id := ""
var mode := "idle"
var nodes := {}
var rig := Node3D.new()
var _t := 0.0
var _phase := 0.0
var _speed := 0.0  # 0 standing, 1 walking, 1.8 running (eased)
var _offset := 0.0
var _rest := {}
var cape_style := "back"
var _capes := {}


func build(id: String) -> void:
	class_id = id
	name = id.capitalize()
	_offset = IDS.find(id) * 3.7
	var folder := "res://characters_next/%s/" % id
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "rig.json"))
	rig.name = "Rig"
	add_child(rig)
	for key: String in data.limbs:
		var info: Dictionary = data.limbs[key]
		var pivot := Node3D.new()
		pivot.name = str(info.get("name", key.to_pascal_case()))
		pivot.position = _vec(info.pivot) * UNIT
		var parent: Node3D = nodes[str(info.parent)] if info.has("parent") else rig
		parent.add_child(pivot)
		nodes[key] = pivot
		_add_part(pivot, folder, str(info.part), data.parts[str(info.part)], info)
	for key: String in nodes: _rest[key] = (nodes[key] as Node3D).position
	_hold_weapon()
	# Cloth capes: across the back from the yoke, or over the left shoulder.
	var hip := 6.0
	var ends := {"back": [Vector3(-4.5, hip + 5.6, 4.2), Vector3(4.5, hip + 5.6, 4.2)],
			"shoulder": [Vector3(-5.6, hip + 6.2, -2.2), Vector3(2.6, hip + 5.2, 4.4)]}
	for style: String in data.capes:
		var cape := CapeCloth.new()
		cape.name = style.capitalize() + "Cape"
		add_child(cape)
		var image := Image.load_from_file(ProjectSettings.globalize_path(folder + str(data.capes[style].image)))
		cape.setup(rig, ImageTexture.create_from_image(image), ends[style][0] * UNIT, ends[style][1] * UNIT)
		_capes[style] = cape
	set_cape(cape_style)


func set_cape(style: String) -> void:
	cape_style = style
	for key: String in _capes: (_capes[key] as Node3D).visible = key == style
	if nodes.has("yoke"): (nodes.yoke as Node3D).visible = style == "back"
	if nodes.has("shoulder_yoke"): (nodes.shoulder_yoke as Node3D).visible = style == "shoulder"


func _add_part(parent: Node3D, folder: String, part: String, frame: Dictionary, info: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = part.to_pascal_case() + "Art"
	var mesh_scale := _vec(info.get("mesh_scale", [1, 1, 1]))
	holder.position = (_vec(frame.frame_min) * mesh_scale + _vec(info.get("mesh_offset", [0, 0, 0]))) * UNIT
	holder.scale = mesh_scale * UNIT
	parent.add_child(holder)
	for suffix: String in ["", "_glow"]:
		var path := folder + part + suffix + ".vox"
		if not FileAccess.file_exists(path): continue
		var geometry := MeshInstance3D.new()
		geometry.mesh = VoxModel.load_mesh(path)
		if suffix == "":
			geometry.material_override = VoxModel.material()
		else:
			var glow := ShaderMaterial.new()
			glow.shader = preload("res://shaders/voxel_model.gdshader")
			glow.set_shader_parameter("glow_strength", 1.6)
			geometry.material_override = glow
		holder.add_child(geometry)


## The class's grade 1 weapon, from the same files, scale and offset the game
## uses (EquipmentAppearance.apply).
func _hold_weapon() -> void:
	var weapon: Item = PlayerClasses.gear_item(class_id, "weapon", 1)
	var socket := Node3D.new()
	socket.name = "Bow" if class_id == "archer" else "Staff"
	socket.position = Vector3(0, 0, -1) * UNIT
	(nodes.hand_r as Node3D).add_child(socket)
	var profile: Dictionary = EquipmentAppearance.profiles()[weapon.id]
	for suffix: String in (["", "_glow"] if profile.glow else [""]):
		var art := MeshInstance3D.new()
		art.mesh = VoxModel.load_mesh("res://characters/equipment/%s%s.vox" % [weapon.id, suffix])
		art.material_override = EquipmentAppearance.accent_material() if suffix != "" else VoxModel.material()
		art.scale = Vector3(profile.scale[0], profile.scale[1], profile.scale[2]) * UNIT
		art.position = Vector3(profile.offset[0], profile.offset[1], profile.offset[2]) * UNIT
		socket.add_child(art)
	if class_id == "archer":
		var string := MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(0.02, 12.5 * UNIT, 0.02)
		string.mesh = line
		var material := StandardMaterial3D.new()
		material.albedo_color = Color8(224, 222, 210)
		string.material_override = material
		string.position = Vector3(0, 0, 1.6) * UNIT
		socket.add_child(string)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_t += delta
	var target := {"walk": 1.0, "run": 1.8}.get(mode, 0.0) as float
	_speed = move_toward(_speed, target, delta * 2.5)
	var walk := clampf(_speed, 0.0, 1.0)
	var run := clampf(_speed - 1.0, 0.0, 0.8) / 0.8
	_phase += delta * TAU * lerpf(0.95, 1.45, run) * walk
	_pose(walk, run)
	var cape := _capes.get(cape_style) as CapeCloth
	if cape:
		cape.velocity = Vector3(0, 0, -(2.4 * walk + 2.6 * run))  # walking toward -Z, in place
		cape.step(delta)


func _pose(walk: float, run: float) -> void:
	var s := sin(_phase)
	var t := _t + _offset
	var robe := class_id in ["wizard", "priest"]
	var stride := deg_to_rad(lerpf(22.0, 34.0, run) * (0.6 if robe else 1.0)) * walk
	# Body: bob on every step, lean into the walk, roll and twist with the stride.
	var breath := sin(t * 1.6) * (1.0 - walk)
	rig.position.y = absf(s) * lerpf(0.035, 0.06, run) * walk + breath * 0.006
	rig.rotation = Vector3(-deg_to_rad(4.0 + 7.0 * run) * walk, sin(_phase) * deg_to_rad(4.0) * walk, s * deg_to_rad(3.0) * walk)
	var idle := _idle(t) if walk < 0.99 else {}
	if not idle.is_empty():
		rig.rotation.z += idle.roll * (1.0 - walk)
		rig.position.x = idle.shift * (1.0 - walk)
	(nodes.leg_l as Node3D).rotation.x = s * stride
	(nodes.leg_r as Node3D).rotation.x = -s * stride
	# Arms: the free arm swings against the legs; the weapon arm holds the
	# shaft out to the side, tilted away from the head and hat.
	var attack := _attack_curve(t) if mode == "attack" else 0.0
	_arm(nodes.arm_l, -s * stride * 0.85 + breath * 0.02, deg_to_rad(18.0 + absf(s) * 14.0 * walk), 0.0, -deg_to_rad(9.0), 0.0)
	if class_id == "archer":
		_arm(nodes.arm_r, lerpf(deg_to_rad(18.0) + s * stride * 0.3, deg_to_rad(80.0), attack), lerpf(deg_to_rad(28.0), deg_to_rad(4.0), attack),
				lerpf(0.0, deg_to_rad(-70.0), attack), deg_to_rad(10.0), deg_to_rad(-6.0))
		if attack > 0.0: _arm(nodes.arm_l, deg_to_rad(70.0) * attack, deg_to_rad(95.0) * attack, 0.0, -deg_to_rad(9.0), 0.0)
	else:
		_arm(nodes.arm_r, lerpf(deg_to_rad(30.0) + s * deg_to_rad(5.0) * walk, deg_to_rad(88.0), attack),
				lerpf(deg_to_rad(55.0), deg_to_rad(6.0), attack), lerpf(0.0, deg_to_rad(-35.0), attack),
				deg_to_rad(20.0) * (1.0 - attack), deg_to_rad(-16.0) * (1.0 - attack))
	# Head: settles into each step; when standing, the idle's glances.
	var head := nodes.head as Node3D
	head.rotation = Vector3(sin(_phase * 2.0) * deg_to_rad(2.0) * walk, 0.0, -rig.rotation.z * 0.6)
	if not idle.is_empty():
		head.rotation.y = idle.yaw * (1.0 - walk)
		head.rotation.x += idle.pitch * (1.0 - walk)
	# Hat: bobs a little and its tip trails behind, swinging with the steps.
	if nodes.has("hat"):
		var hat := nodes.hat as Node3D
		hat.position = _rest.hat + Vector3(0, absf(sin(_phase - 0.5)) * 0.022 * walk, 0)
		hat.rotation.x = cos(_phase * 2.0) * deg_to_rad(3.0) * walk
		var tip := nodes.hat_tip as Node3D
		tip.rotation = Vector3(deg_to_rad(10.0 + 8.0 * run) * walk + sin(_phase * 2.0 - 0.9) * deg_to_rad(9.0) * walk + sin(t * 1.3) * deg_to_rad(3.0),
				0.0, sin(_phase - 0.6) * deg_to_rad(8.0) * walk)


## The long idle: a 24 s loop of small things people do while waiting.
func _idle(t: float) -> Dictionary:
	var c := fmod(t, 24.0)
	var left := _hold(c, 4.0, 6.5) * deg_to_rad(35.0)
	var right := _hold(c, 7.5, 9.5) * deg_to_rad(-30.0)
	var down := _hold(c, 11.0, 14.5) * deg_to_rad(-24.0)  # at the feet
	var up := _hold(c, 19.5, 21.5) * deg_to_rad(10.0)     # up at the sky
	var shift := _hold(c, 15.0, 18.5)
	return {yaw = left + right, pitch = down + up, roll = shift * deg_to_rad(2.5), shift = shift * 0.02}


## 0 outside [a, b], easing in and out over half a second at each end.
func _hold(c: float, a: float, b: float) -> float:
	return smoothstep(a, a + 0.6, c) * (1.0 - smoothstep(b - 0.6, b, c))


## A cast every 1.6 s: wind up, strike, recover.
func _attack_curve(t: float) -> float:
	var c := fmod(t, 1.6)
	if c < 0.45: return smoothstep(0.0, 0.45, c) * 0.55
	if c < 0.6: return lerpf(0.55, 1.0, smoothstep(0.45, 0.6, c))
	return 1.0 - smoothstep(0.75, 1.4, c)


## Shoulder pitch and spread, elbow bend; the wrist undoes the arm so the hand
## (and its shaft) stays upright, then adds its own pitch and roll.
func _arm(arm: Node3D, shoulder: float, elbow: float, wrist_pitch: float, spread: float, roll: float) -> void:
	var forearm := arm.get_child(1) as Node3D if arm.get_child(0).name.ends_with("Art") else arm.get_child(0) as Node3D
	for child in arm.get_children():
		if child.name.begins_with("Forearm"): forearm = child
	var hand: Node3D
	for child in forearm.get_children():
		if child.name.ends_with("Hand"): hand = child
	arm.rotation = Vector3(shoulder, 0, spread)
	forearm.rotation = Vector3(elbow, 0, 0)
	hand.basis = (arm.basis * forearm.basis).inverse() * Basis(Vector3.RIGHT, wrist_pitch) * Basis(Vector3.BACK, roll)


func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
