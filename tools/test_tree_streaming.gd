extends Node3D

var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := IslandWorld.new({id = "tree_stream_test", seed = 12345, destroyed = []})
	world.server_build = true
	add_child(world)
	var area := Rect2i()
	var sites: Array = []
	for z in range(512, 1024, 32):
		for x in range(512, 1024, 32):
			area = Rect2i(x, z, 32, 32)
			sites = world.generator.tree_sites(area, world._keep_clear, world.KEEP_CLEAR_RADIUS)
			if sites.size() >= 6: break
		if sites.size() >= 6: break
	check(sites.size() >= 6, "Fixture has enough trees to exercise batching")
	var staged := {groups = {}, sites = [], glowing = PackedVector3Array()}
	var trees := Node3D.new()
	add_child(trees)
	for z in range(0, 32, 8):
		for x in range(0, 32, 8):
			SurfaceFlora.build_trees(world, trees, Rect2i(area.position + Vector2i(x, z), Vector2i(8, 8)), true, staged)
	check(staged.sites.size() == sites.size(), "Staging preserves the tree count")
	for site: Dictionary in sites:
		check(staged.sites.has(site), "Staging preserves each exact tree site")
	for kind: String in staged.groups:
		SurfaceFlora.build_tree_kind(trees, kind, staged.groups[kind])
	var original := Node3D.new()
	add_child(original)
	SurfaceFlora.build_trees(world, original, area, true)
	var expected: Array = []
	var actual: Array = []
	for child in original.get_children():
		if child is MultiMeshInstance3D: expected.append(child.multimesh.instance_count)
	for child in trees.get_children():
		if child is MultiMeshInstance3D: actual.append(child.multimesh.instance_count)
	expected.sort()
	actual.sort()
	check(actual == expected, "Staging preserves instance counts and draw batch count")
	var transforms: Array = [Transform3D(Basis(Vector3.UP, 0.7), Vector3(3, 5, 7))]
	var buffer := FarForest._buffer(transforms, Transform3D.IDENTITY)
	check(buffer.size() == 12 and is_equal_approx(buffer[3], 3.0) and is_equal_approx(buffer[7], 5.0) and is_equal_approx(buffer[11], 7.0), "Worker buffer preserves transforms")
	print("TREE STREAMING: %d trees, %d draw batches, %d failures" % [sites.size(), actual.size(), failures])
	trees.queue_free()
	original.queue_free()
	world.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if failures else 0)
