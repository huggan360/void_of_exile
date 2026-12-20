class_name HeroModel
extends Node3D
## A player character, built from characters/<class>/ (one .vox per rig part,
## rig.json, palette.json and its mantle's pixel image; made by
## tools/character_preview/make_characters_next.py and editable in a voxel
## editor). Faces -Z, +X is the right hand. The same model the character
## preview (tools/character_preview/preview.tscn) shows.
##
## The game drives it like the old models: animate(move_ratio, delta) every
## frame, `hold` (0..1) while a shot winds up or is charged, play_shot() when
## it leaves, set_equipment(weapon, armor). The walk keeps step with the move
## speed; after IDLE_AFTER seconds standing still the long idle fades in
## (glances, a look at the feet, a shift of weight). `run_blend` (films, the
## preview) turns the walk into a run. Parts are meshed with the terrain's
## rounded edges (HeroMesher); the mantle is cloth (HeroCape).
const ArmRig = preload("res://scripts/player_arm_rig.gd")
const UNIT := 1.8 / 16.0
const IDS := ["archer", "wizard", "priest", "alchemist", "merrow"]
const STRIDE_RATE := 11.0   # preview: stride phase (rad/s) at full speed
const MAX_STRIDE_RATE := 20.0  # game: the stride follows the ground covered, up to this
const CADENCE := 0.8           # of the rate that keeps the feet planted: a calmer run
const SHOT_TIME := 0.3      # release / strike and recovery after play_shot()
const AIM_KEEP := 1.0       # the weapon stays up this long after a shot (redrawn between shots)
const IDLE_AFTER := 5.0     # seconds standing still before the long idle
const CAPE_RANGE := 32.0    # mantles further than this (along the ground) from the camera hold still (cost)

var class_id := ""
## 0..1: how far a shot is wound up, drawn or charged (Player sets it).
var hold := 0.0
## 0 walk .. 1 run. The game runs whenever the character moves at pace; films
## and the preview set it.
var run_blend := 0.0
## 0 standing .. 1 crouched low (sneaking in raids): hips drop, knees bend, the back leans in.
var crouch := 0.0
var _crouch := 0.0
## The preview walks in place: the air its mantle feels (model space). INF:
## worked out from how the model actually moves.
var demo_velocity := Vector3.INF
## Preview: hold the long idle at this point of its loop (seconds), or < 0.
var idle_override := -1.0
var cape_style := ""
## Space gear on (SpaceHelmet's jetpack): no mantle, no quiver.
var jetpack := false
var nodes := {}
var rig := Node3D.new()

var _armed := true
var _built := false
var _rest := {}
var _capes := {}
var _clasp: Node3D  # the back mantle's two shoulder clasps
var _socket: Node3D
var _strings: Array[MeshInstance3D] = []
var _nocked: Node3D
var _time := 0.0
var _phase := 0.0
var _walk := 0.0
var _still := 0.0
var _idle_weight := 0.0
var _idle_time := 0.0
var _shot := 0.0
var _since_shot := 99.0
var _last_position := Vector3.INF
var _velocity := Vector3.ZERO   # model space, from how the model moved
var _ground_speed := 0.0
var _teleported := false
var _cape_check := 0.0
var _cape_near := true
## Thigh and shin length (m), from rig.json (the shin's pivot under the hip).
var _bone := 3.0 * UNIT
## How far the rig sits below its rig.json frame (m): hips at rig.json's hip
## height stand on legs of 2 * _bone, the old short-legged proportions.
var _drop := 0.0

static var _materials := {}
const WAIST := Vector3(0,6,0)*UNIT
var _shoulders := Node3D.new()
var _torso: Array[MeshInstance3D] = []


## Follow the final joint basis, including bow IK and film overrides applied
## after animate(). The hand and weapon remain on the original control rig.
class BendJoint extends Node3D:
	var upper: Array[MeshInstance3D] = []
	var lower: Array[MeshInstance3D] = []

	func _notification(what: int) -> void:
		if what != NOTIFICATION_LOCAL_TRANSFORM_CHANGED: return
		var q := quaternion
		if q.w<0: q = -q
		for mesh in upper:
			mesh.set_instance_shader_parameter("joint_rotation",Vector4(q.x,q.y,q.z,q.w))
		for mesh in lower:
			mesh.set_instance_shader_parameter("joint_rotation",Vector4(-q.x,-q.y,-q.z,q.w))


