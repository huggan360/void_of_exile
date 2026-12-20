class_name FilmActor
extends Node3D
## Someone who acts in a film (scripts/cinematic/README.md, "Acting"): a player
## character (HeroModel: the party, or any class) or a creature/NPC model
## (CreatureModel). It walks to its marks with a real walk, turns, looks at people
## and plays gestures layered over the walk, in the toy-figure way: big readable
## poses that bend at the waist, twist the shoulders, swing whole arms.
##
## FilmSet gives it beats as the shots play (do(beat)):
##   {do = "walk", to = Vector3 (world), run = false, speed = 1.6}
##   {do = "face", to = Vector3 | toward = FilmActor}       turn the whole body
##   {do = "look", toward = FilmActor | point = Vector3}    head (or upper body) only; {do = "look"}: ahead again
##   {do = "gesture", name, time}                           see GESTURES
##   {do = "talk", time}                                    hands and head while speaking
##   {do = "hop"}, {do = "hide"}, {do = "show"}
const GESTURES := ["wave", "point", "shrug", "bow", "nod", "shake", "look_around", "crouch", "hands_up",
	"cheer", "think", "give", "fist", "beckon", "aim", "startle", "rub_chin", "sweep"]
const TURN_RATE := 6.0

var actor_id := ""
var display_name := ""
var hero: HeroModel
var creature: CreatureModel
## Ground height at (x, z), so walking follows the terrain.
var ground := Callable()

var _walk_to := Vector3.INF
var _speed := 1.6
var _run := false
var _yaw_goal := NAN
var _look_target: Variant = null  # FilmActor or Vector3
var _look := 0.0  # 0..1 head turned toward the target
var _gesture := ""
var _g_time := 0.0
var _g_length := 1.0
var _talk := 0.0
var _hop := 0.0
var _t := randf() * 10.0


## A player character of `class_id` in that gear ("" weapon: unarmed).
static func make_hero(id: String, class_id: String, weapon := "", armor := "") -> FilmActor:
	var a := FilmActor.new()
	a.actor_id = id
	a.hero = HeroModel.new(class_id if class_id in HeroModel.IDS else "archer")
	a.set_meta("gear", [weapon, armor])
	return a


## The hero builds once it is in the world (its mantle needs the tree), then dresses.
func _ready() -> void:
	if hero and not hero.is_inside_tree():
		add_child(hero)
		hero.build()
		var gear: Array = get_meta("gear", ["", ""])
		hero.set_equipment(Items.make(str(gear[0])) if str(gear[0]) != "" else null, Items.make(str(gear[1])) if str(gear[1]) != "" else null)


static func make_creature(id: String, model: String) -> FilmActor:
	var a := FilmActor.new()
	a.actor_id = id
	a.creature = CreatureModel.new(model)
	a.add_child(a.creature)
	return a


func head_position() -> Vector3:
	return global_position + Vector3.UP * (1.45 if hero else 1.55) * global_basis.get_scale().y


func facing() -> Vector3:
	return -global_basis.z.normalized()


func do(beat: Dictionary) -> void:
	match str(beat.get("do", "")):
		"walk":
			_walk_to = beat.to
			_run = bool(beat.get("run", false))
			_speed = float(beat.get("speed", 3.6 if _run else 1.6))
		"face":
			var at: Vector3 = (beat.toward as FilmActor).global_position if beat.get("toward") is FilmActor else beat.get("to", global_position + facing())
			var d := at - global_position
			if Vector2(d.x, d.z).length() > 0.01: _yaw_goal = atan2(-d.x, -d.z)
		"look":
			_look_target = beat.get("toward") if beat.get("toward") is FilmActor else beat.get("point", null)
		"gesture":
			_gesture = str(beat.get("name", "nod"))
			_g_time = 0.0
			_g_length = float(beat.get("time", 1.6))
		"talk": _talk = maxf(_talk, float(beat.get("time", 2.0)))
		"hop": _hop = 0.5
		"hide": hide()
		"show": show()


