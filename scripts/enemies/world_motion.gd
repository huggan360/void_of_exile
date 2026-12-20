extends RefCounted
## Visual poses for regular enemies. Each fitted chain runs in its own voxel
## coordinates. Gameplay pivots still drive throws, stingers and projectiles.
const Chain = preload("res://scripts/enemies/boss_skin.gd")
const SWIMMERS := ["deep_angler","spire_eel","dune_crawler","tide_snail","void_lamprey"]
const STRUCTURES := ["goblin_treasure","rift_portal","heart_spire","rimeheart_conduit","dune_monolith","nightbell_idol"]
const HIT_TIME := 0.21

var _legs := 0
var _crawler := false
var _long := false
var _floating := false
var _structure := false
var _leg_length := 0.0
var _pace := 0.0
var _phase := 0.0
var _last := Vector3.INF
var _heading := Vector2(0,1)
var _hit_left := 0.0
var _impact := Vector2.ZERO
var _flash := 0.0
var _resting := false


func _init(rig: Dictionary, creature: String) -> void:
	for name: String in rig.limbs:
		var spec: Dictionary = rig.limbs[name]
		if spec.get("role","")=="leg" or name.begins_with("leg"):
			_legs += 1
			_leg_length += float(spec.pivot[1])*rig.voxel_size
			if spec.get("axis","x")=="y": _crawler = true
	_leg_length = maxf(0.1,_leg_length/maxi(1,_legs))
	_crawler = _crawler or _legs>=6
	_long = (_legs==4 and not _crawler) or creature in SWIMMERS
	_floating = rig.get("hover",0.0)>0.0
	_structure = creature in STRUCTURES


func part_role(role: String, name: String, spec: Dictionary) -> String:
	if "tentacle" in spec.part: return "tentacle"
	if role=="leg" and spec.get("axis","x")=="y": return "lateral"
	if name=="tail" and role=="sway": return "tail"
	return role


func flexible(kind: String) -> bool:
	return kind in ["body","arm","leg","lateral","wing","tail","serpent_neck"] or kind in Chain.FLOW


func fit(skin: Chain, data: Dictionary, part: String, kind: String, side: float) -> void:
	var buffer: VoxelBuffer = data.buffers[part if data.buffers.has(part) else part+"_glow"][0]
	var size := Vector3(buffer.get_size())
	var axis := Vector3.DOWN
	match kind:
		"body": axis = Vector3.FORWARD if _long else Vector3.UP
		"lateral","wing":
			# Some rigs mirror a shared part by yawing its pivot 180 degrees.
			axis = Vector3.LEFT if skin.position.x/skin.scale.x+size.x*0.5<0.0 else Vector3.RIGHT
		"tail":
			var center := skin.position/skin.scale+size*0.5
			axis = Vector3.BACK if size.z>=size.y else (Vector3.UP if center.y>0 else Vector3.DOWN)
		"serpent_neck": axis = Vector3.UP
	skin.fit_world(data,part,kind,axis,size,side)


func hit(local: Vector3) -> void:
	var planar := Vector2(local.x,local.z)
	_impact = planar.normalized() if planar.length_squared()>0.0001 else Vector2(0,1)
	_hit_left = HIT_TIME


## Use actual travel when available, including backing up or strafing while
## facing a target. Ignore spawn jumps and keep in-place previews moving.
func _advance(actor: CreatureModel, delta: float, speed: float) -> void:
	_pace = lerpf(_pace,speed,1.0-exp(-14.0*delta))
	if _pace<0.002: _pace = 0.0
	var here := actor.global_position
	if _last==Vector3.INF: _phase = actor._phase
	var travel := actor.global_basis.inverse()*(here-_last) if _last!=Vector3.INF else Vector3.ZERO
	_last = here
	var step := Vector2(travel.x,-travel.z)
	var rate := (15.0 if _crawler else 11.0)*_pace
	if step.length_squared()>0.000001 and step.length()<1.0 and delta>0.0:
		_heading = _heading.lerp(step.normalized(),1.0-exp(-16.0*delta))
		var measured := PI*step.length()/(delta*_leg_length*0.95)
		rate = clampf(measured,5.0*_pace,19.0*_pace)
	_phase = fmod(_phase+delta*rate,TAU)