func _bind_surface(pivot: Node3D, at: Vector3, radius: float) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	var holder := pivot.get_child(0) as Node3D
	for mi: MeshInstance3D in holder.get_children():
		var origin := (holder.transform*mi.position-at)/UNIT
		mi.set_instance_shader_parameter("joint_frame",Vector4(origin.x,origin.y,origin.z,radius))
		mi.set_instance_shader_parameter("joint_scale",holder.scale/UNIT)
		mi.extra_cull_margin = 0.3
		meshes.append(mi)
	return meshes


func _bind_bends() -> void:
	for key in ["forearm_l","forearm_r","shin_l","shin_r"]:
		var joint := nodes[key] as BendJoint
		var radius := -joint.position.y/UNIT*0.9
		joint.upper = _bind_surface(joint.get_parent(),joint.position,radius)
		joint.lower = _bind_surface(joint,Vector3.ZERO,-radius)
		joint.set_notify_local_transform(true)
	for key in ["body","body_shoulder"]:
		if nodes.has(key): _torso.append_array(_bind_surface(nodes[key],WAIST,0.0))
	_shoulders.transform = rig.transform
	add_child(_shoulders)


func _spine(pitch: float, twist: float) -> void:
	var basis_at_neck := Basis.from_euler(Vector3(pitch,twist,0))
	var q := basis_at_neck.get_rotation_quaternion()
	for mi in _torso:
		mi.set_instance_shader_parameter("joint_rotation",Vector4(q.x,q.y,q.z,q.w))
	var chest := Transform3D(basis_at_neck,WAIST-basis_at_neck*WAIST)
	for key in ["arm_l","arm_r","head"]:
		nodes[key].position = chest*_rest[key]
	_clasp.transform = chest
	if nodes.has("quiver"): nodes.quiver.transform = chest*Transform3D(Basis.IDENTITY,_rest.quiver)



func _init(p_class_id := "") -> void:
	class_id = p_class_id


func _ready() -> void:
	build()


## Builds the rig from the class's art (once; the preview calls it early).
func build(id := "") -> void:
	if _built: return
	_built = true
	if id != "": class_id = id
	name = class_id.capitalize() if name.begins_with("@") or name == "" else name
	var folder := "res://characters/%s/" % class_id
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "rig.json"))
	rig.name = "Rig"
	add_child(rig)
	for key: String in data.limbs:
		var info: Dictionary = data.limbs[key]
		var pivot := BendJoint.new() if key.begins_with("shin_") or key.begins_with("forearm_") else Node3D.new()
		pivot.name = str(info.get("name", key.to_pascal_case()))
		pivot.position = _vec(info.pivot) * UNIT
		var parent: Node3D = nodes[str(info.parent)] if info.has("parent") else rig
		parent.add_child(pivot)
		nodes[key] = pivot
		_add_part(pivot, folder, str(info.part), data.parts[str(info.part)], info)
	for key: String in nodes: _rest[key] = (nodes[key] as Node3D).position
	if _rest.has("shin_l") and _rest.has("leg_l"):
		_bone = -(_rest.shin_l as Vector3).y
		_drop = maxf(0.0, (_rest.leg_l as Vector3).y - 2.0 * _bone)
	rig.position.y = -_drop
	_bind_bends()
	_make_weapon_socket()
	_make_capes(folder, data)
	set_cape("back")
	VoxModel.mark_actor(self)
	_pose()