func _process(delta: float) -> void:
	_t += delta
	var moving := 0.0
	if _walk_to.is_finite():
		var d := _walk_to - global_position
		d.y = 0.0
		var dist := d.length()
		if dist < 0.08:
			_walk_to = Vector3.INF
		else:
			var step := minf(dist, _speed * delta)
			global_position += d / dist * step
			_yaw_goal = atan2(-d.x, -d.z)
			moving = 1.0 if _run else 0.55
	if ground.is_valid():
		global_position.y = float(ground.call(global_position.x, global_position.z))
	if not is_nan(_yaw_goal):
		rotation.y = lerp_angle(rotation.y, _yaw_goal, 1.0 - exp(-TURN_RATE * delta))
		if absf(angle_difference(rotation.y, _yaw_goal)) < 0.01: _yaw_goal = NAN
	_g_time += delta
	_talk = maxf(0.0, _talk - delta)
	_hop = maxf(0.0, _hop - delta)
	_look = move_toward(_look, 1.0 if _look_target != null else 0.0, delta * 3.0)
	if hero:
		hero.run_blend = 1.0 if _run else 0.0
		hero.demo_velocity = Vector3(0, 0, -_speed * moving) if moving > 0.0 else Vector3.ZERO
		hero.animate(moving, delta)
		_act_hero()
	elif creature:
		creature.animate(moving, delta)
		_act_creature()


## 0..1..0 over the gesture: eases in, holds, eases out.
func _weight() -> float:
	if _gesture == "": return 0.0
	if _g_time >= _g_length:
		_gesture = ""
		return 0.0
	var ease := 0.28
	return smoothstep(0.0, ease, _g_time) * (1.0 - smoothstep(_g_length - ease, _g_length, _g_time))


## The head (hero) or the shoulders (creature) turned toward the look target.
func _look_angles() -> Vector2:
	if _look <= 0.0 or _look_target == null: return Vector2.ZERO
	var at: Vector3 = (_look_target as FilmActor).head_position() if _look_target is FilmActor and is_instance_valid(_look_target) else (_look_target as Vector3 if _look_target is Vector3 else head_position() + facing())
	var local := global_transform.affine_inverse() * at
	var yaw := clampf(atan2(-local.x, -local.z), -1.2, 1.2)
	var pitch := clampf(atan2(local.y - 1.45, Vector2(local.x, local.z).length()), -0.6, 0.6)
	return Vector2(yaw, pitch) * _look