func animate(actor: CreatureModel, delta: float, speed: float) -> void:
	_advance(actor,delta,speed)
	var clock := actor._time
	var recoil := smoothstep(0.0,0.9,_hit_left/HIT_TIME)
	_hit_left = maxf(0,_hit_left-delta)
	var flash := smoothstep(0.56,1.0,recoil)
	if flash!=_flash:
		for mi in actor._parts:
			mi.set_instance_shader_parameter("impact_light",flash)
		_flash = flash
	var wind := 0.0
	if actor._windup>0.0:
		wind = smoothstep(0.0,0.7,1.0-actor._windup/actor._windup_total)
	var strike := smoothstep(0.0,0.85,actor._strike/actor.STRIKE_TIME)
	var step := sin(_phase)*_pace
	var pitch := -0.13*_pace*_heading.y+0.12*wind-0.21*strike
	var twist := -0.16*step+0.18*wind-0.19*strike
	var lean := -0.09*_pace*_heading.x
	if _long:
		pitch = 0.045*cos(2.0*_phase)*_pace+0.1*wind-0.16*strike
		twist = 0.095*step+0.028*sin(clock*1.6)
	elif _crawler:
		pitch *= 0.45
		twist *= 0.28
	elif _floating:
		twist = 0.055*sin(clock*1.35)+wind*0.14-strike*0.16
	if _structure:
		pitch = 0.0
		twist = 0.0
		lean = 0.0
	var kick := _impact*recoil*(0.055 if _structure else 0.21)
	if _long:
		twist -= kick.x
		pitch += kick.y*0.6
	else:
		pitch += kick.y
		lean -= kick.x
	if not _structure or recoil>0.0 or not _resting:
		actor._spine.drive(delta,0.0 if _structure else clock,pitch,twist,0.0,_pace,0.0,lean)
	for m in actor._moves:
		var skin := m.skin as Chain
		if skin==null: continue
		var pivot := m.node as Node3D
		if skin._cloth:
			skin.drive(delta,clock,0.0,twist,wind+strike,_pace,0.0)
			continue
		match m.role:
			"leg":
				if _pace>0.0 or not _resting: _leg(m,skin,pivot)
			"arm":
				var swing: float = -step*m.phase*0.39
				var curl := 0.16+0.42*_pace+0.36*wind-0.14*strike
				var root := Basis.IDENTITY
				if actor._pose_style=="":
					var lift := swing-curl*0.48
					if m.throws: lift = lerpf(lift,pivot.rotation.x+0.52*wind+0.85*strike,maxf(maxf(wind,strike),actor._attack/actor.ATTACK_TIME))
					root = pivot.basis.inverse()*Basis.from_euler(Vector3(lift,m.yaw,0))
				skin.flex(root,Vector3.RIGHT*curl)
			"wing":
				var wave := sin(clock*actor._flap_rate-0.95)
				skin.flex(Basis.IDENTITY,Vector3.BACK*(-m.phase*wave*0.34))
			"tail","sway":
				skin.flex(Basis.IDENTITY,Vector3.UP*(0.22*sin(clock*2.15-0.4)-0.25*step))
			"serpent_neck":
				skin.flex(Basis.IDENTITY,Vector3(0.12*wind-0.14*strike,0.08*sin(clock*1.6),0))
	_resting = _pace==0.0 and recoil==0.0


func _leg(m: Dictionary, skin: Chain, pivot: Node3D) -> void:
	var phase := _phase
	if _crawler: phase += m.origin.z*0.64/_leg_length
	var swing: float = sin(phase)*m.phase*m.amount*_pace
	var lift := pow(maxf(0.0,cos(phase)*m.phase),2.0)*_pace
	var root := Vector3(0,m.yaw,0)
	var bend := Vector3.ZERO
	var tip := Vector3.ZERO
	var extension := 1.0
	if m.axis=="y":
		root.y += swing*0.54
		root.z = lift*skin._axis.x*0.2
		bend.z = -root.z*0.8
	else:
		# Opposite knee directions for front and hind legs. Fold on the
		# return stroke, extend into contact and counter-rotate the paw.
		var sign_knee := -1.0 if _long and m.origin.z<0.0 else 1.0
		bend.x = -sign_knee*(0.10*_pace+lift*(0.63 if _crawler else 0.97))
		root.x = swing*(0.32 if _crawler else 0.49)*_heading.y-bend.x*0.5
		root.z = 0.27*swing*_heading.x
		tip.x = -(root.x+bend.x)*(1.0-lift)*0.8
		tip.z = -root.z
		# Keep the sole down during stance as the hip swings over it.
		var projection := cos(root.x+bend.x*0.5)*cos(root.z)
		extension = lerpf(1.0/maxf(0.85,projection),1.0,lift)
	skin.flex(pivot.basis.inverse()*Basis.from_euler(root),bend,tip,extension)
