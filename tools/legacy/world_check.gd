extends Node3D
var checks := 0
var failures := 0
class BarrierWorld extends SpatialWorld:
	func barrier_between(from: Vector3, to: Vector3) -> Dictionary:
		return {point = from} if from.x < 1 and to.x >= 1 else {}
func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures += 1
	print("[legacy-world] ", "PASS " if ok else "FAIL ", label)
func _ready() -> void:
	_run.call_deferred()
func _run() -> void:
	var fixture := GameWorld.new()
	add_child(fixture)
	var wall := StaticBody3D.new()
	wall.collision_layer = Player.OBSTACLE_LAYER
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(.4, 3, 5)
	shape.position = Vector3(1.5, 1.5, 0)
	wall.add_child(shape)
	fixture.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var end := LegacyDash.destination(fixture, Vector3.ZERO, Vector3.RIGHT, 4.0)
	check(end.is_finite() and end.x >= 0.0 and end.x < .95, "dash capsule stops before a wall")
	end = LegacyDash.destination(fixture, Vector3.ZERO, Vector3.LEFT, 2.5)
	check(end.is_finite() and end.x < -2.0 and end.x >= -2.5, "dash travels requested distance on clear ground")
	check(not LegacyDash.destination(fixture, Vector3.ZERO, Vector3.ZERO, 4.0).is_finite(), "zero direction is rejected")
	check(LegacyDash.on_validated_path(Vector3.ZERO, Vector3(2.5,0,0), Vector3(1,0,0)), "dash movement allows its validated segment")
	check(not LegacyDash.on_validated_path(Vector3.ZERO, Vector3(2.5,0,0), Vector3(100,0,0)), "dash does not grant an unrestricted teleport grace period")
	var spatial := BarrierWorld.new()
	add_child(spatial)
	end = LegacyDash.destination(spatial, Vector3.ZERO, Vector3.RIGHT, 4.0)
	check(end.is_finite() and end.x < 1.0, "dash cannot cross a protected spatial barrier")
	var island := IslandWorld.new({id = "legacy_placement", seed = 20261031, destroyed = []})
	var towns := 0
	for town: Dictionary in island.generator.map.data.get("settlements", []):
		if float(town.get("plaza_radius", 0.0)) <= 0.0: continue
		towns += 1
		var frame := CrystalShrine.town_site(island, town)
		check(frame.origin.is_finite(), "clear plaza footprint in " + str(town.name))
		if not frame.origin.is_finite(): continue
		var mage := frame * Vector3(1.8, 0, -.8)
		check(island.is_walkable(frame.origin) and island.is_walkable(mage), "walkable crystal and magician in " + str(town.name))
		var clear := true
		for h: Dictionary in town.get("houses", []) + town.get("props", []):
			var size: Array = h.get("solid", [2,2,2])
			var at := Vector2(float(h.pos[0]), float(h.pos[2]))
			if Vector2(mage.x,mage.z).distance_to(at) < maxf(float(size[0]),float(size[2]))*.5+.5: clear = false
		check(clear, "magician clears existing geometry in " + str(town.name))
	check(towns >= 13, "every Surface town receives a site")
	var frames := CrystalShrine.space_frames()
	check(frames.size() >= 3, "Astral towns and Vesperis districts have authority anchors")
	for frame in frames: check(frame.origin.is_finite(), "finite Astral shrine frame")
	island.free()
	fixture.queue_free()
	spatial.queue_free()
	await get_tree().process_frame
	print("[legacy-world] %d checks, %d failures" % [checks,failures])
	get_tree().quit(1 if failures else 0)
