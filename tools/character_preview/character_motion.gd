extends Node3D
## One preview character: built from characters_next/<id>/rig.json and its
## .vox parts, holding its class's real starting weapon, and animated by hand
## (no clips): idle (a long, varied idle), walk, run and attack.
const ArmRig = preload("res://scripts/player_arm_rig.gd")
const UNIT := 1.8 / 16.0
const IDS := ["archer", "wizard", "priest", "alchemist", "merrow"]
const CapeCloth = preload("res://tools/character_preview/cape_cloth.gd")
const BevelMesher = preload("res://tools/character_preview/bevel_mesher.gd")
static var _materials := {}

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
var _weapon: Node3D
var _strings: Array[MeshInstance3D] = []
var _arrow: Node3D
var _flying_arrow: Node3D
var _mode_time := 0.0
var _last_mode := ""
var playback_speed := 1.0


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
	# Pinned close round the square neck, just above the shoulders: the cloth
	# lies across the shoulders and bends down over their edges. The back
	# mantle goes all the way round and is clasped under the chin; the
	# archer's from the front of the neck round the left to the back.
	var pins := {"back": [Vector3(-0.8, 11.4, -2.55), Vector3(-2.55, 11.4, -1.6), Vector3(-2.55, 11.4, 1.0),
				Vector3(-1.6, 11.4, 2.55), Vector3(1.6, 11.4, 2.55), Vector3(2.55, 11.4, 1.0),
				Vector3(2.55, 11.4, -1.6), Vector3(0.8, 11.4, -2.55)],
			"shoulder": [Vector3(-0.6, 11.4, -2.5), Vector3(-2.5, 11.4, -1.4), Vector3(-2.5, 11.4, 1.0),
				Vector3(-1.6, 11.4, 2.5), Vector3(0.6, 11.4, 2.5), Vector3(2.0, 11.2, 2.4)]}
	# What the cloth lies against: chest and arms (it can rest on their tops),
	# the neck, the hips, and the archer's quiver.
	var colliders := [[rig, _box(-3.2, 3.2, 5.0, 11.3, -2.2, 2.2), true], [rig, _box(-2.2, 2.2, 10.5, 12.3, -2.2, 2.2)],
			[rig, _box(-3.2, 3.2, 0.5, 5.0, -2.2, 2.2)],
			[nodes.arm_l, _box(-1.15, 1.15, -6.2, 0.7, -1.15, 1.15), true], [nodes.arm_r, _box(-1.15, 1.15, -6.2, 0.7, -1.15, 1.15), true]]
	if class_id == "archer": colliders.append([rig, _box(1.0, 3.0, 5.0, 12.0, 2.0, 4.0)])
	for style: String in data.capes:
		var cape := CapeCloth.new()
		cape.name = style.capitalize() + "Cape"
		add_child(cape)
		var image := Image.load_from_file(ProjectSettings.globalize_path(folder + str(data.capes[style].image)))
		var points := PackedVector3Array()
		for pin: Vector3 in pins[style]: points.append(pin * UNIT)
		cape.setup(rig, ImageTexture.create_from_image(image), points, colliders)
		if style == "back":  # the clasp where the two ends meet under the chin
			var clasp := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(1.6, 0.9, 0.6) * UNIT
			clasp.mesh = shape
			var metal := StandardMaterial3D.new()
			metal.albedo_color = Color8(220, 184, 98)
			metal.metallic = 0.6
			metal.roughness = 0.45
			clasp.material_override = metal
			clasp.position = Vector3(0, 11.2, -2.6) * UNIT
			clasp.name = "Clasp"
			rig.add_child(clasp)
			cape.set_meta("clasp", clasp)
		_capes[style] = cape
	# The archer wears the mantle over one shoulder; the others across the back.
	set_cape("shoulder" if class_id == "archer" else "back")


## A box in voxels (min x, max x, min y, max y, min z, max z), in metres.
func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> AABB:
	return AABB(Vector3(x0, y0, z0) * UNIT, Vector3(x1 - x0, y1 - y0, z1 - z0) * UNIT)


