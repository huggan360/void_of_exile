extends "res://scripts/main.gd"
## Cinematic stills of the Surface (offline, no HUD) for release covers.
## godot --path . res://tools/surface/cinematic_shot.tscn -- --shots=<dir> [--count=6] [--window=2560,1440]
## Each still frames a village, stronghold or biome from a low, slow-film angle.
## --sites=blend: borders between two natural grounds that fade into each other
## (IslandGenerator.BLEND_GROUNDS), framed close from a few metres up;
## --no-blend: the same without the soft edges, to compare.

func _parse_args() -> void:
	super._parse_args()
	_args.erase("online")
	_args["shot"] = ""
	_args["world"] = "realm"
	_args["nofog"] = ""
	if _args.has("no-blend"): IslandGenerator.blend_enabled = false  # before the world is built

func _take_screenshot() -> void:
	pass  # _run takes its own

func _ready() -> void:
	super._ready()
	_run.call_deferred()

func _run() -> void:
	while not is_instance_valid(world) or _traveling or not world is IslandWorld: await get_tree().process_frame
	var island := world as IslandWorld
	var gen := island.generator
	if _args.has("window"):
		var d: PackedStringArray = str(_args.window).split(",")
		get_window().size = Vector2i(int(d[0]), int(d[1]))
	await get_tree().create_timer(3.0).timeout
	var sites: Array = []
	if str(_args.get("sites", "")) == "blend":
		sites = _blend_sites(gen, int(_args.get("count", "2")) + int(_args.get("first", "0")))
	for v in gen.villages: sites.append(["village", Vector2(v.center)])
	for fort in gen.strongholds: sites.append(["fort", Vector2(fort.center)])
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_args.get("seed", "7"))
	var out := str(_args.get("shots", "/tmp"))
	var first := int(_args.get("first", "0"))
	var angles := int(_args.get("angles", "3"))
	for i in range(first, mini(first + int(_args.get("count", "2")), sites.size())):
		var kind: String = sites[i][0]
		var at: Vector2 = sites[i][1]
		var ground: Vector3 = gen.surface(at)
		for a in angles:
			var angle := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(26.0, 40.0) if kind == "village" else 7.0 if kind == "blend" else 50.0
			var eye_xz := at + Vector2(cos(angle), sin(angle)) * dist
			var eye_ground: Vector3 = gen.surface(eye_xz)
			# The player stands behind the camera: streaming centres there and
			# no roof is cut away in frame.
			_place_player(gen.surface(at + Vector2(cos(angle), sin(angle)) * (dist + 6.0)))
			atmosphere.snap_to(world.biome_at(ground))
			await _wait_for_ground()
			await _wait_for_world()
			_hide_ui()
			var lift := rng.randf_range(3.0, 4.5) if kind == "blend" else rng.randf_range(5.0, 11.0)
			var eye_pos := Vector3(eye_xz.x, maxf(eye_ground.y, ground.y) + lift, eye_xz.y)
			var cam := Camera3D.new()
			add_child(cam)
			cam.global_transform = Transform3D(Basis.IDENTITY, eye_pos).looking_at(ground + Vector3.UP * rng.randf_range(1.0, 5.0))
			cam.fov = 50.0
			cam.far = 900.0
			cam.make_current()
			for f in 45: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/surface_%d_%s_%d.png" % [out, i, kind, a])
			print("SHOT ", i, " ", kind, " ", at, " angle ", a)
			cam.queue_free()
	get_tree().quit()

func _hide_ui() -> void:
	for node in [hud, menus]:
		if is_instance_valid(node) and node is CanvasItem: node.visible = false
		elif is_instance_valid(node) and node is CanvasLayer: node.visible = false
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	for tag in get_tree().root.find_children("*", "Label3D", true, false):
		(tag as Label3D).visible = false
	if is_instance_valid(player): player.visible = false


## Borders between two blending natural grounds on level ground, spread over the map.
func _blend_sites(gen: IslandGenerator, count: int) -> Array:
	var map := gen.map
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var found: Array = []
	var pairs := {}
	for attempt in 200000:
		if found.size() >= count: break
		var mx := rng.randi_range(-SurfaceMap.HALF + 64, SurfaceMap.HALF - 64)
		var mz := rng.randi_range(-SurfaceMap.HALF + 64, SurfaceMap.HALF - 64)
		var a := map.cell_ground(mx, mz)
		var b := map.cell_ground(mx + 1, mz)
		if a == b or map.cell_water(mx, mz) > 0: continue
		if not IslandGenerator._blends(a, map.cell_flags(mx, mz), map.cell_shape(mx, mz)): continue
		if not IslandGenerator._blends(b, map.cell_flags(mx + 1, mz), map.cell_shape(mx + 1, mz)): continue
		if absi(map.cell_height(mx, mz) - map.cell_height(mx + 1, mz)) > 1: continue
		# Plain map ground only: shaped feature columns (the Mother Mount's terraces,
		# caves) stand elsewhere than the map's height says.
		if gen.feature_at(mx, mz) != null or gen.feature_at(mx + 1, mz) != null: continue
		if absf(gen.surface(Vector2(mx + 1, mz + 0.5)).y - map.cell_height(mx + 1, mz) / float(SurfaceMap.FINE)) > 1.5: continue
		var pair := Vector2i(mini(a, b), maxi(a, b))
		if pairs.has(pair): continue  # a different pair of grounds each time
		pairs[pair] = true
		found.append(["blend", Vector2(mx + 1, mz + 0.5)])
		print("SHOT blend site %d: grounds %d | %d at (%d, %d)" % [found.size() - 1, a, b, mx, mz])
	return found


## Until everything round the player has streamed in: the chunks and their
## plants, the voxel terrain (generated, meshed, installed), the middle terrain
## and the forest, for a second in a row (at most 120 s). A fixed wait left the
## ground unfinished on a slow GPU, where the per-frame budgets take longer.
func _wait_for_world() -> void:
	var island := world as IslandWorld
	var started := Time.get_ticks_msec()
	var quiet := 0
	while quiet < 60 and Time.get_ticks_msec() - started < 120000:
		await get_tree().process_frame
		var tasks: Dictionary = VoxelEngine.get_stats().get("tasks", {})
		var busy := not world.is_presentation_ready()
		for k: String in ["generation", "meshing", "streaming", "main_thread"]: busy = busy or int(tasks.get(k, 0)) > 0
		if island and island.mid_terrain: busy = busy or not island.mid_terrain._jobs.is_empty() or not island.mid_terrain._pending.is_empty()
		if island and island.far_terrain and island.far_terrain._forest:
			var forest: FarForest = island.far_terrain._forest
			busy = busy or not forest._jobs.is_empty() or not forest._pending.is_empty() or not forest._uploads.is_empty() or forest._near_backlog
		quiet = 0 if busy else quiet + 1
	if quiet < 60: print("SHOT the world was still loading after 120 s")