func _act_hero() -> void:
	var n := hero.nodes
	if n.is_empty(): return
	var w := _weight()
	var g := _gesture
	var t := _g_time
	var rig := hero.rig
	var head := n.head as Node3D
	var look := _look_angles()
	head.rotation.y += look.x * 0.75
	head.rotation.x += look.y * 0.8
	rig.rotation.y += look.x * 0.25
	if _hop > 0.0: rig.position.y += sin(_hop / 0.5 * PI) * 0.35
	if _talk > 0.0:
		var k := minf(1.0, _talk * 3.0)
		head.rotation.x += sin(_t * 9.0) * 0.05 * k
		rig.rotation.y += sin(_t * 2.3) * 0.06 * k
		_arm(n.arm_r, deg_to_rad(28.0 + 18.0 * sin(_t * 3.1)) * k, deg_to_rad(50.0 + 20.0 * sin(_t * 4.3)) * k, deg_to_rad(10.0) * k, k)
	if w <= 0.0: return
	match g:
		"wave":
			_arm(n.arm_r, deg_to_rad(155.0), deg_to_rad(25.0), deg_to_rad(18.0 + 22.0 * sin(t * 11.0)), w)
			rig.rotation.z += deg_to_rad(-5.0) * w
		"point":
			_arm(n.arm_r, deg_to_rad(88.0), deg_to_rad(4.0), deg_to_rad(4.0), w)
			rig.rotation.y += deg_to_rad(12.0) * w
			rig.rotation.x += deg_to_rad(-6.0) * w
		"shrug":
			_arm(n.arm_l, deg_to_rad(22.0), deg_to_rad(80.0), deg_to_rad(-38.0), w)
			_arm(n.arm_r, deg_to_rad(22.0), deg_to_rad(80.0), deg_to_rad(38.0), w)
			head.rotation.z += deg_to_rad(14.0) * w
			rig.position.y += 0.04 * w
		"bow":
			rig.rotation.x += deg_to_rad(-38.0) * w
			head.rotation.x += deg_to_rad(-20.0) * w
			_arm(n.arm_r, deg_to_rad(40.0), deg_to_rad(90.0), deg_to_rad(-10.0), w)
		"nod":
			head.rotation.x += sin(t * 10.0) * deg_to_rad(16.0) * w
		"shake":
			head.rotation.y += sin(t * 12.0) * deg_to_rad(28.0) * w
		"look_around":
			var sweep := sin(t / _g_length * TAU) * deg_to_rad(65.0)
			head.rotation.y += sweep * w
			rig.rotation.y += sweep * 0.35 * w
			head.rotation.x += deg_to_rad(8.0) * w
		"crouch":
			_crouch(0.45 * w)
			rig.rotation.x += deg_to_rad(-28.0) * w
			head.rotation.x += deg_to_rad(-22.0) * w
			_arm(n.arm_r, deg_to_rad(55.0), deg_to_rad(30.0), deg_to_rad(5.0), w)
		"hands_up", "startle":
			var up := 165.0 if g == "hands_up" else 120.0
			_arm(n.arm_l, deg_to_rad(up), deg_to_rad(20.0), deg_to_rad(-25.0), w)
			_arm(n.arm_r, deg_to_rad(up), deg_to_rad(20.0), deg_to_rad(25.0), w)
			rig.rotation.x += deg_to_rad(8.0 if g == "startle" else 0.0) * w
			if g == "startle": rig.position.y += 0.08 * w * absf(sin(t * 6.0))
		"cheer":
			_arm(n.arm_l, deg_to_rad(170.0), deg_to_rad(10.0), deg_to_rad(-20.0), w)
			_arm(n.arm_r, deg_to_rad(170.0), deg_to_rad(10.0), deg_to_rad(20.0), w)
			rig.position.y += absf(sin(t * 7.0)) * 0.3 * w
		"think", "rub_chin":
			_arm(n.arm_r, deg_to_rad(118.0), deg_to_rad(132.0), deg_to_rad(-8.0), w)
			head.rotation.z += deg_to_rad(10.0) * w
			head.rotation.x += deg_to_rad(10.0 + (4.0 * sin(t * 5.0) if g == "rub_chin" else 0.0)) * w
		"give":
			_arm(n.arm_r, deg_to_rad(75.0), deg_to_rad(20.0), deg_to_rad(6.0), w)
			_arm(n.arm_l, deg_to_rad(70.0), deg_to_rad(25.0), deg_to_rad(-6.0), w)
			rig.rotation.x += deg_to_rad(-12.0) * w
		"fist":
			_arm(n.arm_r, deg_to_rad(140.0 + 15.0 * sin(t * 14.0)), deg_to_rad(70.0), deg_to_rad(12.0), w)
			rig.rotation.z += deg_to_rad(6.0) * w
		"beckon":
			_arm(n.arm_r, deg_to_rad(70.0), deg_to_rad(60.0 + 40.0 * absf(sin(t * 6.0))), deg_to_rad(10.0), w)
			rig.rotation.y += deg_to_rad(-10.0) * w
		"aim":
			hero.hold = w
		"sweep":
			_arm(n.arm_r, deg_to_rad(80.0), deg_to_rad(8.0), deg_to_rad(10.0 + 70.0 * smoothstep(0.0, _g_length, t)), w)
			rig.rotation.y += deg_to_rad(-25.0 + 50.0 * smoothstep(0.0, _g_length, t)) * w