func set_cape(style: String) -> void:
	cape_style = style
	for key: String in _capes: (_capes[key] as Node3D).visible = key == style
	if _capes.has("back") and (_capes.back as Node3D).has_meta("clasp"): ((_capes.back as Node3D).get_meta("clasp") as Node3D).visible = style == "back"
	(nodes.body as Node3D).visible = style == "back"
	(nodes.body_shoulder as Node3D).visible = style == "shoulder"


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
		var mesh := BevelMesher.load_mesh(path)
		if mesh == null or mesh.get_surface_count() == 0:
			push_warning("Could not read %s (save it as a MagicaVoxel .vox)" % path)
			continue
		var geometry := MeshInstance3D.new()
		geometry.mesh = mesh
		# An edited file may have moved its origin (see BevelMesher.edit_offset).
		geometry.position = Vector3(BevelMesher.edit_offset(path, folder + "reference/" + part + suffix + ".vox"))
		geometry.material_override = _material(suffix != "")
		holder.add_child(geometry)
	# Tiny geometric clearance between independently moving parts prevents
	# coincident faces at cuffs, knees and the neck from fighting for depth.
	# Scale both the solid and glowing voxels together about the part centre.
	var bounds := AABB()
	var first := true
	for child in holder.get_children():
		var geometry := child as MeshInstance3D
		bounds = geometry.mesh.get_aabb() if first else bounds.merge(geometry.mesh.get_aabb())
		first = false
	const CLEARANCE := 0.008
	holder.position += bounds.get_center() * holder.scale * CLEARANCE
	holder.scale *= 1.0 - CLEARANCE


## Rounded-edge voxel material (character_voxel.gdshader); `glow` lights it.
static func _material(glow: bool) -> ShaderMaterial:
	if not _materials.has(glow):
		var material := ShaderMaterial.new()
		material.shader = preload("res://tools/character_preview/character_voxel.gdshader")
		material.set_shader_parameter("glow_strength", 1.6 if glow else 0.0)
		_materials[glow] = material
	return _materials[glow]


## The class's grade 1 weapon, from the same files, scale and offset the game
## uses (EquipmentAppearance.apply).
func _hold_weapon() -> void:
	var weapon: Item = PlayerClasses.gear_item(class_id, "weapon", 1)
	var socket := Node3D.new()
	_weapon = socket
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
		var material := StandardMaterial3D.new()
		material.albedo_color = Color8(224, 222, 210)
		for i in 2:
			var string := MeshInstance3D.new()
			var line := BoxMesh.new()
			line.size = Vector3(0.014, 1, 0.014)
			string.mesh = line
			string.material_override = material
			socket.add_child(string)
			_strings.append(string)
		_arrow = _make_arrow(socket)
		_flying_arrow = _make_arrow(self)


func _make_arrow(parent: Node3D) -> Node3D:
	var arrow := Node3D.new()
	parent.add_child(arrow)
	var art := MeshInstance3D.new()
	art.mesh = VoxModel.load_mesh("res://characters/archer/arrow.vox")
	art.material_override = VoxModel.material()
	art.scale = Vector3.ONE * UNIT
	# The source arrow runs along voxel X, which the importer maps to Z.
	art.position = Vector3(-1.5, -1.5, -8) * UNIT
	arrow.add_child(art)
	arrow.visible = false
	return arrow


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	delta *= playback_speed
	if _last_mode != mode:
		_mode_time = 0.0
		_last_mode = mode
	_mode_time += delta
	_t += delta
	var target := {"walk": 1.0, "run": 1.8}.get(mode, 0.0) as float
	_speed = move_toward(_speed, target, delta * 2.5)
	var walk := clampf(_speed, 0.0, 1.0)
	var run := clampf(_speed - 1.0, 0.0, 0.8) / 0.8
	_phase += delta * TAU * lerpf(0.95, 1.45, run) * walk
	_pose(walk, run)
	var cape := _capes.get(cape_style) as CapeCloth
	if cape:
		cape.velocity = Vector3(0, 0, -(1.1 * walk + 1.4 * run))  # walking toward -Z, in place
		cape.step(delta)


