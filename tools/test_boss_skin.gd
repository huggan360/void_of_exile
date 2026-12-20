extends Node
## Run with --headless res://tools/test_boss_skin.tscn
var failures := 0
var count := 0
var garments := 0
var models := {}

func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	for id in Enemies.all_ids():
		var def := Enemies.get_def(id)
		if not def is BossDef: continue
		var actor := CreatureModel.new(def.model)
		actor.boss_rig = true
		add_child(actor)
		count += 1
		models[def.model] = true
		_check(actor._spine!=null,id+" missing spine")
		var data := CreatureModel._load(def.model)
		var forms: Array = data.rig.get("variants",{}).keys()
		forms.append("")
		for form in forms:
			actor.set_variant(form)
			for skin in actor._skins:
				_check(skin.get_bone_count()==5,id+" chain")
				for mi in skin._surfaces:
					if not mi.mesh: continue
					_check(mi.skin!=null and mi.get_node(mi.skeleton)==skin,id+" binding")
					var a := mi.mesh.surface_get_arrays(0)
					var w: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
					_check(w.size()==4*a[Mesh.ARRAY_VERTEX].size(),id+" weights")
					for j in range(0,w.size(),4):
						if absf(w[j]+w[j+1]-1.0)>0.0001:
							_check(false,id+" normalization")
							break
		actor.boss_pose("awaken",1.0)
		for frame in 15: actor.animate(0,1.0/30)
		var before := actor._spine.get_bone_pose(2)
		actor.boss_phase = 1
		actor.boss_pose("cast",0.9)
		for frame in 19: actor.animate(0,1.0/30)
		_check(not before.is_equal_approx(actor._spine.get_bone_pose(2)),id+" unchanged spine")
		for skin in actor._skins:
			for node: Node3D in skin._sockets:
				_check(node.global_transform.is_finite(),id+" socket")
			if skin._gown or skin._cloth:
				garments += 1
				_check(skin._last_glow>0.0,id+" phase emission")
		actor.boss_phase = -1
		for frame in 12: actor.animate(0,1.0/30)
		_check(not actor.boss_pose_active(),id+" pose timer")
		for skin in actor._skins:
			_check(skin._last_glow<=0.0,id+" reset")
		var ordinary := CreatureModel.new(def.model)
		add_child(ordinary)
		_check(ordinary._spine==null and ordinary._parts[0].skin==null,id+" shared model")
		ordinary.free()
		actor.free()
		await get_tree().process_frame
	_check(count>0 and garments>0,"empty roster or no cloth")
	print("Boss skin checks on %d bosses, %d models, %d glowing parts, %d failures" % [count,models.size(),garments,failures])
	get_tree().quit(int(failures>0))