func _add_part(parent: Node3D, folder: String, part: String, frame: Dictionary, info: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = part.to_pascal_case()  # EquipmentAppearance recolours by these names
	var mesh_scale := _vec(info.get("mesh_scale", [1, 1, 1]))
	holder.position = (_vec(frame.frame_min) * mesh_scale + _vec(info.get("mesh_offset", [0, 0, 0]))) * UNIT
	holder.scale = mesh_scale * UNIT
	parent.add_child(holder)
	var offsets: Dictionary = frame.get("offsets", {})
	for suffix: String in ["", "_glow"]:
		var path := folder + part + suffix + ".vox"
		if not FileAccess.file_exists(path): continue
		var mesh := HeroMesher.load_mesh(path)
		if mesh == null or mesh.get_surface_count() == 0:
			push_warning("Could not read %s (save it as a MagicaVoxel .vox)" % path)
			continue
		var geometry := MeshInstance3D.new()
		geometry.name = "Glow" if suffix != "" else "Art"
		geometry.mesh = mesh
		# A part edited in a voxel editor may have moved its origin; the
		# preview stores the shift that puts it back (HeroMesher.edit_offset).
		var shift: Array = offsets.get(suffix if suffix != "" else "base", [0, 0, 0])
		geometry.position = _vec(shift)
		geometry.material_override = material(suffix != "")
		holder.add_child(geometry)
	# Joined limb rings must share their exact authored plane.
	if part in ["upper_arm","forearm","thigh","shin"]: return
	# A hair of clearance between separately moving parts, so their faces at
	# cuffs, knees and the neck never share a plane.
	var bounds := AABB()
	var first := true
	for child in holder.get_children():
		var geometry := child as MeshInstance3D
		bounds = geometry.mesh.get_aabb() if first else bounds.merge(geometry.mesh.get_aabb())
		first = false
	const CLEARANCE := 0.008
	holder.position += bounds.get_center() * holder.scale * CLEARANCE
	holder.scale *= 1.0 - CLEARANCE


## Rounded-edge voxel material (hero_voxel.gdshader); `glow` lights it.
static func material(glow: bool) -> ShaderMaterial:
	if not _materials.has(glow):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/hero_voxel.gdshader")
		m.set_shader_parameter("glow_strength", 1.6 if glow else 0.0)
		_materials[glow] = m
	return _materials[glow]


## The weapon socket (EquipmentAppearance puts the weapon's art in it), and
## for the archer the bowstring and the nocked arrow.
func _make_weapon_socket() -> void:
	_socket = Node3D.new()
	_socket.name = "Bow" if class_id == "archer" else "Staff"
	_socket.position = Vector3(0, 0, -1) * UNIT
	(nodes.hand_r as Node3D).add_child(_socket)
	if class_id != "archer": return
	var cord := StandardMaterial3D.new()
	cord.albedo_color = Color8(224, 222, 210)
	for label in ["StringTop", "StringBottom"]:
		var string := MeshInstance3D.new()
		string.name = label
		var line := BoxMesh.new()
		line.size = Vector3(0.014, 1, 0.014)
		string.mesh = line
		string.material_override = cord
		_socket.add_child(string)
		_strings.append(string)
	_nocked = Node3D.new()
	_nocked.name = "NockedArrow"
	(nodes.hand_r as Node3D).add_child(_nocked)
	var art := MeshInstance3D.new()
	art.mesh = VoxModel.load_mesh("res://characters/archer/arrow.vox")
	art.material_override = VoxModel.material()
	art.scale = Vector3.ONE * UNIT
	art.position = Vector3(-1.5, -1.5, -8) * UNIT  # the arrow runs along voxel X, imported as Z
	_nocked.add_child(art)
	_nocked.visible = false


## Mantles. The back mantle (every class) hangs from the backs of the
## shoulders like the old characters' cloaks: fastened on top of each
## shoulder with a clasp, straight down the back, never over the arms or chest.
## The archer's one-shoulder mantle (the preview's other style) runs from the
## front of the neck over the left shoulder.
func _make_capes(folder: String, data: Dictionary) -> void:
	var pins := {"back": [Vector3(-3.0, 11.0, 0.2), Vector3(-2.7, 11.3, 1.7), Vector3(-1.3, 11.4, 2.5),
				Vector3(1.3, 11.4, 2.5), Vector3(2.7, 11.3, 1.7), Vector3(3.0, 11.0, 0.2)],
			"shoulder": [Vector3(-0.6, 11.4, -2.5), Vector3(-2.5, 11.4, -1.4), Vector3(-2.5, 11.4, 1.0),
				Vector3(-1.6, 11.4, 2.5), Vector3(0.6, 11.4, 2.5), Vector3(2.0, 11.2, 2.4)]}
	# What the cloth lies against: chest and arms (it rests on their tops),
	# the neck, the hips, and the archer's quiver.
	var colliders := [[rig, _box(-3.2, 3.2, 5.0, 11.3, -2.2, 2.2), true], [rig, _box(-2.2, 2.2, 10.5, 12.3, -2.2, 2.2)],
			[rig, _box(-3.2, 3.2, 0.5, 5.0, -2.2, 2.2)],
			[nodes.arm_l, _box(-1.15, 1.15, -6.2, 0.7, -1.15, 1.15), true], [nodes.arm_r, _box(-1.15, 1.15, -6.2, 0.7, -1.15, 1.15), true]]
	if class_id == "archer": colliders.append([rig, _box(1.0, 3.0, 5.0, 12.0, 2.0, 4.0)])
	for style: String in data.capes:
		var image := Image.load_from_file(ProjectSettings.globalize_path(folder + str(data.capes[style].image))) \
				if not OS.has_feature("template") else (load(folder + str(data.capes[style].image)) as Texture2D).get_image()
		var cape := HeroCape.new()
		cape.name = style.capitalize() + "Mantle"
		cape.set_meta("source_image", image)
		add_child(cape)
		var points := PackedVector3Array()
		for pin: Vector3 in pins[style]: points.append(pin * UNIT)
		cape.setup(_shoulders, image, points, colliders, "back" if style == "back" else "around")
		_capes[style] = cape
	# Two small gold clasps where the back mantle fastens, on top of the shoulders.
	_clasp = Node3D.new()
	_clasp.name = "Clasps"
	rig.add_child(_clasp)
	var shape := BoxMesh.new()
	shape.size = Vector3(0.9, 0.7, 0.9) * UNIT
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color8(220, 184, 98)
	metal.metallic = 0.6
	metal.roughness = 0.45
	for side in [-1.0, 1.0]:
		var clasp := MeshInstance3D.new()
		clasp.mesh = shape
		clasp.material_override = metal
		clasp.position = Vector3(3.0 * side, 11.15, 0.2) * UNIT
		_clasp.add_child(clasp)


func set_cape(style: String) -> void:
	cape_style = style
	for key: String in _capes: (_capes[key] as Node3D).visible = key == style and not jetpack
	if _clasp: _clasp.visible = style == "back" and not jetpack
	if nodes.has("quiver"): (nodes.quiver as Node3D).visible = not jetpack
	if nodes.has("body"): (nodes.body as Node3D).visible = style == "back"
	if nodes.has("body_shoulder"): (nodes.body_shoulder as Node3D).visible = style == "shoulder"


## The mantle's cloth (the one in use).
func cape() -> HeroCape:
	return _capes.get(cape_style) as HeroCape


func set_equipment(weapon: Item, armor: Item) -> void:
	_armed = weapon != null
	if not _armed: hold = 0.0
	EquipmentAppearance.apply(self, weapon, armor)
	# The mantles take the armour's colours and glow like the body does.
	var profile: Dictionary = EquipmentAppearance.armour_profile(armor)
	for key: String in _capes:
		var mantle := _capes[key] as HeroCape
		var source: Image = mantle.get_meta("source_image")
		mantle.set_image(EquipmentAppearance.recolour_image(source, class_id, profile) if not profile.is_empty() else source)
		mantle.set_glow(float(profile.get("body_glow", 0.0)))


# --- Motion ---------------------------------------------------------------------------

## move_ratio: 0 = standing, 1 = full speed.
func animate(move_ratio: float, delta: float) -> void:
	if not _built: return
	_time += delta
	var ratio := clampf(move_ratio, 0.0, 1.5)
	var game := demo_velocity == Vector3.INF
	_measure(delta, ratio)
	if game: run_blend = move_toward(run_blend, smoothstep(0.2, 0.6, ratio), delta * 3.0)
	_walk = lerpf(_walk, clampf(ratio, 0.0, 1.0), minf(1.0, delta * 8.0))
	if game:
		# One stride cycle is two sweeps of the planted foot.
		var cycle := 4.0 * sin(_stride_angle(run_blend)) * 2.0 * _bone
		_phase += delta * minf(MAX_STRIDE_RATE, CADENCE * TAU * _ground_speed / cycle)
	else:
		_phase += delta * STRIDE_RATE * ratio * lerpf(1.0, 1.25, run_blend)
	_phase = fmod(_phase, TAU * 8.0)
	_shot = maxf(0.0, _shot - delta)
	_since_shot += delta
	# The long idle only after standing still (and not shooting) a while.
	var resting := ratio < 0.05 and hold < 0.01 and _since_shot > AIM_KEEP
	_still = _still + delta if resting else 0.0
	var idle_on := idle_override >= 0.0 or _still > IDLE_AFTER
	_idle_weight = move_toward(_idle_weight, 1.0 if idle_on else 0.0, delta * (0.8 if idle_on else 4.0))
	_idle_time = _idle_time + delta if _idle_weight > 0.0 else 0.0
	_crouch = move_toward(_crouch, crouch, delta * 4.0)
	_pose()
	if _crouch > 0.0:
		rig.position.y -= 0.32 * _crouch
		rig.rotation.x += deg_to_rad(-22.0) * _crouch
		(nodes.head as Node3D).rotation.x += deg_to_rad(16.0) * _crouch
		_leg("l", _phase, _stride_angle(0.0) * _walk * 0.6, _walk, 0.0)
		_leg("r", _phase + PI, _stride_angle(0.0) * _walk * 0.6, _walk, 0.0)
	_shoulders.transform = rig.transform*_clasp.transform
	_step_cape(delta)


func play_shot() -> void:
	_shot = SHOT_TIME
	_since_shot = 0.0
	_still = 0.0


## How the model actually moves (model space; the game moves it, the preview
## gives demo_velocity): the stride keeps pace with it, the mantle feels it.
func _measure(delta: float, ratio: float) -> void:
	_teleported = false
	if demo_velocity != Vector3.INF:
		_velocity = demo_velocity
		_ground_speed = Vector2(demo_velocity.x, demo_velocity.z).length()
		return
	var here := global_position if is_inside_tree() else Vector3.ZERO
	var moved := Vector3.ZERO if _last_position == Vector3.INF or delta <= 0.0 else (here - _last_position) / delta
	_last_position = here
	if moved.length() > 20.0:  # a teleport, a warp: settle where it lands
		moved = Vector3.ZERO
		_teleported = true
	_velocity = global_basis.inverse() * moved if is_inside_tree() else moved
	# Positions step with physics while frames are drawn faster: smoothed, the
	# speed is the true average. Standing still (or carried along) is no stride.
	var ground := minf(Vector2(_velocity.x, _velocity.z).length(), 12.0) if ratio >= 0.05 else 0.0
	_ground_speed = lerpf(_ground_speed, ground, minf(1.0, delta * 10.0))


## Thigh swing either side of hanging (radians, at full pace).
func _stride_angle(run: float) -> float:
	var robe := class_id in ["wizard", "priest"]
	return deg_to_rad(lerpf(22.0, 38.0, run) * (lerpf(0.6, 0.8, run) if robe else 1.0))


## 1 while the weapon is kept up after a shot, easing down after AIM_KEEP.
func _ready_aim() -> float:
	return 1.0 - smoothstep(AIM_KEEP - 0.3, AIM_KEEP, _since_shot) if _armed else 0.0


## The jetpack goes on the back where the mantle and quiver were.
func set_jetpack(on: bool) -> void:
	if on == jetpack: return
	jetpack = on
	set_cape(cape_style)
	if not on and cape(): cape().reset()


func _step_cape(delta: float) -> void:
	var mantle := cape()
	if mantle == null or jetpack: return
	if _teleported: mantle.reset()
	mantle.velocity = _velocity
	# Far from the camera (or out of view) the mantle holds still: cloth for
	# a crowd costs; the character in view always moves.
	_cape_check -= delta
	if _cape_check <= 0.0 and is_inside_tree():
		_cape_check = 0.4
		var camera := get_viewport().get_camera_3d()
		# Along the ground: a top-down camera far overhead still sees it up close.
		var across := Vector2(camera.global_position.x - global_position.x, camera.global_position.z - global_position.z) \
				if camera else Vector2.ZERO
		_cape_near = camera == null or (across.length() < CAPE_RANGE \
				and camera.is_position_in_frustum(global_position + Vector3.UP))
	if _cape_near: mantle.step(delta)


func _pose() -> void:
	var walk := _walk
	var run := run_blend * walk
	var s := sin(_phase)
	var stride := _stride_angle(run) * walk
	# Compress at contact, then drive the opposite shoulder over the planted foot.
	var breath := sin(_time * 1.6) * (1.0 - walk)
	var rise := 0.5 + 0.5 * cos(_phase * 2.0-0.35)
	var pace := clampf(_ground_speed / 8.0, 0.0, 1.0)
	var contact := (1.0-cos(stride))*2.0*_bone
	rig.position = Vector3(s*0.012*walk, breath*0.004-_drop-contact*(1.0-rise)*0.68+0.022*rise*run, 0)
	rig.rotation = Vector3(-deg_to_rad(2.0+6.0*pace)*walk, -s*deg_to_rad(3.0)*walk, s*deg_to_rad(1.8)*walk)
	var aiming := maxf(_ready_aim(),clampf(hold,0.0,1.0))
	var counter := sin(_phase-0.18)*deg_to_rad(lerpf(6.0,12.0,run))*walk
	_spine(-0.15*run-0.04*walk+0.017*breath, counter*(1.0-0.8*aiming))
	var idle := _idle()
	var still := _idle_weight * (1.0 - walk)
	rig.rotation.z += idle.roll * still
	rig.position.x += idle.shift * still
	_leg("l", _phase, stride, walk, run)
	_leg("r", _phase + PI, stride, walk, run)
	# Arms: the free arm swings against the legs; the weapon arm holds the
	# shaft out to the side, tilted away from the head and hat.
	# Running, the arms pump bent at the elbow.
	var swing := lerpf(0.85, 1.22, run)
	var pump := sin(_phase-0.2)*stride*swing
	var drive := 0.38*run
	_arm(nodes.arm_l, -pump-drive+breath*0.02, deg_to_rad(14.0 + maxf(0.0, -s) * 16.0 * walk + 55.0 * run), 0.0, -deg_to_rad(7.0), 0.0)
	if not _armed:
		_arm(nodes.arm_r, pump-drive, deg_to_rad(14.0 + maxf(0.0, s) * 16.0 * walk + 55.0 * run), 0.0, deg_to_rad(7.0), 0.0)
	else:
		_arm(nodes.arm_r, deg_to_rad(30.0 + 10.0 * run) + s * deg_to_rad(5.0 + 7.0 * run) * walk, deg_to_rad(45.0 + 15.0 * run), 0.0, deg_to_rad(16.0), deg_to_rad(-12.0))
	var shot_t := 1.0 - _shot / SHOT_TIME if _shot > 0.0 else 1.0
	var drawn := clampf(hold, 0.0, 1.0)
	var aim := _ready_aim()
	if class_id == "archer": _bow_pose(drawn, shot_t, aim)
	elif _armed and class_id == "merrow": _trident_pose(maxf(drawn, aim), shot_t)
	elif _armed: _cast_pose(maxf(drawn, aim * 0.55), shot_t)
	# Head: steadier than the body through the walk; standing, the idle's glances.
	var head := nodes.head as Node3D
	head.rotation = Vector3(-rig.rotation.x * 0.6 + sin(_phase * 2.0) * deg_to_rad(0.8) * walk, -rig.rotation.y, -rig.rotation.z * 0.4)
	head.rotation.y += idle.yaw * still
	head.rotation.x += idle.pitch * still
	# Hat: sits on the head; its tip trails behind and swings with the steps.
	if nodes.has("hat"):
		var hat := nodes.hat as Node3D
		hat.position = _rest.hat
		hat.rotation.x = cos(_phase * 2.0) * deg_to_rad(3.0) * walk
		var tip := nodes.hat_tip as Node3D
		tip.rotation = Vector3(deg_to_rad(10.0 + 8.0 * run) * walk + sin(_phase * 2.0 - 0.9) * deg_to_rad(9.0) * walk + sin(_time * 1.3) * deg_to_rad(3.0),
				0.0, sin(_phase - 0.6) * deg_to_rad(8.0) * walk)


## Sagittal two-bone leg: the planted foot tracks the floor while the
## returning foot lifts, with the knee always bending forward.
func _leg(side: String, phase: float, stride: float, walk: float, run: float) -> void:
	var thigh := nodes["leg_" + side] as Node3D
	var shin := nodes["shin_" + side] as BendJoint
	var swing := maxf(0.0, cos(phase))
	var z := -sin(phase) * sin(stride) * 2.0 * _bone
	# Bring the heel up early, extend through the last part of the swing.
	var lift := swing*swing*lerpf(0.058,0.15,run)*walk*(1.0-0.55*sin(phase))
	z += swing*swing*0.065*run
	var hip: Vector3 = rig.transform * _rest["leg_" + side]
	var ground := Vector3(hip.x, lift + 0.004, z)
	var target := rig.transform.affine_inverse() * ground - thigh.position
	var length := _bone
	var distance := clampf(Vector2(target.y, target.z).length(), 0.01, length * 2.0 - 0.0001)
	var bend := acos(clampf(distance / (2.0 * length), 0.0, 1.0))
	thigh.rotation.x = atan2(-target.z, -target.y) + bend
	shin.rotation.x = -2.0 * bend
	# Roll off the toe during recovery. At contact the sole follows the
	# character's ground plane, even when the shin is still angled.
	var shin_basis := rig.basis*thigh.basis*shin.basis
	var level := Quaternion(Vector3.UP,shin_basis.inverse()*Vector3.UP)
	var ankle := Quaternion.IDENTITY.slerp(level,1.0-0.58*smoothstep(0.0,0.15,lift))
	for mi in shin.lower:
		mi.set_instance_shader_parameter("ankle",Vector4(ankle.x,ankle.y,ankle.z,ankle.w))


## Staff and wand: `hold` winds the weapon up and back; play_shot() strikes
## it forward, then it settles back over SHOT_TIME.
func _cast_pose(wind: float, shot_t: float) -> void:
	var strike := 1.0 - smoothstep(0.35, 1.0, shot_t) if shot_t < 1.0 else 0.0
	var up := wind * (1.0 - strike)
	var shoulder := lerpf(lerpf(deg_to_rad(30.0), deg_to_rad(62.0), up), deg_to_rad(88.0), strike)
	var elbow := lerpf(lerpf(deg_to_rad(45.0), deg_to_rad(78.0), up), deg_to_rad(6.0), strike)
	var wrist := lerpf(deg_to_rad(22.0) * up, deg_to_rad(-38.0), strike)
	_arm(nodes.arm_r, shoulder, elbow, wrist, deg_to_rad(16.0) * (1.0 - strike), deg_to_rad(-12.0) * (1.0 - strike))
	rig.rotation.y -= strike * 0.12
	rig.rotation.x -= strike * 0.06


## The bow: `hold` raises it and draws the string toward the cheek;
## play_shot() lets go (the string snaps past its rest). While shots keep
## coming (`aim`) the bow stays up and the hand nocks and draws the next
## arrow; after AIM_KEEP it lowers.
func _bow_pose(draw: float, shot_t: float, aim: float) -> void:
	var shooting := shot_t < 1.0
	var raise_bow := maxf(smoothstep(0.0, 0.35, draw) if _armed else 0.0, aim)
	var redraw := smoothstep(0.1, 0.32, _since_shot) * 0.85 * aim
	var pull := maxf(draw, redraw) if not shooting else redraw
	var snap := -0.35 * (1.0 - smoothstep(0.0, 0.12, _since_shot)) if _since_shot < 0.12 else 0.0
	var target := Vector3(4.5, 6.8, -2.0).lerp(Vector3(0.3, 10.0, -4.0), raise_bow) * UNIT
	ArmRig.reach(nodes.arm_r, target, Vector3(1, -0.5, 0))
	var nock := Vector3(0, 0, 1.6 + pull * 2.0 + snap) * UNIT
	# The free arm keeps the same walk and idle as everyone's until it draws.
	if raise_bow > 0.001:
		var hand_target := rig.to_local(_socket.to_global(nock)) - ArmRig.GRIP
		var free_hand := rig.to_local((nodes.hand_l as Node3D).global_position)
		ArmRig.reach(nodes.arm_l, free_hand.lerp(hand_target, raise_bow), Vector3(-0.4, -0.25, -1))
	if _strings.size() == 2:
		_string_segment(_strings[0], Vector3(0, 6.0, 1.6) * UNIT, nock)
		_string_segment(_strings[1], nock, Vector3(0, -6.0, 1.6) * UNIT)
	if _nocked:
		_nocked.visible = _armed and pull > 0.05
		_nocked.position = _socket.position + nock


func _string_segment(segment: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var offset := end - start
	segment.position = (start + end) * 0.5
	segment.basis = Basis(Quaternion(Vector3.UP, offset.normalized()))
	segment.scale.y = offset.length()


## The trident: `hold` lowers it level at the hip, point forward; play_shot()
## drives it straight out like a knife and draws it back.
func _trident_pose(ready: float, shot_t: float) -> void:
	var shooting := shot_t < 1.0
	var level := maxf(smoothstep(0.0, 0.6, ready), 1.0 - smoothstep(0.55, 1.0, shot_t) if shooting else 0.0)
	var jab := smoothstep(0.0, 0.16, shot_t) * (1.0 - smoothstep(0.4, 0.85, shot_t)) if shooting else 0.0
	var target := Vector3(4.2, 7.0, -1.0).lerp(Vector3(3.0, 7.2, 1.0 - jab * 4.7), level) * UNIT
	ArmRig.reach(nodes.arm_r, target, Vector3(0.8, -0.5, 0))
	(nodes.hand_r as Node3D).basis *= Basis(Vector3.RIGHT, -PI * 0.5 * level)
	rig.position.z -= jab * 0.13
	rig.rotation.x -= jab * 0.09
	rig.rotation.y -= jab * 0.16
	_arm(nodes.arm_l, deg_to_rad(25.0 + jab * 25.0) * level + deg_to_rad(14.0) * (1.0 - level), deg_to_rad(50.0) * level + deg_to_rad(14.0) * (1.0 - level), 0.0, deg_to_rad(-16.0) * level - deg_to_rad(7.0) * (1.0 - level), 0.0)


## The long idle: a 24 s loop of small things people do while waiting.
func _idle() -> Dictionary:
	var c := idle_override if idle_override >= 0.0 else fmod(_idle_time, 24.0)
	var left := _ease(c, 4.0, 6.5) * deg_to_rad(35.0)
	var right := _ease(c, 7.5, 9.5) * deg_to_rad(-30.0)
	var down := _ease(c, 11.0, 14.5) * deg_to_rad(-24.0)  # at the feet
	var up := _ease(c, 19.5, 21.5) * deg_to_rad(10.0)     # up at the sky
	var shift := _ease(c, 15.0, 18.5)
	return {yaw = left + right, pitch = down + up, roll = shift * deg_to_rad(2.5), shift = shift * 0.02}


## 0 outside [a, b], easing in and out over half a second at each end.
func _ease(c: float, a: float, b: float) -> float:
	return smoothstep(a, a + 0.6, c) * (1.0 - smoothstep(b - 0.6, b, c))


## Shoulder pitch and spread, elbow bend; the wrist undoes the arm so the hand
## (and its shaft) stays upright, then adds its own pitch and roll.
func _arm(arm: Node3D, shoulder: float, elbow: float, wrist_pitch: float, spread: float, roll: float) -> void:
	var forearm: Node3D
	for child in arm.get_children():
		if child.name.begins_with("Forearm") and child.get_child_count() > 1: forearm = child
	var hand: Node3D
	for child in forearm.get_children():
		if child.name.ends_with("Hand"): hand = child
	arm.rotation = Vector3(shoulder, 0, spread)
	forearm.rotation = Vector3(elbow, 0, 0)
	hand.basis = (arm.basis * forearm.basis).inverse() * Basis(Vector3.RIGHT, wrist_pitch) * Basis(Vector3.BACK, roll)


## A box in voxels (min x, max x, min y, max y, min z, max z), in metres.
static func _box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> AABB:
	return AABB(Vector3(x0, y0, z0) * UNIT, Vector3(x1 - x0, y1 - y0, z1 - z0) * UNIT)


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