func _pose(walk: float, run: float) -> void:
	var s := sin(_phase)
	var t := _t + _offset
	var robe := class_id in ["wizard", "priest"]
	var stride := deg_to_rad(lerpf(20.0, 32.0, run) * (0.55 if robe else 1.0)) * walk
	# Body: lowest with the feet apart, highest as the legs pass (twice a
	# stride), a small lean into the walk, a hint of sway; the head stays level.
	var breath := sin(t * 1.6) * (1.0 - walk)
	var rise := 0.5 + 0.5 * cos(_phase * 2.0)
	rig.position = Vector3(0, rise * lerpf(0.012, 0.03, run) * walk + breath * 0.004, 0)
	rig.rotation = Vector3(-deg_to_rad(3.0 + 7.0 * run) * walk, s * deg_to_rad(2.0) * walk, s * deg_to_rad(1.0) * walk)
	var idle := _idle(t) if walk < 0.99 and mode != "attack" else {}
	if not idle.is_empty():
		rig.rotation.z += idle.roll * (1.0 - walk)
		rig.position.x = idle.shift * (1.0 - walk)
	_leg("l", _phase, stride, walk, run)
	_leg("r", _phase + PI, stride, walk, run)
	# Arms: the free arm swings against the legs; the weapon arm holds the
	# shaft out to the side, tilted away from the head and hat.
	var attack := _attack_curve(_mode_time) if mode == "attack" else 0.0
	_arm(nodes.arm_l, -s * stride * 0.7 + breath * 0.02, deg_to_rad(14.0 + maxf(0.0, -s) * 16.0 * walk + 18.0 * run), 0.0, -deg_to_rad(7.0), 0.0)
	_arm(nodes.arm_r, deg_to_rad(30.0) + s * deg_to_rad(5.0) * walk,
			deg_to_rad(45.0), 0.0, deg_to_rad(16.0), deg_to_rad(-12.0))
	if class_id == "archer":
		_bow_pose(mode == "attack")
	elif class_id == "merrow" and mode == "attack":
		_trident_pose()
	elif mode == "attack":
		_arm(nodes.arm_r, lerpf(deg_to_rad(30.0), deg_to_rad(86.0), attack),
				lerpf(deg_to_rad(55.0), deg_to_rad(12.0), attack), deg_to_rad(-40.0) * attack,
				deg_to_rad(16.0) * (1.0 - attack), deg_to_rad(-12.0) * (1.0 - attack))
		rig.rotation.y -= attack * 0.12
	# Head: settles into each step; when standing, the idle's glances.
	var head := nodes.head as Node3D
	# Level: undo the body's lean, sway and twist so the head rides smoothly.
	head.rotation = Vector3(-rig.rotation.x * 0.6 + sin(_phase * 2.0) * deg_to_rad(0.8) * walk, -rig.rotation.y, -rig.rotation.z)
	if not idle.is_empty():
		head.rotation.y = idle.yaw * (1.0 - walk)
		head.rotation.x += idle.pitch * (1.0 - walk)
	# Hat: bobs a little and its tip trails behind, swinging with the steps.
	if nodes.has("hat"):
		var hat := nodes.hat as Node3D
		hat.position = _rest.hat  # sits on the head; only its tip lags
		hat.rotation.x = cos(_phase * 2.0) * deg_to_rad(3.0) * walk
		var tip := nodes.hat_tip as Node3D
		tip.rotation = Vector3(deg_to_rad(10.0 + 8.0 * run) * walk + sin(_phase * 2.0 - 0.9) * deg_to_rad(9.0) * walk + sin(t * 1.3) * deg_to_rad(3.0),
				0.0, sin(_phase - 0.6) * deg_to_rad(8.0) * walk)


## Sagittal two-bone leg: the planted foot tracks the floor while the
## returning foot lifts, with the knee always bending forward.
func _leg(side: String, phase: float, stride: float, walk: float, run: float) -> void:
	var thigh := nodes["leg_" + side] as Node3D
	var shin := nodes["shin_" + side] as Node3D
	var swing := maxf(0.0, cos(phase))
	var z := -sin(phase) * sin(stride) * 6.0 * UNIT
	var lift := swing * swing * lerpf(0.045, 0.085, run) * walk
	var hip: Vector3 = rig.transform * _rest["leg_" + side]
	var ground := Vector3(hip.x, lift + 0.004, z)
	var target := rig.transform.affine_inverse() * ground - thigh.position
	var length := 3.0 * UNIT
	var distance := clampf(Vector2(target.y, target.z).length(), 0.01, length * 2.0 - 0.0001)
	var bend := acos(clampf(distance / (2.0 * length), 0.0, 1.0))
	thigh.rotation.x = atan2(-target.z, -target.y) + bend
	shin.rotation.x = -2.0 * bend