## Pose the arm over what the walk gave it, weighted.
func _arm(arm: Node3D, shoulder: float, elbow: float, spread: float, w: float) -> void:
	var forearm: Node3D
	for child in arm.get_children():
		if child.name.begins_with("Forearm") and child.get_child_count() > 1: forearm = child
	arm.rotation = arm.rotation.lerp(Vector3(shoulder, 0.0, spread), clampf(w, 0.0, 1.0))
	if forearm: forearm.rotation.x = lerpf(forearm.rotation.x, elbow, clampf(w, 0.0, 1.0))


## Knees bend as the body drops: the legs reach the ground again from the lowered hips.
func _crouch(depth: float) -> void:
	hero.rig.position.y -= depth
	hero._leg("l", 0.0, 0.0, 0.0, 0.0)
	hero._leg("r", PI, 0.0, 0.0, 0.0)


func _act_creature() -> void:
	var rig: Node3D = creature.get("_rig")
	var limbs: Dictionary = creature.get("_limbs")
	if rig == null: return
	var w := _weight()
	var t := _g_time
	var look := _look_angles()
	rig.rotation.y += look.x * 0.45
	rig.rotation.x += -look.y * 0.2
	if _hop > 0.0: rig.position.y += sin(_hop / 0.5 * PI) * 0.35
	var arm_l: Node3D = limbs.get("arm_l")
	var arm_r: Node3D = limbs.get("arm_r")
	if _talk > 0.0 and arm_r:
		var k := minf(1.0, _talk * 3.0)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, deg_to_rad(35.0 + 20.0 * sin(_t * 3.4)), k)
		rig.rotation.y += sin(_t * 2.1) * 0.05 * k
		rig.rotation.x += sin(_t * 8.0) * 0.025 * k
	if w <= 0.0: return
	var pose := func(arm: Node3D, x: float, z: float) -> void:
		if arm: arm.rotation = arm.rotation.lerp(Vector3(deg_to_rad(x), arm.rotation.y, deg_to_rad(z)), w)
	match _gesture:
		"wave": pose.call(arm_r, 160.0, 15.0 + 25.0 * sin(t * 11.0))
		"point":
			pose.call(arm_r, 90.0, 0.0)
			rig.rotation.y += deg_to_rad(10.0) * w
		"shrug":
			pose.call(arm_l, 30.0, -40.0)
			pose.call(arm_r, 30.0, 40.0)
			rig.position.y += 0.04 * w
		"bow", "crouch":
			rig.rotation.x += deg_to_rad(-35.0) * w
			rig.position.y -= (0.25 if _gesture == "crouch" else 0.0) * w
		"nod": rig.rotation.x += sin(t * 10.0) * deg_to_rad(8.0) * w
		"shake": rig.rotation.y += sin(t * 12.0) * deg_to_rad(16.0) * w
		"look_around": rig.rotation.y += sin(t / _g_length * TAU) * deg_to_rad(45.0) * w
		"hands_up", "cheer", "startle":
			pose.call(arm_l, 165.0, -20.0)
			pose.call(arm_r, 165.0, 20.0)
			if _gesture == "cheer": rig.position.y += absf(sin(t * 7.0)) * 0.3 * w
		"think", "rub_chin":
			pose.call(arm_r, 120.0, -10.0)
			rig.rotation.z += deg_to_rad(6.0) * w
		"give":
			pose.call(arm_l, 75.0, 0.0)
			pose.call(arm_r, 75.0, 0.0)
			rig.rotation.x += deg_to_rad(-10.0) * w
		"fist": pose.call(arm_r, 150.0 + 15.0 * sin(t * 14.0), 10.0)
		"beckon": pose.call(arm_r, 70.0 + 30.0 * absf(sin(t * 6.0)), 0.0)
		"sweep":
			pose.call(arm_r, 85.0, 10.0 + 60.0 * smoothstep(0.0, _g_length, t))
			rig.rotation.y += deg_to_rad(-20.0 + 40.0 * smoothstep(0.0, _g_length, t)) * w
