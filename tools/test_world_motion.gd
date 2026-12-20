extends Node
## Run with --headless res://tools/test_world_motion.tscn
var failures := 0
var models := {}
var count := 0
var chains := 0

func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok: return
	failures += 1
	push_error(label)


func _run() -> void:
	for id in Enemies.all_ids():
		var def := Enemies.get_def(id)
		if def is BossDef: continue
		# Use the actual spawn path. A mirror skips the entrance tween.
		var enemy := Enemy.new().setup(def,EnemyPack.new(),null)
		enemy.mirror = true
		add_child(enemy)
		var actor := enemy.model
		models[def.model] = true
		count += 1
		_check(actor._spine!=null,id+" missing spine")
		for skin in actor._skins:
			chains += 1
			_check(skin.get_bone_count()==5,id+" chain")
			for mi in skin._surfaces:
				if not mi.mesh: continue
				_check(mi.skin!=null and mi.get_node(mi.skeleton)==skin,id+" binding")
				var a := mi.mesh.surface_get_arrays(0)
				var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				_check(weights.size()==4*a[Mesh.ARRAY_VERTEX].size(),id+" weights")
				for j in range(0,weights.size(),4):
					if absf(weights[j]+weights[j+1]-1.0)>0.0001:
						_check(false,id+" normalization")
						break
		for i in 16:
			actor.position.z -= 0.06
			actor.animate(1.0,1.0/30)
		for skin in actor._skins:
			for i in skin.get_bone_count():
				_check(skin.get_bone_pose(i).is_finite(),id+" invalid pose")
		actor.play_attack(0.3)
		for i in 9: actor.animate(0,1.0/30)
		actor.strike()
		for i in 30: actor.animate(0,1.0/30)
		var base := actor._rig.transform
		var hand := actor.hand_position()
		var rest := actor._spine.get_bone_pose(2)
		var calls := []
		actor.recorder = func(method: StringName, args: Array) -> void: calls.append([method,args])
		actor.flinch(Vector3.RIGHT)
		actor.recorder = Callable()
		_check(calls==[[&"flinch",[Vector3.RIGHT]]],id+" impact event")
		actor.animate(0,0)
		var right := actor._spine.get_bone_pose(2)
		_check(not rest.is_equal_approx(right),id+" no recoil")
		_check(base.is_equal_approx(actor._rig.transform),id+" root bounced")
		_check(hand.is_equal_approx(actor.hand_position()),id+" recoil changed aim")
		actor.callv(calls[0][0],[Vector3.LEFT])
		actor.animate(0,0)
		_check(not right.is_equal_approx(actor._spine.get_bone_pose(2)),id+" direction")
		for frame in 15: actor.animate(0,1.0/30)
		_check(actor._world._flash==0 and actor._world._hit_left==0,id+" recovery")
		_check(actor._rig.scale.is_equal_approx(Vector3.ONE),id+" scaling")
		if id=="goblin":
			actor.shed_outer_voxels(0.08)
			_check(actor._parts[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]!=null,id+" shedding")
		enemy.free()
		if count%10==0: await get_tree().process_frame
	_check(count>0 and chains>=count,"empty roster or missing chains")
	print("World motion: %d enemies, %d models, %d chains, %d failures" % [count,models.size(),chains,failures])
	get_tree().quit(int(failures>0))