func _bow_pose(shooting: bool) -> void:
	var c := fmod(_mode_time, 1.0)
	var raise_bow := smoothstep(0.0, 0.18, c) * (1.0 - smoothstep(0.78, 1.0, c)) if shooting else 0.0
	var draw := smoothstep(0.18, 0.53, c) * (1.0 - smoothstep(0.56, 0.60, c)) if shooting else 0.0
	var target := Vector3(4.5, 6.8, -2.0).lerp(Vector3(0.3, 10.0, -4.0), raise_bow) * UNIT
	ArmRig.reach(nodes.arm_r, target, Vector3(1, -0.5, 0))
	var nock := Vector3(0, 0, 1.6 + draw * 2.0) * UNIT
	var hand_target := rig.to_local(_weapon.to_global(nock)) - ArmRig.GRIP
	# The free arm keeps the same walk and idle as everyone's until it draws.
	if raise_bow > 0.001:
		var free_hand := rig.to_local((nodes.hand_l as Node3D).global_position)
		ArmRig.reach(nodes.arm_l, free_hand.lerp(hand_target, raise_bow), Vector3(-0.4, -0.25, -1))
	_string_segment(_strings[0], Vector3(0, 6.0, 1.6) * UNIT, nock)
	_string_segment(_strings[1], nock, Vector3(0, -6.0, 1.6) * UNIT)
	_arrow.position = nock
	_arrow.visible = shooting and c >= 0.12 and c < 0.56
	_flying_arrow.visible = shooting and c >= 0.56 and c < 0.86
	if _flying_arrow.visible:
		# Start at the drawn string, then fly along the character's aim.
		var origin := _weapon.to_global(Vector3(0, 0, 3.6) * UNIT)
		_flying_arrow.global_transform = Transform3D(rig.global_basis, origin)
		_flying_arrow.position.z -= (c - 0.56) * 13.0


func _string_segment(segment: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var offset := end - start
	segment.position = (start + end) * 0.5
	segment.basis = Basis(Quaternion(Vector3.UP, offset.normalized()))
	segment.scale.y = offset.length()


func _trident_pose() -> void:
	var c := fmod(_mode_time, 0.85)
	var level := smoothstep(0.0, 0.20, c) * (1.0 - smoothstep(0.62, 0.85, c))
	var jab := smoothstep(0.25, 0.34, c) * (1.0 - smoothstep(0.39, 0.61, c))
	# Lower to the hip, draw back, then drive the point straight forward.
	var target := Vector3(4.2, 7.0, -1.0).lerp(Vector3(3.0, 7.2, 1.0 - jab * 4.7), level) * UNIT
	ArmRig.reach(nodes.arm_r, target, Vector3(0.8, -0.5, 0))
	(nodes.hand_r as Node3D).basis *= Basis(Vector3.RIGHT, -PI * 0.5 * level)
	rig.position.z -= jab * 0.13
	rig.rotation.x -= jab * 0.09
	rig.rotation.y -= jab * 0.16
	_arm(nodes.arm_l, deg_to_rad(25.0 + jab * 25.0), deg_to_rad(50.0), 0.0, deg_to_rad(-16.0), 0.0)


## The long idle: a 24 s loop of small things people do while waiting.
func _idle(t: float) -> Dictionary:
	var c := fmod(t, 24.0)
	if mode == "look_around": c = 3.5 + fmod(_mode_time, 7.0)
	if mode == "look_down": c = 10.5 + fmod(_mode_time, 5.0)
	var left := _hold(c, 4.0, 6.5) * deg_to_rad(35.0)
	var right := _hold(c, 7.5, 9.5) * deg_to_rad(-30.0)
	var down := _hold(c, 11.0, 14.5) * deg_to_rad(-24.0)  # at the feet
	var up := _hold(c, 19.5, 21.5) * deg_to_rad(10.0)     # up at the sky
	var shift := _hold(c, 15.0, 18.5)
	return {yaw = left + right, pitch = down + up, roll = shift * deg_to_rad(2.5), shift = shift * 0.02}


## 0 outside [a, b], easing in and out over half a second at each end.
func _hold(c: float, a: float, b: float) -> float:
	return smoothstep(a, a + 0.6, c) * (1.0 - smoothstep(b - 0.6, b, c))


## Quick cast: brief anticipation, decisive strike, then recovery.
func _attack_curve(t: float) -> float:
	var c := fmod(t, 0.8)
	if c < 0.2: return smoothstep(0.0, 0.2, c) * 0.35
	if c < 0.28: return lerpf(0.35, 1.0, smoothstep(0.2, 0.28, c))
	return 1.0 - smoothstep(0.36, 0.72, c)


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


## Sample a pose with fixed steps so scrubbing also settles the cloth.
func seek(time: float) -> void:
	_t = 0.0
	_mode_time = 0.0
	_phase = 0.0
	_speed = 0.0
	_last_mode = mode
	var speed := playback_speed
	playback_speed = 1.0
	rig.transform = Transform3D.IDENTITY
	advance(0.0)
	for cape: CapeCloth in _capes.values(): cape.reset()
	var remaining := time
	while remaining > 0.00001:
		var step := minf(remaining, 1.0 / 60.0)
		advance(step)
		remaining -= step
	playback_speed = speed
