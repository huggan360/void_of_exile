extends Node
## Exercise the same joint controls used by local, remote and cinematic heroes.
var failures := 0

func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _run() -> void:
	for id in HeroModel.IDS:
		var actor := HeroModel.new(id)
		add_child(actor)
		var gear := PlayerClasses.starting_gear(id,{"armor":5})
		actor.set_equipment(gear.weapon,gear.armor)
		actor.demo_velocity = Vector3.FORWARD*6
		actor.run_blend = 1.0
		for i in 100:
			actor.hold = smoothstep(30,50,i) if i<51 else 0
			if i==51: actor.play_shot()
			if i==65:
				actor.set_equipment(null,null)
				actor.crouch = 1.0
			actor.animate(1.0 if i<65 else 0.0,1.0/30)
			if i==99: actor.nodes.shin_r.rotation.x -= 0.4
			for key in ["forearm_l","forearm_r","shin_l","shin_r"]:
				var joint := actor.nodes[key] as HeroModel.BendJoint
				_check(joint.global_transform.is_finite(),id+" "+key)
				if i==0:
					_check(_rim(joint.upper[0],joint.get_parent(),joint.position)==_rim(joint.lower[0],joint,Vector3.ZERO),id+" open seam "+key)
				if RenderingServer.get_rendering_device()!=null:
					var v: Vector4 = joint.upper[0].get_instance_shader_parameter("joint_rotation")
					var q := Quaternion(v.x,v.y,v.z,v.w)
					_check(absf(q.dot(joint.quaternion))>0.9999,id+" stale pose "+key)
		actor.free()
		await get_tree().process_frame
	print("Hero bend tests: %d classes, %d failures" % [HeroModel.IDS.size(),failures])
	get_tree().quit(int(failures>0))


## Both halves must have the same perimeter at the shared ring. Sleeve
## widths are reconciled in the shader, so compare authored voxel units.
func _rim(mi: MeshInstance3D, pivot: Node3D, at: Vector3) -> Array:
	var ring := []
	var holder := mi.get_parent() as Node3D
	var points: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in points:
		var v := (holder.transform*(mi.transform*p)-at)/holder.scale
		if absf(v.y)>0.001: continue
		var point := Vector2i(roundi(v.x),roundi(v.z))
		if not ring.has(point): ring.append(point)
	ring.sort()
	_check(not ring.is_empty(),pivot.name+" missing ring")
	return ring
